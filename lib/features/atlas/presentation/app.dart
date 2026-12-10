import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/preferences.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/atlas.dart';
import 'graph_page.dart';
import 'providers.dart';
import 'setting_pages.dart';
import 'strings.dart';

ThemeData _theme(Brightness brightness) {
  final scheme = ColorScheme.fromSeed(
    seedColor: const Color(0xff227765),
    brightness: brightness,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      scrolledUnderElevation: 0,
    ),
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(),
    ),
    cardTheme: const CardThemeData(elevation: 0, margin: EdgeInsets.zero),
  );
}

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
        theme: _theme(Brightness.light),
        darkTheme: _theme(Brightness.dark),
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
      theme: _theme(Brightness.light),
      darkTheme: _theme(Brightness.dark),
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
    return Scaffold(
      appBar: AppBar(
        leading: const Icon(Icons.hub_outlined),
        title: Text(l.app),
        actions: [
          IconButton(
            tooltip: l.refresh,
            onPressed: state.busy
                ? null
                : () => ref.read(atlasProvider.notifier).refresh(),
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            key: const ValueKey('settings'),
            tooltip: l.settings,
            onPressed: () => context.push('/settings'),
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
      body: PageColumn(
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: theme.colorScheme.primaryContainer,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (state.demo || state.cacheOnly)
                  Text(
                    state.demo ? l.demo : l.offline,
                    style: theme.textTheme.labelLarge,
                  ),
                Text(
                  l.workspace,
                  style: theme.textTheme.headlineMedium?.copyWith(
                    color: theme.colorScheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(height: 6),
                Text(l.dashboardHelp),
                const SizedBox(height: 16),
                FilledButton.icon(
                  key: const ValueKey('import-open'),
                  onPressed: state.connected && !state.busy
                      ? () => context.push('/import')
                      : null,
                  icon: const Icon(Icons.upload_file_outlined),
                  label: Text(l.importAction),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          Text(l.projects, style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          if (state.busy) LinearProgressIndicator(semanticsLabel: l.loading),
          if (state.issue case final issue?)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text(l.issue(issue)),
            ),
          if (!state.connected) Text(l.connectFirst),
          if (projects.isEmpty && !state.busy)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Text(l.empty),
            ),
          for (final project in projects)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Card(
                color: theme.colorScheme.surfaceContainerLow,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 7),
                      child: Text(project, style: theme.textTheme.titleMedium),
                    ),
                    for (final info in grouped[project]!)
                      ListTile(
                        key: ValueKey('snapshot-${info.label}'),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        leading: const Icon(Icons.account_tree_outlined),
                        title: Text(info.label),
                        subtitle: Text(
                          '${info.packageCount} ${l.packages.toLowerCase()} · '
                          '${info.edgeCount} ${l.edges.toLowerCase()}',
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => context.push('/snapshot/${info.id}'),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
