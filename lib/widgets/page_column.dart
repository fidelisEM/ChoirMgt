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
        final media = MediaQuery.of(context);
        return Align(
          alignment: Alignment.topCenter,
          // Anything inside that sizes itself from the screen width (grid
          // columns, mobile/desktop switches) must see the column's width,
          // not the window's.
          child: MediaQuery(
            data: media.copyWith(size: Size(maxWidth, media.size.height)),
            child: SizedBox(
              width: maxWidth,
              height: constraints.hasBoundedHeight
                  ? constraints.maxHeight
                  : null,
              child: child,
            ),
          ),
        );
      },
    );
  }
}
