# Dependency Atlas

Dependency Atlas is a Flutter tool for answering a common upgrade question. Which parts of a Dart project depend on the package I am about to change? Import a resolved dependency export, inspect the package graph, and compare it with another snapshot of the same project.

[![Dependency Atlas CI](https://github.com/yunusemrekayadev/dependency-atlas/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/yunusemrekayadev/dependency-atlas/actions/workflows/ci.yml)

## Screenshots

### Light theme

| Projects | Package graph | Reverse impact |
| --- | --- | --- |
| <img src="docs/screenshots/projects.png" width="200" alt="Project catalog with the blueprint hero, the import button, and snapshot history"> | <img src="docs/screenshots/graph.png" width="200" alt="Package graph with the selected package card and kind-colored dependencies"> | <img src="docs/screenshots/impact.png" width="200" alt="Reverse dependency paths to wire_codec with hop pills"> |

| Compare releases | Settings | Import snapshot |
| --- | --- | --- |
| <img src="docs/screenshots/compare.png" width="200" alt="Release comparison with changed package versions"> | <img src="docs/screenshots/settings.png" width="200" alt="Settings with preference and connection cards"> | <img src="docs/screenshots/import.png" width="200" alt="Snapshot import form in a section card"> |

### Dark theme

| Projects | Package graph | Reverse impact |
| --- | --- | --- |
| <img src="docs/screenshots/projects-dark.png" width="200" alt="Project catalog with the blueprint hero, the import button, and snapshot history in the dark theme"> | <img src="docs/screenshots/graph-dark.png" width="200" alt="Package graph with the selected package card and kind-colored dependencies in the dark theme"> | <img src="docs/screenshots/impact-dark.png" width="200" alt="Reverse dependency paths to wire_codec with hop pills in the dark theme"> |

| Compare releases | Settings | Import snapshot |
| --- | --- | --- |
| <img src="docs/screenshots/compare-dark.png" width="200" alt="Release comparison with changed package versions in the dark theme"> | <img src="docs/screenshots/settings-dark.png" width="200" alt="Settings with preference and connection cards in the dark theme"> | <img src="docs/screenshots/import-dark.png" width="200" alt="Snapshot import form in a section card in the dark theme"> |

### Turkish

| Projeler | Ters bağımlılık etkisi | Karşılaştır (koyu) | Ayarlar (koyu) |
| --- | --- | --- | --- |
| <img src="docs/screenshots/projects-tr.png" width="200" alt="Turkish project catalog"> | <img src="docs/screenshots/impact-tr.png" width="200" alt="Turkish reverse impact"> | <img src="docs/screenshots/compare-tr-dark.png" width="200" alt="Turkish release comparison in the dark theme"> | <img src="docs/screenshots/settings-tr-dark.png" width="200" alt="Turkish settings in the dark theme"> |

Every screen is also captured as `*-tr.png` and `*-tr-dark.png` in [`docs/screenshots`](docs/screenshots).

## Features

- Import JSON from `dart pub deps --json` or `flutter pub deps --json` using the file picker or paste.
- Navigate outgoing dependencies and inspect the resolved version and dependency type of a package.
- Find every direct and transitive dependent of a selected package. Each result shows one shortest path.
- Compare snapshots for added and removed packages, plus changes to versions, dependency types, and outgoing edges.
- Inspect recently opened graphs offline. The app labels impact computed from the device cache.
- English and Turkish, light/dark/system appearance, and a demo with two snapshots.

## Design and theming

The interface uses Material 3 with a deep blueprint-teal palette and a bright mint accent. All tokens live in [`lib/core/theme.dart`](lib/core/theme.dart).

- `buildAtlasTheme(Brightness)` derives the color scheme from a teal seed (`#1D6B62`) with tuned cool surfaces and styles cards, chips, filled inputs, dropdown menus, buttons, dialogs, and snack bars in one place.
- The `AtlasPalette` theme extension holds the hero gradient, the mint accent, a color for each package kind (root, direct, dev, transitive), and the added, removed, and changed diff colors. Each token has a light and a dark value, and widgets read them through `context.atlas`.
- The graph page shows snapshot facts as pills, the selected package on the hero gradient, dependencies with kind-colored icons, impact paths with hop pills, and release diffs grouped by change type.
- The app follows the system light or dark mode by default, and Settings can force either one. Every screen is designed for both English and Turkish.

## Technology and decisions

| Technology | Role |
| --- | --- |
| Flutter 3.47.7, Dart 3.13.5, Material 3 | Typed Android/iOS UI, adaptive layout, ARB localization, and keyboard and screen-reader navigation. |
| Feature-first layers, Riverpod, go_router | Domain models and contracts are separate from IO and UI. Riverpod injects the gateway and cache and scopes concurrent queries to a snapshot and selected package. |
| Neo4j, Cypher, Node.js 24 | Native graph relationships model directed package dependencies. Parameterized queries find a shortest path from each affected consumer in the selected snapshot. |
| AES-256-GCM and secure storage | Bind the encrypted snapshot cache to its configured endpoint and protect credentials and keys through the OS vault. |
| GitHub Actions, flutter_lints | Run static analysis, enforce a 60% line coverage floor, build an Android demo APK, and exercise the real Neo4j fixture. |

## Architecture

```mermaid
flowchart LR
  UI["Flutter catalog, import, and package views"] --> R["Riverpod controllers and query families"]
  R --> D["Graph domain and contracts"]
  D --> H["HTTP gateway adapter"]
  D --> C["Encrypted file cache"]
  H --> A["Node gateway"]
  A --> N["Neo4j"]
  C --> K["OS secure storage"]
  C --> B["Offline reverse breadth-first search"]
```

```mermaid
erDiagram
  PROJECT ||--o{ SNAPSHOT : HAS_SNAPSHOT
  SNAPSHOT ||--|{ PACKAGE : CONTAINS
  PACKAGE }o--o{ PACKAGE : DEPENDS_ON
  PROJECT {
    string name PK
  }
  SNAPSHOT {
    string id PK
    string project
    string label
    string fingerprint
    string createdAt
    int packageCount
    int edgeCount
  }
  PACKAGE {
    string snapshot PK
    string name PK
    string version
    string kind
  }
```

A snapshot stores one package node per resolved package. Its edges stay inside that snapshot. The gateway hashes the sorted graph to produce a content fingerprint, then hashes the project, label, and fingerprint into the snapshot ID. A repeated import returns the existing snapshot. Unique constraints and one write transaction protect concurrent imports.

The import accepts one root, at most 512 packages and 12,000 distinct edges, and checks every edge endpoint. It keeps package names, versions, kinds, and dependency names. Export fields such as local source paths are excluded from the stored graph. The gateway catalog returns the latest 100 snapshots in the workspace. The device caches up to 12 opened or imported snapshots.

[Dart dependency exports](https://dart.dev/tools/pub/cmd/pub-deps) · [Cypher variable-length paths](https://neo4j.com/docs/cypher-manual/current/patterns/variable-length-paths/) · [Neo4j JavaScript driver](https://neo4j.com/docs/javascript-manual/current/install/)

## Project structure

```text
dependency-atlas/
├── .github/workflows/ci.yml
├── android/
├── ios/
├── assets/demo/
├── backend/
│   ├── atlas.test.mjs
│   ├── compose.yml
│   ├── configure.mjs
│   ├── graph.mjs
│   ├── protocol.mjs
│   └── server.mjs
├── integration_test/
├── lib/
│   ├── core/
│   ├── features/atlas/
│   │   ├── data/
│   │   ├── domain/
│   │   └── presentation/
│   ├── l10n/
│   └── main.dart
├── test/
└── pubspec.yaml
```

## Run the demo

Install Flutter 3.47.7. Run these commands from the project root with an Android emulator or an iOS simulator selected. iOS builds require macOS and Xcode.

```sh
flutter pub get --enforce-lockfile
flutter run
```

Open the `warehouse_console` snapshot labeled **2.4.0**. Select `wire_codec` to see that `dispatch_client` depends on it directly. In **Compare**, select **2.3.0** to see the earlier version and dependency changes.

## Run the Neo4j workspace

Install Node.js 24 and Docker Compose.

```sh
npm --prefix backend ci
node backend/configure.mjs --prepare
docker compose --env-file backend/.env -p dependency-atlas -f backend/compose.yml up -d
node --env-file=backend/.env backend/configure.mjs
node --env-file=backend/.env backend/server.mjs
```

The fixture uses Neo4j Community 2026.10.2 at host Bolt port 17687 and the gateway at port 8794. The setup command creates unique constraints for project names, snapshot IDs, and snapshot/package pairs, plus a history index. Credentials are generated in the ignored `backend/.env`.

Copy the root `.env.example` to an ignored `.env`. For Android Emulator the API origin is `http://10.0.2.2:8794/`.

```sh
flutter run --dart-define-from-file=.env
```

Enter the generated `ATLAS_ACCESS_KEY` in **Settings → Gateway access key**. In a separate Dart project, resolve dependencies and export the graph.

```sh
dart pub get
dart pub deps --json > deps.json
```

Use `flutter pub get` and `flutter pub deps --json` for Flutter projects. Then choose `deps.json` in the app and enter a release or build label. Workspace exports with multiple roots require a single-root export. The gateway uses the root package name as the project identifier.

### Deployment configuration

Run the gateway behind HTTPS ingress and keep Bolt on a private network. Use a TLS Neo4j URI and a runtime role with only graph read/write permissions when your deployment supports fine-grained roles. Create the constraints by running `backend/configure.mjs` with an administrator on the intended database. Provide `ATLAS_GRAPH_URI`, `ATLAS_GRAPH_USER`, `ATLAS_GRAPH_PASSWORD`, `ATLAS_GRAPH_DATABASE`, and `ATLAS_ACCESS_KEY` from deployment environment variables or a secrets manager. The workspace uses one pre-provisioned access key. Use ingress rate limits and avoid logging auth headers or import bodies. The app accepts cleartext on debug loopback endpoints for local testing.

## Tests and delivery

```sh
flutter analyze --no-pub
flutter test --no-pub --coverage
dart run tool/check_coverage.dart
npm --prefix backend test
flutter test --no-pub integration_test -d emulator-5554
```

Set `ATLAS_LIVE_TEST=1` and run `node --env-file=backend/.env --test backend/atlas.test.mjs` against the fixture. The suite verifies concurrent import deduplication, authenticated routes, and revision-scoped shortest paths. For live Android integration, pass an ignored JSON defines file with `ATLAS_BACKEND=neo4j`, the emulator API origin as `ATLAS_API_URL`, and the fixture credential as `ATLAS_TEST_KEY`.

The Android test imports a snapshot, verifies its Neo4j result, reopens the encrypted cache, and verifies the offline path. The `main`, `dev`, and `test` branches have matching GitHub environments. The workflow records a preview after verification and attaches a debug APK. Use Conventional Commits, for example `feat: compare dependency edges between snapshots`.

## Next improvements

Add workspace-aware imports, catalog pagination, per-user access, and a CI token scoped to importing snapshots during builds.

## License

[MIT](LICENSE).
