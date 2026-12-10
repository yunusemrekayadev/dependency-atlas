import 'dart:collection';
import 'dart:convert';

const maxImportBytes = 1500000;
const maxPackages = 512;
const maxEdges = 12000;

enum PackageKind { root, direct, dev, transitive }

enum AtlasIssue {
  invalidGraph,
  tooLarge,
  unavailable,
  unauthorized,
  missing,
  storage,
}

sealed class Result<T> {
  const Result();
}

class Ok<T> extends Result<T> {
  const Ok(this.value);
  final T value;
}

class Err<T> extends Result<T> {
  const Err(this.issue);
  final AtlasIssue issue;
}

class AtlasException implements Exception {
  const AtlasException(this.issue);
  final AtlasIssue issue;
}

Map<String, Object?> object(Object? value) {
  if (value is Map<String, Object?>) return value;
  throw const FormatException('An object is required.');
}

T field<T>(Map<String, Object?> json, String name) {
  if (json[name] case final T value) return value;
  throw FormatException('Invalid field: $name');
}

bool validName(String value) =>
    RegExp(r'^[a-z][a-z0-9_]{0,79}$').hasMatch(value);
bool validId(String value) => RegExp(r'^[a-f0-9]{64}$').hasMatch(value);
bool validLabel(String value) => RegExp(
  r'^[\p{L}\p{N}][\p{L}\p{N} ._+()\-]{0,47}$',
  unicode: true,
).hasMatch(value);

class PackageNode {
  const PackageNode(this.name, this.version, this.kind, this.dependencies);
  factory PackageNode.fromJson(Map<String, Object?> json) {
    final name = field<String>(json, 'name');
    final version = field<String>(json, 'version');
    final kind = PackageKind.values.byName(field(json, 'kind'));
    final raw = field<List<Object?>>(json, 'dependencies');
    if (!validName(name) ||
        !RegExp(r'^[0-9A-Za-z][0-9A-Za-z.+-]{0,95}$').hasMatch(version) ||
        raw.length > maxPackages ||
        raw.any((value) => value is! String || !validName(value))) {
      throw const FormatException('Invalid package.');
    }
    final edges = raw.cast<String>().toSet().toList()..sort();
    return PackageNode(name, version, kind, List.unmodifiable(edges));
  }
  final String name;
  final String version;
  final PackageKind kind;
  final List<String> dependencies;
  Map<String, Object> toJson() => {
    'name': name,
    'version': version,
    'kind': kind.name,
    'dependencies': dependencies,
  };
}

class DependencyGraph {
  DependencyGraph._(this.project, this.packages);
  factory DependencyGraph.fromJson(Map<String, Object?> json) {
    final project = field<String>(json, 'root');
    final raw = field<List<Object?>>(json, 'packages');
    if (!validName(project) || raw.isEmpty || raw.length > maxPackages) {
      throw const FormatException('Invalid package export.');
    }
    final packages = <String, PackageNode>{};
    var edges = 0;
    for (final entry in raw) {
      final package = PackageNode.fromJson(object(entry));
      if (packages.containsKey(package.name) ||
          (package.kind == PackageKind.root) != (package.name == project)) {
        throw const FormatException('Duplicate package or invalid root.');
      }
      edges += package.dependencies.length;
      packages[package.name] = package;
    }
    if (edges > maxEdges ||
        !packages.containsKey(project) ||
        packages.values.any(
          (entry) => entry.dependencies.any(
            (name) => name == entry.name || !packages.containsKey(name),
          ),
        )) {
      throw const FormatException('Invalid dependency edge.');
    }
    final sorted = packages.keys.toList()..sort();
    return DependencyGraph._(
      project,
      Map.unmodifiable({for (final name in sorted) name: packages[name]!}),
    );
  }
  final String project;
  final Map<String, PackageNode> packages;
  int get edgeCount =>
      packages.values.fold(0, (sum, node) => sum + node.dependencies.length);

  Map<String, Object> toJson() => {
    'root': project,
    'packages': packages.values.map((node) => node.toJson()).toList(),
  };
}

class GraphImport {
  const GraphImport(this.label, this.graph);
  factory GraphImport.parse(String label, String input) {
    if (input.length > maxImportBytes ||
        utf8.encode(input).length > maxImportBytes) {
      throw const AtlasException(AtlasIssue.tooLarge);
    }
    final clean = label.trim();
    if (!validLabel(clean)) throw const AtlasException(AtlasIssue.invalidGraph);
    try {
      final decoded = object(
        jsonDecode(input.startsWith('\uFEFF') ? input.substring(1) : input),
      );
      return GraphImport(clean, DependencyGraph.fromJson(decoded));
    } on FormatException {
      throw const AtlasException(AtlasIssue.invalidGraph);
    } on ArgumentError {
      throw const AtlasException(AtlasIssue.invalidGraph);
    }
  }
  final String label;
  final DependencyGraph graph;
  Map<String, Object> toJson() => {'label': label, 'export': graph.toJson()};
}

class SnapshotInfo {
  const SnapshotInfo({
    required this.id,
    required this.project,
    required this.label,
    required this.fingerprint,
    required this.createdAt,
    required this.packageCount,
    required this.edgeCount,
  });

