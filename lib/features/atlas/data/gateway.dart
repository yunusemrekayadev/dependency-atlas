import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../domain/atlas.dart';

bool allowedOrigin(Uri url, {required bool debug}) =>
    url.userInfo.isEmpty &&
    url.host.isNotEmpty &&
    !url.hasQuery &&
    !url.hasFragment &&
    (url.path.isEmpty || url.path == '/') &&
    (url.scheme == 'https' ||
        debug &&
            url.scheme == 'http' &&
            const {'localhost', '127.0.0.1', '10.0.2.2'}.contains(url.host));

class HttpAtlasGateway implements AtlasGateway {
  const HttpAtlasGateway(this.origin, this.client);
  final Uri origin;
  final http.Client client;

  @override
  bool get demo => false;

  Future<Map<String, Object?>> _call(
    String? key,
    String route, {
    Map<String, Object>? body,
  }) async {
    if (key == null) throw const AtlasException(AtlasIssue.unauthorized);
    final request = http.Request(
      body == null ? 'GET' : 'POST',
      origin.resolve(route),
    );
    request.followRedirects = false;
    request.headers['authorization'] = 'Bearer $key';
    if (body != null) {
      request.headers['content-type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    final response = await client.send(request);
    if (response.statusCode != 200) {
      final draining = response.stream.listen((_) {});
      await draining.cancel();
      throw AtlasException(switch (response.statusCode) {
        400 || 415 => AtlasIssue.invalidGraph,
        401 || 403 => AtlasIssue.unauthorized,
        404 => AtlasIssue.missing,
        413 => AtlasIssue.tooLarge,
        _ => AtlasIssue.unavailable,
      });
    }
    const limit = 16000000;
    final result = <int>[];
    await for (final block in response.stream) {
      if (result.length + block.length > limit) {
        throw const AtlasException(AtlasIssue.tooLarge);
      }
      result.addAll(block);
    }
    return object(jsonDecode(utf8.decode(result)));
  }

  Future<Result<T>> _protect<T>(Future<T> Function() work) async {
    try {
      return Ok(await work().timeout(const Duration(seconds: 14)));
    } on AtlasException catch (error) {
      return Err(error.issue);
    } on Exception {
      return const Err(AtlasIssue.unavailable);
    } on ArgumentError {
      return const Err(AtlasIssue.unavailable);
    }
  }

  @override
  Future<Result<void>> connect(String key) => _protect(() async {
    final value = await _call(key, 'v1/session');
    if (value['ok'] != true) throw const FormatException('Invalid session.');
  });

  @override
  Future<Result<List<SnapshotInfo>>> catalog(String? key) => _protect(() async {
    final result = await _call(key, 'v1/snapshots');
    final rows = field<List<Object?>>(result, 'snapshots');
    if (rows.length > 100) throw const FormatException('Invalid catalog.');
    return rows.map((value) => SnapshotInfo.fromJson(object(value))).toList();
  });

  @override
  Future<Result<Snapshot>> snapshot(String id, String? key) =>
      _protect(() async {
        if (!validId(id)) throw const AtlasException(AtlasIssue.missing);
        final raw = await _call(key, 'v1/snapshots/$id');
        final result = Snapshot.fromJson(object(raw['snapshot']));
        if (result.info.id != id) {
          throw const FormatException('Unexpected snapshot ID.');
        }
        return result;
      });

  @override
  Future<Result<SnapshotInfo>> import(GraphImport input, String? key) =>
      _protect(() async {
        final raw = await _call(key, 'v1/import', body: input.toJson());
        return SnapshotInfo.fromJson(object(raw['snapshot']));
      });

  @override
  Future<Result<List<ImpactHit>>> impact(
    String id,
    String target,
    String? key,
  ) => _protect(() async {
    if (!validId(id) || !validName(target)) {
      throw const AtlasException(AtlasIssue.missing);
    }
    final route = Uri(
      path: 'v1/snapshots/$id/impact',
      queryParameters: {'target': target},
    );
    final raw = await _call(key, route.toString());
    final rows = field<List<Object?>>(raw, 'hits');
    if (rows.length >= maxPackages) {
      throw const FormatException('Invalid result size.');
    }
    return rows
        .map((value) => ImpactHit.fromJson(object(value), target))
        .toList();
  });
}
