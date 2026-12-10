import 'dart:io';

import 'package:dependency_atlas/core/preferences.dart';
import 'package:dependency_atlas/core/runtime.dart';
import 'package:dependency_atlas/features/atlas/data/demo.dart';
import 'package:dependency_atlas/features/atlas/domain/atlas.dart';
import 'package:dependency_atlas/features/atlas/presentation/app.dart';
import 'package:dependency_atlas/features/atlas/presentation/providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/memory_cache.dart';

void main() {
  Finder id(String key) => find.byKey(ValueKey(key));
  Future<void> tap(WidgetTester tester, Finder finder) async {
    if (finder.hitTestable().evaluate().isEmpty) {
      await tester.ensureVisible(finder);
    }
    await tester.tap(finder.hitTestable().first);
    await tester.pumpAndSettle();
  }

  Future<void> show(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(500, 820);
    addTearDown(tester.view.reset);
    final gateway = DemoAtlasGateway();
    for (final version in [1, 2]) {
      final graph = File('assets/demo/v$version.json').readAsStringSync();
      await tester.runAsync(
        () =>
            gateway.import(GraphImport.parse('Release $version', graph), null),
      );
    }
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          runtimeProvider.overrideWithValue(
            AtlasRuntime(gateway, MemoryCache()),
          ),
        ],
        child: const AtlasApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('navigates dependency edges and compares releases', (
    tester,
  ) async {
    await show(tester);
    await tap(tester, id('snapshot-Release 2'));
    await tap(tester, id('dependency-dispatch_client'));
    await tap(tester, id('dependency-wire_codec'));
    await tap(tester, id('tab-impact'));
    expect(find.text('Calculated from the demo graph.'), findsOneWidget);
    expect(id('hit-dispatch_client'), findsOneWidget);
    await tap(tester, id('tab-compare'));
    expect(find.text('Changed'), findsOneWidget);
    expect(find.text('1.4.0 → 1.5.0'), findsOneWidget);
  });

  testWidgets('validates an import and changes language and appearance', (
    tester,
  ) async {
    await show(tester);
    await tap(tester, id('import-open'));
    await tap(tester, id('snapshot-save'));
    expect(
      find.text(
        'Use a valid single-root Dart dependency export and a snapshot label.',
      ),
      findsOneWidget,
    );
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap(tester, id('settings'));
    await tap(tester, id('theme'));
    await tap(tester, find.text('Dark').last);
    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
      ThemeMode.dark,
    );
    await tap(tester, id('language'));
    await tap(tester, find.text('Türkçe').last);
    expect(find.text('Ayarlar'), findsOneWidget);
    await tap(tester, id('theme'));
    await tap(tester, find.text('Açık').last);
    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
      ThemeMode.light,
    );
  });

  testWidgets('localizes the startup failure', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          initialPreferences.overrideWithValue(
            const Preferences(null, language: 'tr'),
          ),
        ],
        child: const AtlasApp(ready: false),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Bağımlılık Atlası başlatılamadı. Sunucuyu ve cihaz depolamasını kontrol edin.',
      ),
      findsOneWidget,
    );
  });
}
