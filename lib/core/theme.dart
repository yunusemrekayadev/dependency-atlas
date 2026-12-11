import 'package:flutter/material.dart';

import '../features/atlas/domain/atlas.dart';

/// Brand tokens for Dependency Atlas: a deep blueprint teal with a bright
/// mint accent, a color for each package kind, and diff colors for added,
/// removed, and changed packages.
@immutable
class AtlasPalette extends ThemeExtension<AtlasPalette> {
  const AtlasPalette({
    required this.heroStart,
    required this.heroEnd,
    required this.onHero,
    required this.onHeroMuted,
    required this.accent,
    required this.onAccent,
    required this.root,
    required this.direct,
    required this.dev,
    required this.transitive,
    required this.added,
    required this.removed,
    required this.changed,
  });

  final Color heroStart;
  final Color heroEnd;
  final Color onHero;
  final Color onHeroMuted;
  final Color accent;
  final Color onAccent;
  final Color root;
  final Color direct;
  final Color dev;
  final Color transitive;
  final Color added;
  final Color removed;
  final Color changed;

  static const light = AtlasPalette(
    heroStart: Color(0xff0f3d44),
    heroEnd: Color(0xff1f6b62),
    onHero: Colors.white,
    onHeroMuted: Color(0xffc8e6e0),
    accent: Color(0xff7be3c1),
    onAccent: Color(0xff00382a),
    root: Color(0xff1d6b62),
    direct: Color(0xff2e62c0),
    dev: Color(0xff8a4bb0),
    transitive: Color(0xff5d6b6a),
    added: Color(0xff1f8a55),
    removed: Color(0xffc0392b),
    changed: Color(0xffb26b00),
  );

  static const dark = AtlasPalette(
    heroStart: Color(0xff164e56),
    heroEnd: Color(0xff257a70),
    onHero: Colors.white,
    onHeroMuted: Color(0xffc8e6e0),
    accent: Color(0xff8ff0cf),
    onAccent: Color(0xff00382a),
    root: Color(0xff7fd8c8),
    direct: Color(0xff9dbdff),
    dev: Color(0xffd5a8f5),
    transitive: Color(0xffa9b8b6),
    added: Color(0xff7fe0ab),
    removed: Color(0xffff8a7d),
    changed: Color(0xffffc46b),
  );

  LinearGradient get hero => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [heroStart, heroEnd],
  );

  Color kind(PackageKind kind) => switch (kind) {
    PackageKind.root => root,
    PackageKind.direct => direct,
    PackageKind.dev => dev,
    PackageKind.transitive => transitive,
  };

  @override
  AtlasPalette copyWith({Color? accent}) => AtlasPalette(
    heroStart: heroStart,
    heroEnd: heroEnd,
    onHero: onHero,
    onHeroMuted: onHeroMuted,
    accent: accent ?? this.accent,
    onAccent: onAccent,
    root: root,
    direct: direct,
    dev: dev,
    transitive: transitive,
    added: added,
    removed: removed,
    changed: changed,
  );

  @override
  AtlasPalette lerp(AtlasPalette? other, double t) {
    if (other == null) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return AtlasPalette(
      heroStart: mix(heroStart, other.heroStart),
      heroEnd: mix(heroEnd, other.heroEnd),
      onHero: mix(onHero, other.onHero),
      onHeroMuted: mix(onHeroMuted, other.onHeroMuted),
      accent: mix(accent, other.accent),
      onAccent: mix(onAccent, other.onAccent),
      root: mix(root, other.root),
      direct: mix(direct, other.direct),
      dev: mix(dev, other.dev),
      transitive: mix(transitive, other.transitive),
      added: mix(added, other.added),
      removed: mix(removed, other.removed),
      changed: mix(changed, other.changed),
    );
  }
}

extension AtlasThemeContext on BuildContext {
  AtlasPalette get atlas =>
      Theme.of(this).extension<AtlasPalette>() ?? AtlasPalette.light;
}

