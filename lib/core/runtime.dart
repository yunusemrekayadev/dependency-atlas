import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../features/atlas/data/cache.dart';
import '../features/atlas/data/demo.dart';
import '../features/atlas/data/gateway.dart';
import '../features/atlas/domain/atlas.dart';

class AtlasRuntime {
  const AtlasRuntime(this.gateway, this.cache, {this.seed, this.close});
  final AtlasGateway gateway;
  final AtlasCache cache;
  final Future<void> Function(List<Snapshot>)? seed;
  final void Function()? close;

  static Future<AtlasRuntime> open({String? namespace}) async {
    const mode = String.fromEnvironment('ATLAS_BACKEND', defaultValue: 'demo');
    const endpoint = String.fromEnvironment('ATLAS_API_URL');
    if (mode != 'demo' && mode != 'neo4j') {
      throw const FormatException('Invalid backend mode.');
    }
    final url = mode == 'demo' ? null : Uri.parse(endpoint);
    if (url != null && !allowedOrigin(url, debug: kDebugMode)) {
      throw const FormatException('Invalid gateway origin.');
    }
    final digest = await Sha256().hash(
      utf8.encode('${url?.origin ?? 'demo'}:${namespace ?? ''}'),
    );
    final scope =
        'atlas_${digest.bytes.take(14).map((octet) => octet.toRadixString(16).padLeft(2, '0')).join()}';
    const vault = FlutterSecureStorage();
    final directory = await getApplicationSupportDirectory();
    final file = File.fromUri(directory.uri.resolve('$scope.cache'));
    final cache = FileAtlasCache(
      file,
      await CacheCipher.device(vault, scope),
      vault,
      scope,
    );
    if (url == null) {
      final demo = DemoAtlasGateway();
      return AtlasRuntime(demo, cache, seed: demo.setup);
    }
    final httpClient = http.Client();
    return AtlasRuntime(
      HttpAtlasGateway(url, httpClient),
      cache,
      close: httpClient.close,
    );
  }
}
