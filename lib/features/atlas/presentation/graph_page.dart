import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme.dart';
import '../domain/atlas.dart';
import 'providers.dart';
import 'strings.dart';

class GraphPage extends ConsumerWidget {
  const GraphPage({required this.id, super.key});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = labels(context);
    final result = ref.watch(snapshotProvider(id));
    return Scaffold(
      appBar: AppBar(
        title: Text(result.value is Ok<Snapshot> ? l.graph : l.untitled),
      ),
      body: result.when(
        loading: () =>
            Center(child: CircularProgressIndicator(semanticsLabel: l.loading)),
        error: (_, _) => Center(child: Text(l.unavailable)),
        data: (value) => switch (value) {
          Ok(:final value) => _Inspector(
            key: ValueKey(value.info.id),
            snapshot: value,
          ),
          Err(:final issue) => Center(child: Text(l.issue(issue))),
        },
      ),
    );
  }
}

enum _Panel { graph, impact, compare }

class _Inspector extends ConsumerStatefulWidget {
  const _Inspector({required this.snapshot, super.key});
  final Snapshot snapshot;
  @override
  ConsumerState<_Inspector> createState() => _InspectorState();
}

class _InspectorState extends ConsumerState<_Inspector> {
  late String _target = widget.snapshot.info.project;
  _Panel _panel = _Panel.graph;

  void _select(String name) {
    if (widget.snapshot.graph.packages.containsKey(name)) {
      setState(() => _target = name);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = labels(context);
    final theme = Theme.of(context);
    final snapshot = widget.snapshot;
    final graph = snapshot.graph;
    final node = graph.packages[_target]!;
    final tabs = {
      _Panel.graph: l.graph,
      _Panel.impact: l.impact,
      _Panel.compare: l.compare,
    };
    final palette = context.atlas;
    final icons = {
      _Panel.graph: Icons.account_tree_outlined,
      _Panel.impact: Icons.call_split_rounded,
      _Panel.compare: Icons.difference_outlined,
    };
    return PageColumn(
      children: [
        Text(snapshot.info.project, style: theme.textTheme.headlineSmall),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            TagPill(
              icon: Icons.sell_outlined,
              label: snapshot.info.label,
              color: palette.root,
            ),
            TagPill(
              icon: Icons.inventory_2_outlined,
              label:
                  '${snapshot.info.packageCount} ${l.packages.toLowerCase()}',
              color: palette.direct,
            ),
            TagPill(
              icon: Icons.share_outlined,
              label: '${snapshot.info.edgeCount} ${l.edges.toLowerCase()}',
              color: palette.dev,
            ),
          ],
        ),
        const SizedBox(height: 18),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final value in _Panel.values)
              ChoiceChip(
                key: ValueKey('tab-${value.name}'),
                avatar: Icon(icons[value], size: 18),
                showCheckmark: false,
                label: Text(tabs[value]!),
                selected: _panel == value,
                onSelected: (_) => setState(() => _panel = value),
              ),
          ],
        ),
        const SizedBox(height: 18),
        if (_panel == _Panel.compare)
          _Compare(snapshot: snapshot)
        else ...[
          DropdownMenu<String>(
            key: ValueKey('package-selector-$_target'),
            initialSelection: _target,
            label: Text(l.selectPackage),
            leadingIcon: const Icon(Icons.search),
            enableFilter: true,
            requestFocusOnTap: true,
            menuHeight: 260,
            expandedInsets: EdgeInsets.zero,
            dropdownMenuEntries: [
              for (final pkg in graph.packages.values)
                DropdownMenuEntry(
                  value: pkg.name,
                  label: pkg.name,
                  trailingIcon: Text(pkg.version),
                ),
            ],
            onSelected: (value) {
              if (value != null) _select(value);
            },
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: palette.hero,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: palette.accent,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(Icons.widgets_outlined, color: palette.onAccent),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        node.name,
                        key: const ValueKey('selected-package'),
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: palette.onHero,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${node.version} · ${l.kind(node.kind)}',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: palette.onHeroMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          if (_panel == _Panel.graph)
            SectionCard(
              icon: Icons.arrow_outward_rounded,
              title: l.depends,
              children: [
                if (node.dependencies.isEmpty) Text(l.noDependencies),
                for (final name in node.dependencies)
                  _DependencyTile(
                    name: name,
                    package: graph.packages[name]!,
                    onTap: () => _select(name),
                  ),
              ],
            )
          else
            _Impact(snapshot: snapshot, target: _target, select: _select),
        ],
      ],
    );
  }
}