ThemeData buildAtlasTheme(Brightness brightness) {
  final light = brightness == Brightness.light;
  final colors =
      ColorScheme.fromSeed(
        seedColor: const Color(0xff1d6b62),
        brightness: brightness,
      ).copyWith(
        surface: light ? const Color(0xfff5f8f7) : const Color(0xff0e1514),
        surfaceContainerLowest: light ? Colors.white : const Color(0xff091010),
        surfaceContainerLow: light
            ? const Color(0xffeef4f2)
            : const Color(0xff141c1b),
        surfaceContainer: light
            ? const Color(0xffe8efed)
            : const Color(0xff192221),
        surfaceContainerHigh: light
            ? const Color(0xffe1e9e7)
            : const Color(0xff212b2a),
        surfaceContainerHighest: light
            ? const Color(0xffd9e3e0)
            : const Color(0xff2a3533),
      );
  final radius = BorderRadius.circular(16);
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: colors,
    brightness: brightness,
  );
  final text = base.textTheme.copyWith(
    headlineMedium: base.textTheme.headlineMedium?.copyWith(
      fontWeight: FontWeight.w800,
      letterSpacing: -0.8,
    ),
    headlineSmall: base.textTheme.headlineSmall?.copyWith(
      fontWeight: FontWeight.w800,
      letterSpacing: -0.5,
    ),
    titleLarge: base.textTheme.titleLarge?.copyWith(
      fontWeight: FontWeight.w800,
      letterSpacing: -0.3,
    ),
    titleMedium: base.textTheme.titleMedium?.copyWith(
      fontWeight: FontWeight.w700,
    ),
    labelLarge: base.textTheme.labelLarge?.copyWith(
      fontWeight: FontWeight.w700,
    ),
  );
  OutlineInputBorder border(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: color, width: width),
      );
  return base.copyWith(
    scaffoldBackgroundColor: colors.surface,
    textTheme: text,
    extensions: [light ? AtlasPalette.light : AtlasPalette.dark],
    appBarTheme: AppBarTheme(
      backgroundColor: colors.surface,
      foregroundColor: colors.onSurface,
      centerTitle: false,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: text.titleLarge?.copyWith(
        color: colors.onSurface,
        fontSize: 22,
        letterSpacing: -0.6,
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: colors.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: colors.outlineVariant.withValues(alpha: 0.7)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: colors.surfaceContainerLow,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: border(colors.outlineVariant),
      enabledBorder: border(colors.outlineVariant),
      focusedBorder: border(colors.primary, 2),
      errorBorder: border(colors.error),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 48),
        shape: RoundedRectangleBorder(borderRadius: radius),
        textStyle: text.labelLarge?.copyWith(fontSize: 15),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 48),
        shape: RoundedRectangleBorder(borderRadius: radius),
        side: BorderSide(color: colors.outline),
        textStyle: text.labelLarge?.copyWith(fontSize: 15),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: radius),
        textStyle: text.labelLarge,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 72,
      elevation: 0,
      backgroundColor: colors.surfaceContainerLow,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => text.labelMedium?.copyWith(
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w800
              : FontWeight.w500,
        ),
      ),
    ),
    badgeTheme: BadgeThemeData(
      backgroundColor: light
          ? AtlasPalette.light.accent
          : AtlasPalette.dark.accent,
      textColor: light
          ? AtlasPalette.light.onAccent
          : AtlasPalette.dark.onAccent,
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: radius),
        textStyle: text.labelLarge,
      ),
    ),
    checkboxTheme: CheckboxThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: colors.surfaceContainerLow,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    chipTheme: ChipThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      side: BorderSide(color: colors.outlineVariant),
      labelStyle: text.labelLarge,
    ),
    switchTheme: SwitchThemeData(
      thumbIcon: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? const Icon(Icons.check_rounded)
            : null,
      ),
    ),
    listTileTheme: ListTileThemeData(
      shape: RoundedRectangleBorder(borderRadius: radius),
    ),
    dialogTheme: DialogThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: radius),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: colors.primary,
      linearTrackColor: colors.primaryContainer,
    ),
    dividerTheme: DividerThemeData(color: colors.outlineVariant, space: 1),
  );
}
