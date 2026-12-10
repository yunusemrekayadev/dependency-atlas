import 'package:dependency_atlas/core/runtime.dart';
import 'package:dependency_atlas/features/atlas/presentation/app.dart';
import 'package:dependency_atlas/features/atlas/presentation/providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const live = String.fromEnvironment('ATLAS_BACKEND') == 'neo4j';
  const token = String.fromEnvironment('ATLAS_TEST_KEY');
  Finder id(String name) => find.byKey(ValueKey(name));

  Future<void> wait(WidgetTester tester, Finder finder) async {
    for (var i = 0; i < 160; i++) {
      if (finder.evaluate().isNotEmpty) return;
      final snackbar = find.byType(SnackBar).evaluate().firstOrNull?.widget;
      if (snackbar case SnackBar(content: Text(data: final String message))) {
        fail('App message: $message');
      }
      await tester.pump(const Duration(milliseconds: 125));
    }
    expect(finder, findsWidgets);
  }

  Future<void> tap(
    WidgetTester tester,
    Finder finder, {
    bool scroll = false,
  }) async {
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump(const Duration(milliseconds: 280));
    final visible = finder.hitTestable();
    if (scroll) {
      final list = find.byType(Scrollable).first;
      for (var i = 0; i < 10 && visible.evaluate().isEmpty; i++) {
        await tester.drag(list, const Offset(0, -115));
        await tester.pump(const Duration(milliseconds: 180));
      }
    }
    await wait(tester, visible);
    await tester.tap(visible.first);
    await tester.pump(const Duration(milliseconds: 320));
  }

  Future<void> back(WidgetTester tester) async {
    await tester.pageBack();
    await tester.pump(const Duration(milliseconds: 360));
  }

  testWidgets(
    'imports a revision, inspects impact, and reopens the encrypted snapshot offline',
    (tester) async {
      final scope = DateTime.now().microsecondsSinceEpoch.toString();
      final name = 'Release ${scope.substring(scope.length - 7)}';
      Future<void> show() async {
        final runtime = await AtlasRuntime.open(namespace: scope);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              runtimeProvider.overrideWith((ref) {
                if (runtime.close case final close?) ref.onDispose(close);
                return runtime;
              }),
            ],
            child: const AtlasApp(),
          ),
        );
        await wait(tester, id('settings'));
      }

      Future<void> wireCodec() async {
        await tap(tester, id('dependency-dispatch_client'), scroll: true);
        await tap(tester, id('dependency-wire_codec'), scroll: true);
        await tap(tester, id('tab-impact'));
        await wait(tester, id('impact-source'));
        expect(id('hit-dispatch_client'), findsOneWidget);
      }

      await show();
      if (live) {
        expect(token, hasLength(64));
        await tap(tester, id('settings'));
        await tester.enterText(id('access-key'), token);
        await tap(tester, id('connect'), scroll: true);
        await wait(tester, find.text('Connected to Neo4j'));
        await back(tester);
      }
      await tap(tester, id('import-open'));
      await tester.enterText(id('snapshot-label'), name);
      await tester.enterText(
        id('snapshot-json'),
        await rootBundle.loadString('assets/demo/v2.json'),
      );
      await tap(tester, id('snapshot-save'), scroll: true);
      await wait(tester, id('selected-package'));
      await wireCodec();
      expect(
        find.text(
          live ? 'Calculated in Neo4j.' : 'Calculated from the demo graph.',
        ),
        findsOneWidget,
      );
      final hit = id('hit-dispatch_client');
      expect(
        find.descendant(of: hit, matching: find.text('1 hop')),
        findsOneWidget,
      );
      await back(tester);
      if (live) {
        await tap(tester, id('settings'));
        await tap(tester, id('disconnect'), scroll: true);
        await wait(tester, id('access-key'));
        await back(tester);
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 400));
      await show();
      await tap(tester, id('snapshot-$name'), scroll: true);
      await wireCodec();
      expect(
        find.text(
          live
              ? 'Calculated from the cached snapshot.'
              : 'Calculated from the demo graph.',
        ),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 350));
    },
    timeout: const Timeout(Duration(minutes: 4)),
  );
}