  factory SnapshotInfo.fromJson(Map<String, Object?> json) {
    final id = field<String>(json, 'id');
    final project = field<String>(json, 'project');
    final label = field<String>(json, 'label');
    final fingerprint = field<String>(json, 'fingerprint');
    final packageCount = field<int>(json, 'packageCount');
    final edgeCount = field<int>(json, 'edgeCount');
    if (!validId(id) ||
        !validId(fingerprint) ||
        !validName(project) ||
        !validLabel(label) ||
        packageCount < 1 ||
        packageCount > maxPackages ||
        edgeCount < 0 ||
        edgeCount > maxEdges) {
      throw const FormatException('Invalid snapshot.');
    }
    return SnapshotInfo(
      id: id,
      project: project,
      label: label,
      fingerprint: fingerprint,
      createdAt: DateTime.parse(field(json, 'createdAt')).toUtc(),
      packageCount: packageCount,
      edgeCount: edgeCount,
    );
  }
  final String id;
  final String project;
  final String label;
  final String fingerprint;
  final DateTime createdAt;
  final int packageCount;
  final int edgeCount;
  Map<String, Object> toJson() => {
    'id': id,
    'project': project,
    'label': label,
    'fingerprint': fingerprint,
    'createdAt': createdAt.toIso8601String(),
    'packageCount': packageCount,
    'edgeCount': edgeCount,
  };
}

class Snapshot {
  const Snapshot(this.info, this.graph);
  factory Snapshot.fromJson(Map<String, Object?> json) {
    final info = SnapshotInfo.fromJson(json);
    final graph = DependencyGraph.fromJson({
      'root': info.project,
      'packages': json['packages'],
    });
    if (graph.packages.length != info.packageCount ||
        graph.edgeCount != info.edgeCount) {
      throw const FormatException('Snapshot totals do not match the graph.');
    }
    return Snapshot(info, graph);
  }
  final SnapshotInfo info;
  final DependencyGraph graph;
  Map<String, Object> toJson() => {
    ...info.toJson(),
    'packages': graph.toJson()['packages']!,
  };
}

class ImpactHit {
  const ImpactHit(this.name, this.path);
  factory ImpactHit.fromJson(Map<String, Object?> value, String target) {
    final name = field<String>(value, 'name');
    final raw = field<List<Object?>>(value, 'path');
    final distance = field<int>(value, 'distance');
    if (raw.length < 2 ||
        raw.length > maxPackages ||
        distance != raw.length - 1 ||
        raw.first != name ||
        raw.last != target ||
        raw.any((entry) => entry is! String || !validName(entry))) {
      throw const FormatException('Invalid dependency path.');
    }
    return ImpactHit(name, List.unmodifiable(raw.cast<String>()));
  }
  final String name;
  final List<String> path;
  int get distance => path.length - 1;
}

class SnapshotDiff {
  const SnapshotDiff(this.added, this.removed, this.changed);
  final List<String> added;
  final List<String> removed;
  final List<String> changed;
}

SnapshotDiff compare(DependencyGraph before, DependencyGraph after) {
  final old = before.packages;
  final next = after.packages;
  final added = next.keys.where((name) => !old.containsKey(name)).toList();
  final removed = old.keys.where((name) => !next.containsKey(name)).toList();
  final changed = next.keys.where((name) {
    final previous = old[name];
    if (previous == null) return false;
    final current = next[name]!;
    return previous.version != current.version ||
        previous.kind != current.kind ||
        previous.dependencies.join(',') != current.dependencies.join(',');
  }).toList();
  return SnapshotDiff(added, removed, changed);
}

List<ImpactHit> reverseImpact(DependencyGraph graph, String target) {
  if (!graph.packages.containsKey(target)) return const [];
  final reverse = <String, List<String>>{};
  for (final node in graph.packages.values) {
    for (final dependency in node.dependencies) {
      reverse.putIfAbsent(dependency, () => []).add(node.name);
    }
  }
  final queue = Queue<String>()..add(target);
  final paths = <String, List<String>>{
    target: [target],
  };
  while (queue.isNotEmpty) {
    final current = queue.removeFirst();
    for (final user in reverse[current] ?? const <String>[]) {
      if (paths.containsKey(user)) continue;
      paths[user] = [user, ...paths[current]!];
      queue.add(user);
    }
  }
  return paths.entries
      .where((entry) => entry.key != target)
      .map((entry) => ImpactHit(entry.key, List.unmodifiable(entry.value)))
      .toList()
    ..sort(
      (a, b) => a.distance == b.distance
          ? a.name.compareTo(b.name)
          : a.distance.compareTo(b.distance),
    );
}

abstract interface class AtlasGateway {
  bool get demo;
  Future<Result<void>> connect(String key);
  Future<Result<List<SnapshotInfo>>> catalog(String? key);
  Future<Result<Snapshot>> snapshot(String id, String? key);
  Future<Result<SnapshotInfo>> import(GraphImport input, String? key);
  Future<Result<List<ImpactHit>>> impact(String id, String target, String? key);
}

abstract interface class AtlasCache {
  Future<List<Snapshot>> load();
  Future<void> write(List<Snapshot> items);
  Future<String?> readKey();
  Future<void> saveKey(String? key);
}
