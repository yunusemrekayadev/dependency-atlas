import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/preferences.dart';
import 'core/runtime.dart';
import 'features/atlas/presentation/app.dart';
import 'features/atlas/presentation/providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final preferences = await Preferences.load();
  AtlasRuntime? runtime;
  try {
    runtime = await AtlasRuntime.open();
  } on Exception {
    runtime = null;
  } on ArgumentError {
    runtime = null;
  }
  final active = runtime;
  runApp(
    ProviderScope(
      overrides: [
        initialPreferences.overrideWithValue(preferences),
        if (active != null)
          runtimeProvider.overrideWith((ref) {
            if (active.close case final close?) ref.onDispose(close);
            return active;
          }),
      ],
      child: AtlasApp(ready: active != null),
    ),
  );
}
