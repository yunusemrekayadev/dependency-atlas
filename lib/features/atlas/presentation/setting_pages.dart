import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/preferences.dart';
import '../../../core/theme.dart';
import '../domain/atlas.dart';
import 'providers.dart';
import 'strings.dart';

class AtlasSettingsPage extends ConsumerStatefulWidget {
  const AtlasSettingsPage({super.key});
  @override
  ConsumerState<AtlasSettingsPage> createState() => _AtlasSettingsState();
}

class _AtlasSettingsState extends ConsumerState<AtlasSettingsPage> {
  final _key = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _key.dispose();
    super.dispose();
  }

  Future<void> _access({required bool connect}) async {
    FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    final controller = ref.read(atlasProvider.notifier);
    final result = connect
        ? await controller.connect(_key.text.trim())
        : await controller.disconnect();
    if (!mounted) return;
    setState(() => _busy = false);
    switch (result) {
      case Ok():
        _key.clear();
      case Err(:final issue):
        feedback(context, labels(context).issue(issue));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = labels(context);
    final preferences = ref.watch(preferencesProvider);
    final state = ref.watch(atlasProvider);
    final names = {
      ThemeMode.system: l.system,
      ThemeMode.light: l.light,
      ThemeMode.dark: l.dark,
    };
    return Scaffold(
      appBar: AppBar(title: Text(l.settings)),
      body: PageColumn(
        children: [
          SectionCard(
            icon: Icons.tune_rounded,
            title: l.preferences,
            children: [
              DropdownButtonFormField<ThemeMode>(
                key: const ValueKey('theme'),
                initialValue: preferences.theme,
                borderRadius: BorderRadius.circular(16),
                decoration: InputDecoration(
                  labelText: l.appearance,
                  prefixIcon: const Icon(Icons.palette_outlined),
                ),
                items: [
                  for (final entry in names.entries)
                    DropdownMenuItem(
                      value: entry.key,
                      child: Text(entry.value),
                    ),
                ],
                onChanged: (value) async {
                  if (value != null &&
                      !await ref
                          .read(preferencesProvider.notifier)
                          .theme(value) &&
                      context.mounted) {
                    feedback(context, l.storage);
                  }
                },
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                key: const ValueKey('language'),
                initialValue: preferences.language,
                borderRadius: BorderRadius.circular(16),
                decoration: InputDecoration(
                  labelText: l.language,
                  prefixIcon: const Icon(Icons.translate_rounded),
                ),
                items: const [
                  DropdownMenuItem(value: 'en', child: Text('English')),
                  DropdownMenuItem(value: 'tr', child: Text('Türkçe')),
                ],
                onChanged: (value) async {
                  if (value != null &&
                      !await ref
                          .read(preferencesProvider.notifier)
                          .language(value) &&
                      context.mounted) {
                    feedback(context, l.storage);
                  }
                },
              ),
            ],
          ),
          SectionCard(
            icon: Icons.storage_rounded,
            title: l.connection,
            children: [
              if (state.demo)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.science_outlined),
                  title: Text(l.demo),
                )
              else if (state.connected) ...[
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    Icons.check_circle_rounded,
                    color: context.atlas.added,
                  ),
                  title: Text(l.connected),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('disconnect'),
                  onPressed: _busy ? null : () => _access(connect: false),
                  icon: const Icon(Icons.link_off_rounded),
                  label: Text(l.disconnect),
                ),
              ] else ...[
                TextField(
                  key: const ValueKey('access-key'),
                  controller: _key,
                  obscureText: true,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: InputDecoration(
                    labelText: l.accessKey,
                    prefixIcon: const Icon(Icons.key_outlined),
                  ),
                ),
                const SizedBox(height: 14),
                FilledButton.icon(
                  key: const ValueKey('connect'),
                  onPressed: _busy ? null : () => _access(connect: true),
                  icon: const Icon(Icons.login_rounded),
                  label: Text(l.connect),
                ),
              ],
              if (_busy) ...[
                const SizedBox(height: 12),
                LinearProgressIndicator(semanticsLabel: l.loading),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class ImportPage extends ConsumerStatefulWidget {
  const ImportPage({super.key});
  @override
  ConsumerState<ImportPage> createState() => _ImportPageState();
}

class _ImportPageState extends ConsumerState<ImportPage> {
  final _label = TextEditingController();
  final _source = TextEditingController();
  String? _fileContents;
  String? _fileName;
  AtlasIssue? _issue;
  bool _busy = false;

  @override
  void dispose() {
    _label.dispose();
    _source.dispose();
    super.dispose();
  }

  Future<void> _choose() async {
    try {
      final selected = await openFile(
        acceptedTypeGroups: const [
          XTypeGroup(
            label: 'JSON',
            extensions: ['json'],
            mimeTypes: ['application/json'],
            uniformTypeIdentifiers: ['public.json'],
          ),
        ],
      );
      if (selected == null || !mounted) return;
      if (await selected.length() > maxImportBytes) {
        if (mounted) setState(() => _issue = AtlasIssue.tooLarge);
        return;
      }
      final content = utf8.decode(await selected.readAsBytes());
      if (!mounted) return;
      setState(() {
        _source.clear();
        _fileName = selected.name;
        _fileContents = content;
        _issue = null;
      });
    } on Exception {
      if (mounted) setState(() => _issue = AtlasIssue.invalidGraph);
    }
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _issue = null;
    });
    final result = await ref
        .read(atlasProvider.notifier)
        .import(_label.text, _fileContents ?? _source.text);
    if (!mounted) return;
    setState(() => _busy = false);
    switch (result) {
      case Ok(:final value):
        context.pushReplacement('/snapshot/${value.id}');
      case Err(:final issue):
        setState(() => _issue = issue);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = labels(context);
    return Scaffold(
      appBar: AppBar(title: Text(l.importAction)),
      body: PageColumn(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 4, 16),
            child: Text(
              l.importGuide,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
          ),
          SectionCard(
            icon: Icons.upload_file_outlined,
            title: l.snapshotSource,
            children: [
              TextField(
                key: const ValueKey('snapshot-label'),
                controller: _label,
                maxLength: 48,
                readOnly: _busy,
                decoration: InputDecoration(
                  labelText: l.label,
                  hintText: l.labelHint,
                  prefixIcon: const Icon(Icons.sell_outlined),
                ),
              ),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed: _busy ? null : _choose,
                  icon: const Icon(Icons.folder_open_outlined),
                  label: Text(l.chooseFile),
                ),
              ),
              if (_fileName case final file?)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text('${l.loadedFile} · $file'),
                ),
              const SizedBox(height: 10),
              TextField(
                key: const ValueKey('snapshot-json'),
                controller: _source,
                minLines: 4,
                maxLines: 7,
                keyboardType: TextInputType.multiline,
                readOnly: _busy,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(
                  labelText: l.paste,
                  alignLabelWithHint: true,
                ),
                onChanged: (_) {
                  if (_fileContents != null) {
                    setState(() {
                      _fileContents = null;
                      _fileName = null;
                    });
                  }
                },
              ),
            ],
          ),
          if (_issue case final issue?) IssueNotice(l.issue(issue)),
          const SizedBox(height: 6),
          if (_busy) ...[
            LinearProgressIndicator(semanticsLabel: l.importing),
            const SizedBox(height: 12),
          ],
          FilledButton.icon(
            key: const ValueKey('snapshot-save'),
            onPressed: _busy ? null : _save,
            icon: const Icon(Icons.cloud_upload_outlined),
            label: Text(l.submit),
          ),
        ],
      ),
    );
  }
}
