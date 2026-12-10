import 'package:flutter/material.dart';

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
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        children: children,
      ),
    ),
  );
}
