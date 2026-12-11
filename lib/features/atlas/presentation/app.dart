import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/preferences.dart';
import '../../../core/theme.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/atlas.dart';
import 'graph_page.dart';
import 'providers.dart';
import 'setting_pages.dart';
import 'strings.dart';

class AtlasApp extends ConsumerStatefulWidget {
  const AtlasApp({this.ready = true, super.key});
  final bool ready;

  @override
  ConsumerState<AtlasApp> createState() => _AtlasAppState();
}

class _AtlasAppState extends ConsumerState<AtlasApp> {
  late final _router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => const ProjectsPage()),
      GoRoute(path: '/settings', builder: (_, _) => const AtlasSettingsPage()),
      GoRoute(path: '/import', builder: (_, _) => const ImportPage()),
      GoRoute(
        path: '/snapshot/:id',
        builder: (context, state) => GraphPage(id: state.pathParameters['id']!),
      ),
    ],
  );

  @override
  void initState() {
    super.initState();
    if (widget.ready) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) ref.read(atlasProvider.notifier).start();
      });
    }
  }

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final preferences = ref.watch(preferencesProvider);
    final locale = Locale(preferences.language);
    if (!widget.ready) {
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: buildAtlasTheme(Brightness.light),
        darkTheme: buildAtlasTheme(Brightness.dark),
        themeMode: preferences.theme,
        home: Builder(
          builder: (context) =>
              Scaffold(body: Center(child: Text(labels(context).configError))),
        ),
      );
    }
    return MaterialApp.router(
      debugShowCheckedModeBanner: false,
      routerConfig: _router,
      onGenerateTitle: (context) => labels(context).app,
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: buildAtlasTheme(Brightness.light),
      darkTheme: buildAtlasTheme(Brightness.dark),
      themeMode: preferences.theme,
    );
  }
}

class ProjectsPage extends ConsumerWidget {
  const ProjectsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = labels(context);
    final theme = Theme.of(context);
    final state = ref.watch(atlasProvider);
    final grouped = <String, List<SnapshotInfo>>{};
    for (final snapshot in state.catalog) {
      grouped.putIfAbsent(snapshot.project, () => []).add(snapshot);
    }
    final projects = grouped.keys.toList()..sort();
    final palette = context.atlas;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: Row(
          children: [
            const AtlasMark(),
            const SizedBox(width: 10),
            Flexible(child: Text(l.app, overflow: TextOverflow.ellipsis)),
          ],
        ),
        actions: [
          IconButton(
            tooltip: l.refresh,
            onPressed: state.busy
                ? null
                : () => ref.read(atlasProvider.notifier).refresh(),
            icon: const Icon(Icons.refresh_rounded),
          ),
          IconButton(
            key: const ValueKey('settings'),
            tooltip: l.settings,
            onPressed: () => context.push('/settings'),
            icon: const Icon(Icons.settings_outlined),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: PageColumn(
        children: [
          Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              gradient: palette.hero,
              borderRadius: BorderRadius.circular(28),
            ),
            child: Stack(
              children: [
                Positioned(
                  right: -30,
                  bottom: -36,
                  child: Icon(
                    Icons.hub_outlined,
                    size: 160,
                    color: palette.onHero.withValues(alpha: 0.09),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (state.demo || state.cacheOnly) ...[
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: palette.onHero.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            child: Text(
                              state.demo ? l.demo : l.offline,
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: palette.onHero,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                      Text(
                        l.workspace,
                        style: theme.textTheme.headlineMedium?.copyWith(
                          color: palette.onHero,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        l.dashboardHelp,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: palette.onHeroMuted,
                        ),
                      ),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        key: const ValueKey('import-open'),
                        style: FilledButton.styleFrom(
                          backgroundColor: palette.accent,
                          foregroundColor: palette.onAccent,
                        ),
                        onPressed: state.connected && !state.busy
                            ? () => context.push('/import')
                            : null,
                        icon: const Icon(Icons.upload_file_outlined),
                        label: Text(l.importAction),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
            child: Text(l.projects, style: theme.textTheme.titleMedium),
          ),
          if (state.busy)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(semanticsLabel: l.loading),
              ),
            ),
          if (state.issue case final issue?) IssueNotice(l.issue(issue)),
          if (!state.connected) Text(l.connectFirst),
          if (projects.isEmpty && !state.busy)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Column(
                children: [
                  CircleAvatar(
                    radius: 32,
                    backgroundColor: theme.colorScheme.primaryContainer,
                    child: Icon(
                      Icons.account_tree_outlined,
                      size: 30,
                      color: theme.colorScheme.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    l.empty,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          for (final project in projects)
            Card(
              margin: const EdgeInsets.only(bottom: 14),
              clipBehavior: Clip.antiAlias,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
                    child: Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: palette.root.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            Icons.inventory_2_outlined,
                            color: palette.root,
                            size: 21,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            project,
                            style: theme.textTheme.titleMedium,
                          ),
                        ),
                      ],
                    ),
                  ),
                  for (final info in grouped[project]!)
                    ListTile(
                      key: ValueKey('snapshot-${info.label}'),
                      contentPadding: const EdgeInsets.fromLTRB(16, 2, 12, 2),
                      leading: Icon(
                        Icons.account_tree_outlined,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      title: Text(
                        info.label,
                        style: theme.textTheme.titleSmall,
                      ),
                      subtitle: Text(
                        '${info.packageCount} ${l.packages.toLowerCase()} · '
                        '${info.edgeCount} ${l.edges.toLowerCase()}',
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => context.push('/snapshot/${info.id}'),
                    ),
                  const SizedBox(height: 8),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
