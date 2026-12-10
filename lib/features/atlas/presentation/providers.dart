import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/runtime.dart';
import '../domain/atlas.dart';

final runtimeProvider = Provider<AtlasRuntime>(
  (_) => throw StateError('Missing atlas runtime.'),
);
final atlasProvider = NotifierProvider<AtlasController, AtlasState>(
  AtlasController.new,
);

class AtlasState {
  const AtlasState({
    this.busy = true,
    this.catalog = const [],
    this.cached = const {},
    this.key,
    this.demo = false,
    this.issue,
    this.cacheOnly = false,
    this.revision = 0,
  });
  final bool busy;
  final List<SnapshotInfo> catalog;
  final Map<String, Snapshot> cached;
  final String? key;
  final bool demo;
  final AtlasIssue? issue;
  final bool cacheOnly;
  final int revision;
  bool get connected => demo || key != null;

  AtlasState update({
    bool? busy,
    List<SnapshotInfo>? catalog,
    Map<String, Snapshot>? cached,
    String? key,
    bool clearKey = false,
    AtlasIssue? issue,
    bool? cacheOnly,
    int? revision,
  }) => AtlasState(
    busy: busy ?? this.busy,
    catalog: catalog ?? this.catalog,
    cached: cached ?? this.cached,
    key: clearKey ? null : key ?? this.key,
    demo: demo,
    issue: issue,
    cacheOnly: cacheOnly ?? this.cacheOnly,
    revision: revision ?? this.revision,
  );
}

class AtlasController extends Notifier<AtlasState> {
  AtlasRuntime get runtime => ref.read(runtimeProvider);
  Future<void> _writes = Future.value();

  @override
  AtlasState build() => AtlasState(demo: runtime.gateway.demo);

  Future<void> start() async {
    try {
      final saved = await runtime.cache.load();
      final key = await runtime.cache.readKey();
      await runtime.seed?.call(saved);
      if (!ref.mounted) return;
      state = state.update(
        key: key,
        cached: {for (final item in saved) item.info.id: item},
        catalog: saved.map((item) => item.info).toList(),
      );
      await _catalog();
    } on Exception {
      if (ref.mounted) {
        state = state.update(busy: false, issue: AtlasIssue.storage);
      }
    }
  }

  Future<void> refresh() async {
    if (state.busy) return;
    state = state.update(busy: true, revision: state.revision + 1);
    await _catalog();
  }

  Future<void> _catalog() async {
    final key = state.key;
    if (!state.connected) {
      state = state.update(busy: false, cacheOnly: state.cached.isNotEmpty);
      return;
    }
    final result = await runtime.gateway.catalog(key);
    if (!ref.mounted || state.key != key) return;
    switch (result) {
      case Ok(:final value):
        final known = {
          for (final item in state.cached.values) item.info.id: item.info,
          for (final item in value) item.id: item,
        };
        final sorted = known.values.toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
        state = state.update(catalog: sorted, busy: false, cacheOnly: false);
      case Err(:final issue):
        state = state.update(
          busy: false,
          issue: issue,
          cacheOnly: state.cached.isNotEmpty,
        );
    }
  }

  Future<Result<void>> connect(String key) async {
    if (!validId(key)) return const Err(AtlasIssue.unauthorized);
    final result = await runtime.gateway.connect(key);
    if (result is Err<void> || !ref.mounted) return result;
    try {
      await runtime.cache.saveKey(key);
      if (ref.mounted) {
        state = state.update(
          key: key,
          busy: true,
          revision: state.revision + 1,
        );
        await _catalog();
      }
      return const Ok(null);
    } on Exception {
      return const Err(AtlasIssue.storage);
    }
  }

  Future<Result<void>> disconnect() async {
    try {
      await runtime.cache.saveKey(null);
      if (ref.mounted) {
        state = state.update(
          clearKey: true,
          cacheOnly: state.cached.isNotEmpty,
          busy: false,
          catalog: state.cached.values.map((item) => item.info).toList(),
          revision: state.revision + 1,
        );
      }
      return const Ok(null);
    } on Exception {
      return const Err(AtlasIssue.storage);
    }
  }

  Future<Result<SnapshotInfo>> import(String label, String text) async {
    if (!state.connected) return const Err(AtlasIssue.unauthorized);
    try {
      final input = GraphImport.parse(label, text);
      final result = await runtime.gateway.import(input, state.key);
      if (result case Ok(:final value) when ref.mounted) {
        await remember(Snapshot(value, input.graph));
        if (ref.mounted) await refresh();
      }
      return result;
    } on AtlasException catch (error) {
      return Err(error.issue);
    }
  }

  Future<void> remember(Snapshot snapshot) async {
    if (!ref.mounted || state.cached.containsKey(snapshot.info.id)) return;
    final saved = [snapshot, ...state.cached.values].take(12).toList();
    state = state.update(
      cached: {for (final item in saved) item.info.id: item},
    );
    final pending = _writes.then((_) => runtime.cache.write(saved));
    _writes = pending.catchError((Object error) {
      if (ref.mounted) state = state.update(issue: AtlasIssue.storage);
    });
    await _writes;
  }
}

final snapshotProvider = FutureProvider.autoDispose
    .family<Result<Snapshot>, String>((ref, id) async {
      final state = ref.watch(
        atlasProvider.select(
          (value) => (value.key, value.cached[id], value.revision),
        ),
      );
      if (state.$2 case final cached?) return Ok(cached);
      final result = await ref
          .read(runtimeProvider)
          .gateway
          .snapshot(id, state.$1);
      if (result case Ok(:final value) when ref.mounted) {
        await ref.read(atlasProvider.notifier).remember(value);
      }
      return result;
    });

typedef ImpactRequest = ({Snapshot snapshot, String target});
typedef ImpactReport = ({List<ImpactHit> hits, bool cached});
final impactProvider = FutureProvider.autoDispose
    .family<Result<ImpactReport>, ImpactRequest>((ref, query) async {
      final config = ref.watch(
        atlasProvider.select(
          (state) => (state.key, state.demo, state.revision),
        ),
      );
      final gateway = ref.read(runtimeProvider).gateway;
      final result = await gateway.impact(
        query.snapshot.info.id,
        query.target,
        config.$1,
      );
      return switch (result) {
        Ok(:final value) => Ok((hits: value, cached: false)),
        Err(issue: AtlasIssue.unavailable || AtlasIssue.unauthorized)
            when !config.$2 =>
          Ok((
            hits: reverseImpact(query.snapshot.graph, query.target),
            cached: true,
          )),
        Err(:final issue) => Err(issue),
      };
    });
