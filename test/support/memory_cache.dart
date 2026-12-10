import 'package:dependency_atlas/features/atlas/domain/atlas.dart';

class MemoryCache implements AtlasCache {
  List<Snapshot> entries = [];
  String? key;

  @override
  Future<List<Snapshot>> load() async => entries;

  @override
  Future<void> write(List<Snapshot> items) async {
    entries = List.of(items);
  }

  @override
  Future<String?> readKey() async => key;

  @override
  Future<void> saveKey(String? value) async {
    key = value;
  }
}
