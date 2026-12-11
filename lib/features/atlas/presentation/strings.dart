import 'package:flutter/material.dart';

import '../../../core/theme.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/atlas.dart';

AppLocalizations labels(BuildContext context) => AppLocalizations.of(context)!;

extension AtlasStrings on AppLocalizations {
  String issue(AtlasIssue value) => switch (value) {
    AtlasIssue.invalidGraph => invalidGraph,
    AtlasIssue.tooLarge => tooLarge,
    AtlasIssue.unavailable => unavailable,
    AtlasIssue.unauthorized => unauthorized,
    AtlasIssue.missing => missing,
    AtlasIssue.storage => storage,
  };
  String kind(PackageKind value) => switch (value) {
    PackageKind.root => root,
    PackageKind.direct => direct,
    PackageKind.dev => dev,
    PackageKind.transitive => transitive,
  };
}

void feedback(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

class PageColumn extends StatelessWidget {
  const PageColumn({required this.children, super.key});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 860),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
        children: children,
      ),
    ),
  );
}

/// Rounded card with an icon-led title for grouping related content.
class SectionCard extends StatelessWidget {
  const SectionCard({
    required this.children,
    this.icon,
    this.title,
    this.trailing,
    this.color,
    super.key,
  });
  final IconData? icon;
  final String? title;
  final Widget? trailing;
  final Color? color;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (title case final title?) ...[
              Row(
                children: [
                  if (icon case final icon?) ...[
                    Icon(
                      icon,
                      size: 20,
                      color: color ?? theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: Text(title, style: theme.textTheme.titleMedium),
                  ),
                  ?trailing,
                ],
              ),
              const SizedBox(height: 10),
            ],
            ...children,
          ],
        ),
      ),
    );
  }
}

/// Small tinted label used for package kinds, versions, and hop counts.
class TagPill extends StatelessWidget {
  const TagPill({
    required this.label,
    required this.color,
    this.icon,
    super.key,
  });
  final String label;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon case final icon?) ...[
              Icon(icon, size: 14, color: color),
              const SizedBox(width: 4),
            ],
            Flexible(
              child: Text(
                label,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Inline notice for errors.
class IssueNotice extends StatelessWidget {
  const IssueNotice(this.message, {super.key});
  final String message;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.errorContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(
            Icons.error_outline_rounded,
            size: 20,
            color: colors.onErrorContainer,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: colors.onErrorContainer),
            ),
          ),
        ],
      ),
    );
  }
}

/// The app mark: a dependency hub on the blueprint gradient.
class AtlasMark extends StatelessWidget {
  const AtlasMark({this.size = 34, super.key});
  final double size;

  @override
  Widget build(BuildContext context) {
    final palette = context.atlas;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: palette.hero,
        borderRadius: BorderRadius.circular(size * 0.3),
      ),
      child: Icon(Icons.hub_rounded, color: palette.accent, size: size * 0.58),
    );
  }
}

IconData kindIcon(PackageKind kind) => switch (kind) {
  PackageKind.root => Icons.flag_outlined,
  PackageKind.direct => Icons.arrow_outward_rounded,
  PackageKind.dev => Icons.construction_outlined,
  PackageKind.transitive => Icons.more_horiz_rounded,
};
