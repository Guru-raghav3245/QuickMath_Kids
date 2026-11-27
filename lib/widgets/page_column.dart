import 'package:flutter/material.dart';

/// Max content widths (dp). Bars and page backgrounds stay full width;
/// nothing inside a page should run edge to edge on tablets.
class PageWidth {
  static const form = 600.0; // start, settings, support
  static const content = 760.0; // lists, reading, results, practice
  static const dialog = 560.0;
  static const sheet = 640.0;
}

/// Top-centers [child] in a column of at most [maxWidth], with a 24dp side gutter
/// on windows >= 600dp wide. Phones get no extra gutter (screens pad themselves).
class PageColumn extends StatelessWidget {
  const PageColumn({
    required this.child,
    this.maxWidth = PageWidth.content,
    super.key,
  });

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final gutter = MediaQuery.sizeOf(context).width >= 600 ? 24.0 : 0.0;
    return Align(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: gutter),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: child,
        ),
      ),
    );
  }
}
