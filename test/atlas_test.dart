import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:dependency_atlas/features/atlas/data/cache.dart';
import 'package:dependency_atlas/features/atlas/data/demo.dart';
import 'package:dependency_atlas/features/atlas/data/gateway.dart';
import 'package:dependency_atlas/features/atlas/domain/atlas.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  final baseline = File('assets/demo/v1.json').readAsStringSync();
  final latest = File('assets/demo/v2.json').readAsStringSync();
  final key = 'c' * 64;
  final newer = GraphImport.parse('Release 2.4', latest);

  test('validates the export before any import request', () {
    expect(newer.graph.project, 'warehouse_console');
    expect(newer.graph.packages.length, 14);
    expect(newer.graph.edgeCount, 23);
    expect(
      GraphImport.parse('Release 2.4', '\uFEFF$latest').graph.edgeCount,
      23,
    );
    for (final invalid in [
      latest.replaceFirst(
        '"root": "warehouse_console"',
        '"root": ["warehouse_console"]',
      ),
      latest.replaceFirst(
        '"name": "inventory_ui"',
        '"name": "warehouse_console"',
      ),
      latest.replaceFirst('"name": "inventory_ui"', '"name": "unknown"'),
      'not json',
    ]) {
      expect(
        () => GraphImport.parse('Release', invalid),
        throwsA(
          isA<AtlasException>().having(
            (value) => value.issue,
            'issue',
            AtlasIssue.invalidGraph,
          ),
        ),
      );
    }
    expect(
      () => GraphImport.parse('Release', 'x' * (maxImportBytes + 1)),
      throwsA(
        isA<AtlasException>().having(
          (value) => value.issue,
          'issue',
          AtlasIssue.tooLarge,
        ),
      ),
    );
  });

  test('finds one shortest path per dependent and compares snapshot versions and edges', () {
    final older = GraphImport.parse('Release 2.3', baseline);
    final old = reverseImpact(older.graph, 'wire_codec');
    final next = reverseImpact(newer.graph, 'wire_codec');
    expect(
      old.singleWhere((item) => item.name == 'dispatch_client').distance,
      2,
    );
    expect(next.singleWhere((item) => item.name == 'dispatch_client').path, [
      'dispatch_client',
      'wire_codec',
    ]);
    expect(
      next.where((item) => item.name == 'warehouse_console'),
      hasLength(1),
    );
    expect(reverseImpact(newer.graph, 'warehouse_console'), isEmpty);
    final delta = compare(older.graph, newer.graph);
    expect(delta.changed, containsAll(['dispatch_client', 'wire_codec']));
    expect(delta.added, isEmpty);
    expect(delta.removed, isEmpty);
  });

  test('terminates reverse traversal through a cycle', () {
    final graph = DependencyGraph.fromJson({
      'root': 'app',
      'packages': [
        const PackageNode('app', '1.0.0', PackageKind.root, ['a']).toJson(),
        const PackageNode('a', '1.0.0', PackageKind.direct, ['b']).toJson(),
        const PackageNode('b', '1.0.0', PackageKind.transitive, ['a']).toJson(),
      ],
    });
    expect(reverseImpact(graph, 'b').map((value) => value.path), [
      ['a', 'b'],
      ['app', 'a', 'b'],
    ]);
  });

  test('encrypts device graph data and binds it to the workspace', () async {
    final cipher = CacheCipher(SecretKey(List.filled(32, 23)));
    final first = await cipher.seal(latest, 'workspace');
    final second = await cipher.seal(latest, 'workspace');
    expect(first, isNot(second));
    expect(await cipher.open(first, 'workspace'), latest);
    expect(
      utf8.decode(first, allowMalformed: true),
      isNot(contains('wire_codec')),
    );
    await expectLater(
      cipher.open(first, 'other'),
      throwsA(isA<SecretBoxAuthenticationError>()),
    );
  });

  test('replays imports by fingerprint in the demo gateway', () async {
    final gateway = DemoAtlasGateway();
    final first = (await gateway.import(newer, null) as Ok<SnapshotInfo>).value;
    final second =
        (await gateway.import(newer, null) as Ok<SnapshotInfo>).value;
    expect(first.id, second.id);
    final dataset =
        (await gateway.snapshot(first.id, null) as Ok<Snapshot>).value;
    expect(Snapshot.fromJson(dataset.toJson()).graph.edgeCount, 23);
    expect(
      (await gateway.catalog(null) as Ok<List<SnapshotInfo>>).value.single.id,
      first.id,
    );
    expect(
      (await gateway.impact(
        first.id,
        'wire_codec',
        null,
      ) as Ok<List<ImpactHit>>).value.length,
      6,
    );
  });

  test(
    'keeps credentials on the configured origin and validates remote paths',
    () async {
      final demo = DemoAtlasGateway();
      final info = (await demo.import(newer, null) as Ok<SnapshotInfo>).value;
      final snapshot =
          (await demo.snapshot(info.id, null) as Ok<Snapshot>).value;
      final calls = <String>[];
      final httpClient = MockClient((request) async {
        expect(request.url.host, 'atlas.example');
        expect(request.followRedirects, isFalse);
        expect(request.headers['authorization'], 'Bearer $key');
        calls.add(request.url.path);
        final body = switch (request.url.path) {
          '/v1/session' => {'ok': true},
          '/v1/import' => {'snapshot': info.toJson()},
          '/v1/snapshots' => {
            'snapshots': [info.toJson()],
          },
          _ when request.url.path.endsWith('/impact') => {
            'hits': [
              {
                'name': 'dispatch_client',
                'distance': 1,
                'path': ['dispatch_client', 'wire_codec'],
              },
            ],
          },
          _ => {'snapshot': snapshot.toJson()},
        };
        return http.Response(jsonEncode(body), 200);
      });
      final origin = Uri.parse('https://atlas.example/');
      final gateway = HttpAtlasGateway(origin, httpClient);
      expect(await gateway.connect(key), isA<Ok<void>>());
      expect(
        (await gateway.import(newer, key) as Ok<SnapshotInfo>).value.id,
        info.id,
      );
      expect(await gateway.catalog(key), isA<Ok<List<SnapshotInfo>>>());
      expect(
        (await gateway.snapshot(
          info.id,
          key,
        ) as Ok<Snapshot>).value.graph.packages,
        hasLength(14),
      );
      expect(
        (await gateway.impact(
          info.id,
          'wire_codec',
          key,
        ) as Ok<List<ImpactHit>>).value.single.distance,
        1,
      );
      expect(calls, hasLength(5));
      expect(
        (await gateway.catalog(null) as Err<List<SnapshotInfo>>).issue,
        AtlasIssue.unauthorized,
      );
      expect(
        allowedOrigin(Uri.parse('http://10.0.2.2:8794/'), debug: true),
        isTrue,
      );
      expect(
        allowedOrigin(Uri.parse('http://10.0.2.2:8794/'), debug: false),
        isFalse,
      );
    },
  );
}