class _Impact extends ConsumerWidget {
  const _Impact({
    required this.snapshot,
    required this.target,
    required this.select,
  });
  final Snapshot snapshot;
  final String target;
  final ValueChanged<String> select;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = labels(context);
    final result = ref.watch(
      impactProvider((snapshot: snapshot, target: target)),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l.impactHelp,
          style: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 10),
        result.when(
          loading: () => LinearProgressIndicator(semanticsLabel: l.loading),
          error: (_, _) => Text(l.unavailable),
          data: (state) => switch (state) {
            Err(:final issue) => Text(l.issue(issue)),
            Ok(:final value) => _ImpactResults(
              key: ValueKey(target),
              hits: value.hits,
              cached: value.cached,
              select: select,
            ),
          },
        ),
      ],
    );
  }
}

class _ImpactResults extends ConsumerStatefulWidget {
  const _ImpactResults({
    required this.hits,
    required this.cached,
    required this.select,
    super.key,
  });
  final List<ImpactHit> hits;
  final bool cached;
  final ValueChanged<String> select;

  @override
  ConsumerState<_ImpactResults> createState() => _ImpactResultsState();
}

class _ImpactResultsState extends ConsumerState<_ImpactResults> {
  int _visible = 20;

  void _fullPath(ImpactHit hit) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(labels(context).fullPath),
        content: SizedBox(
          width: 420,
          height: 330,
          child: ListView.builder(
            itemCount: hit.path.length,
            itemBuilder: (context, index) {
              final name = hit.path[index];
              return ListTile(
                title: Text(name),
                leading: const Icon(Icons.account_tree_outlined),
                onTap: () {
                  Navigator.pop(context);
                  widget.select(name);
                },
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(labels(context).close),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = labels(context);
    final theme = Theme.of(context);
    final hits = widget.hits;
    final demo = ref.watch(atlasProvider.select((value) => value.demo));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.cached
              ? l.cacheImpact
              : demo
              ? l.demoImpact
              : l.graphImpact,
          key: const ValueKey('impact-source'),
          style: theme.textTheme.labelMedium?.copyWith(
            color: theme.colorScheme.primary,
          ),
        ),
        const SizedBox(height: 8),
        if (hits.isEmpty) Text(l.noImpact),
        for (final hit in hits.take(_visible))
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  key: ValueKey('hit-${hit.name}'),
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 10,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(hit.name, style: theme.textTheme.titleMedium),
                        TagPill(
                          icon: Icons.route_outlined,
                          label: hit.distance == 1
                              ? l.oneHop
                              : l.hops(hit.distance),
                          color: hit.distance == 1
                              ? context.atlas.changed
                              : context.atlas.direct,
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 5,
                      runSpacing: 2,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        for (final (index, name)
                            in hit.path.take(6).indexed) ...[
                          if (index > 0)
                            Icon(
                              Icons.arrow_forward_rounded,
                              size: 15,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ActionChip(
                            label: Text(name),
                            onPressed: () => widget.select(name),
                          ),
                        ],
                        if (hit.path.length > 6)
                          ActionChip(
                            label: Text(l.fullPath),
                            onPressed: () => _fullPath(hit),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (_visible < hits.length)
          OutlinedButton(
            onPressed: () => setState(() => _visible += 20),
            child: Text(l.showMore),
          ),
      ],
    );
  }
}

class _Compare extends ConsumerStatefulWidget {
  const _Compare({required this.snapshot});
  final Snapshot snapshot;
  @override
  ConsumerState<_Compare> createState() => _CompareState();
}

class _CompareState extends ConsumerState<_Compare> {
  String? _baseline;

  @override
  Widget build(BuildContext context) {
    final l = labels(context);
    final current = widget.snapshot;
    final catalog = ref.watch(atlasProvider.select((value) => value.catalog));
    final candidates = catalog
        .where(
          (other) =>
              other.project == current.info.project &&
              other.id != current.info.id,
        )
        .toList();
    if (candidates.isEmpty) return Text(l.previousMissing);
    final selected = candidates.map((entry) => entry.id).contains(_baseline)
        ? _baseline!
        : candidates.first.id;
    final result = ref.watch(snapshotProvider(selected));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DropdownButtonFormField<String>(
          key: ValueKey(selected),
          initialValue: selected,
          borderRadius: BorderRadius.circular(16),
          decoration: InputDecoration(
            labelText: l.baseline,
            prefixIcon: const Icon(Icons.history_rounded),
          ),
          items: [
            for (final row in candidates)
              DropdownMenuItem(value: row.id, child: Text(row.label)),
          ],
          onChanged: (value) => setState(() => _baseline = value),
        ),
        const SizedBox(height: 14),
        result.when(
          loading: () => LinearProgressIndicator(semanticsLabel: l.loading),
          error: (_, _) => Text(l.unavailable),
          data: (value) => switch (value) {
            Err(:final issue) => Text(l.issue(issue)),
            Ok(:final value) => _Diff(before: value, after: current),
          },
        ),
      ],
    );
  }
}

class _Diff extends StatelessWidget {
  const _Diff({required this.before, required this.after});
  final Snapshot before;
  final Snapshot after;

