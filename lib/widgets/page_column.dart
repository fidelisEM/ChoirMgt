import 'package:flutter/material.dart';

/// Keeps a page's content in a readable column on wide screens: centred, at
/// most [maxWidth] wide, with the space either side left empty. On phones and
/// narrow windows it changes nothing.
class PageColumn extends StatelessWidget {
  const PageColumn({super.key, required this.child, this.maxWidth = 720});

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth <= maxWidth) return child;
        return Align(
          alignment: Alignment.topCenter,
          child: SizedBox(
            width: maxWidth,
            height: constraints.hasBoundedHeight ? constraints.maxHeight : null,
            child: child,
          ),
        );
      },
    );
  }
}
