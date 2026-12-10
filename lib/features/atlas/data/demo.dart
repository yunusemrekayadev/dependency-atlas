import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/services.dart';

import '../domain/atlas.dart';

class DemoAtlasGateway implements AtlasGateway {
  final Map<String, Snapshot> _entries = {};

  Future<void> setup(List<Snapshot> restored) async {
    _entries.addEntries(
      restored.map((entry) => MapEntry(entry.info.id, entry)),
    );
    for (final (index, label) in ['2.3.0', '2.4.0'].indexed) {
      final source = await rootBundle.loadString(
        'assets/demo/v${index + 1}.json',
      );
      await _store(
        GraphImport.parse(label, source),
        DateTime.utc(2026, 7, 6 + index, 10),
      );
    }
  }

  @override
  bool get demo => true;

  Future<String> _hash(String text) async {
    final value = await Sha256().hash(utf8.encode(text));
    return value.bytes
        .map((octet) => octet.toRadixString(16).padLeft(2, '0'))
        .join();
  }

  Future<SnapshotInfo> _store(GraphImport input, DateTime time) async {
    final graph = input.graph;
    final fingerprint = await _hash(jsonEncode(graph.toJson()));
    final id = await _hash(
      jsonEncode([graph.project, input.label, fingerprint]),
    );
    return _entries
        .putIfAbsent(
          id,
          () => Snapshot(
            SnapshotInfo(
              id: id,
              project: graph.project,
              label: input.label,
              fingerprint: fingerprint,
              createdAt: time,
              packageCount: graph.packages.length,
              edgeCount: graph.edgeCount,
            ),
            graph,
          ),
        )
        .info;
  }

  @override
  Future<Result<void>> connect(String key) async => const Ok(null);

  @override
  Future<Result<List<SnapshotInfo>>> catalog(String? key) async => Ok(
    _entries.values.map((entry) => entry.info).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt)),
  );

  @override
  Future<Result<Snapshot>> snapshot(String id, String? key) async {
    final entry = _entries[id];
    return entry == null ? const Err(AtlasIssue.missing) : Ok(entry);
  }

  @override
  Future<Result<SnapshotInfo>> import(GraphImport input, String? key) async =>
      Ok(await _store(input, DateTime.now().toUtc()));

  @override
  Future<Result<List<ImpactHit>>> impact(
    String id,
    String target,
    String? key,
  ) async {
    final entry = _entries[id];
    if (entry == null || !entry.graph.packages.containsKey(target)) {
      return const Err(AtlasIssue.missing);
    }
    return Ok(reverseImpact(entry.graph, target));
  }
}