  @override
  Widget build(BuildContext context) {
    final l = labels(context);
    final theme = Theme.of(context);
    final changes = compare(before.graph, after.graph);
    if (changes.added.isEmpty &&
        changes.removed.isEmpty &&
        changes.changed.isEmpty) {
      return Text(l.noChanges);
    }
    final palette = context.atlas;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (title, items, color, icon) in [
          (
            l.added,
            changes.added,
            palette.added,
            Icons.add_circle_outline_rounded,
          ),
          (
            l.removed,
            changes.removed,
            palette.removed,
            Icons.remove_circle_outline_rounded,
          ),
          (l.changed, changes.changed, palette.changed, Icons.sync_alt_rounded),
        ])
          if (items.isNotEmpty)
            SectionCard(
              icon: icon,
              color: color,
              title: title,
              children: [
                for (final name in items)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.13),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(icon, size: 19, color: color),
                    ),
                    title: Text(name, style: theme.textTheme.titleSmall),
                    subtitle: Text(
                      [
                        if (before.graph.packages[name] case final old?)
                          old.version,
                        if (after.graph.packages[name] case final next?)
                          next.version,
                      ].join(' → '),
                    ),
                  ),
              ],
            ),
      ],
    );
  }
}

class _DependencyTile extends StatelessWidget {
  const _DependencyTile({
    required this.name,
    required this.package,
    required this.onTap,
  });
  final String name;
  final PackageNode package;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = labels(context);
    final theme = Theme.of(context);
    final tint = context.atlas.kind(package.kind);
    return ListTile(
      key: ValueKey('dependency-$name'),
      contentPadding: EdgeInsets.zero,
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: tint.withValues(alpha: 0.13),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(kindIcon(package.kind), size: 20, color: tint),
      ),
      title: Text(name, style: theme.textTheme.titleSmall),
      subtitle: Text('${package.version} · ${l.kind(package.kind)}'),
      trailing: Icon(
        Icons.chevron_right_rounded,
        color: theme.colorScheme.onSurfaceVariant,
      ),
      onTap: onTap,
    );
  }
}
