import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../domain/atlas.dart';

class CacheCipher {
  const CacheCipher(this.key);
  final SecretKey key;
  static final _algorithm = AesGcm.with256bits();

  static Future<CacheCipher> device(
    FlutterSecureStorage storage,
    String scope,
  ) async {
    final current = await storage.read(key: '$scope.vault');
    if (current != null) return CacheCipher(SecretKey(base64Decode(current)));
    final key = await _algorithm.newSecretKey();
    await storage.write(
      key: '$scope.vault',
      value: base64Encode(await key.extractBytes()),
    );
    return CacheCipher(key);
  }

  Future<List<int>> seal(String value, String scope) async =>
      (await _algorithm.encrypt(
        utf8.encode(value),
        secretKey: key,
        aad: utf8.encode('atlas-v1:$scope'),
      )).concatenation();

  Future<String> open(List<int> value, String scope) async => utf8.decode(
    await _algorithm.decrypt(
      SecretBox.fromConcatenation(value, nonceLength: 12, macLength: 16),
      secretKey: key,
      aad: utf8.encode('atlas-v1:$scope'),
    ),
  );
}

class FileAtlasCache implements AtlasCache {
  const FileAtlasCache(this.file, this.cipher, this.vault, this.scope);
  final File file;
  final CacheCipher cipher;
  final FlutterSecureStorage vault;
  final String scope;

  @override
  Future<List<Snapshot>> load() async {
    if (!await file.exists()) return [];
    if (await file.length() > 20000000) {
      throw const FormatException('Invalid cache length.');
    }
    final raw = jsonDecode(await cipher.open(await file.readAsBytes(), scope));
    if (raw is! List<Object?> || raw.length > 16) {
      throw const FormatException('Invalid encrypted cache.');
    }
    return raw.map((item) => Snapshot.fromJson(object(item))).toList();
  }

  @override
  Future<void> write(List<Snapshot> items) async {
    final contents = jsonEncode(
      items.map((snapshot) => snapshot.toJson()).toList(),
    );
    final temporary = File('${file.path}.tmp');
    await temporary.writeAsBytes(
      await cipher.seal(contents, scope),
      flush: true,
    );
    await temporary.rename(file.path);
  }

  @override
  Future<String?> readKey() => vault.read(key: '$scope.access');

  @override
  Future<void> saveKey(String? key) =>
      vault.write(key: '$scope.access', value: key);
}
