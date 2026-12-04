import '../theme/app_brightness.dart';
import '../theme/app_colors.dart';
import 'package:flutter/material.dart';

/// The light blue palette of the Payments and Contributions screens.
class Sky {
  static Color get bg =>
      AppBrightness.pick(Color(0xFFF0F9FF), const Color(0xFF0B1220));
  static Color get tint =>
      AppBrightness.pick(Color(0xFFE0F2FE), const Color(0xFF14263A));
  static Color get line =>
      AppBrightness.pick(Color(0xFFBAE6FD), const Color(0xFF1E3A52));
  static const Color soft = Color(0xFF7DD3FC);
  static const Color main = Color(0xFF38BDF8);
  static const Color strong = Color(0xFF0EA5E9);
  static const Color deep = Color(0xFF0284C7);
  static Color get ink =>
      AppBrightness.pick(Color(0xFF0C4A6E), const Color(0xFFD6EAF8));
  static Color get mute =>
      AppBrightness.pick(Color(0xFF527A94), const Color(0xFF8FB0C8));

  static const LinearGradient gradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF7DD3FC), Color(0xFF38BDF8)],
  );

  static LinearGradient get hero => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [tint, line],
  );

  static List<BoxShadow> get shadow => [
    BoxShadow(
      color: strong.withValues(alpha: 0.12),
      blurRadius: 14,
      offset: const Offset(0, 5),
    ),
  ];
}

/// A white rounded card with a light blue border and soft shadow; lifts a
/// little when the pointer is over it.
class SkyCard extends StatefulWidget {
  const SkyCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(14),
    this.margin = const EdgeInsets.only(bottom: 10),
    this.gradient,
    this.accent,
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final Gradient? gradient;

  /// A colour for a stripe down the left edge, to flag state.
  final Color? accent;

  @override
  State<SkyCard> createState() => _SkyCardState();
}

class _SkyCardState extends State<SkyCard> {
  bool _hover = false;

  void _setHover(bool value) {
    if (!mounted || _hover == value) return;
    setState(() => _hover = value);
  }

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(16);
    return MouseRegion(
      // The pointer can leave a card because the card itself is being removed
      // (a filter changed, a list was swapped); updating a card that is no
      // longer there throws inside the mouse tracker and leaves it stuck, so
      // every later pointer move fails too.
      onEnter: (_) => _setHover(widget.onTap != null),
      onExit: (_) => _setHover(false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        margin: widget.margin,
        decoration: BoxDecoration(
          color: widget.gradient == null ? Colors.white : null,
          gradient: widget.gradient,
          borderRadius: radius,
          border: Border.all(color: _hover ? Sky.soft : Sky.line),
          boxShadow: _hover ? Sky.shadow : null,
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: widget.onTap,
              // A stripe drawn over the left edge. (A stretched Row cannot
              // do this: inside a scrolling list its height is unbounded and
              // the layout fails.)
              child: Stack(
                fit: StackFit.passthrough,
                children: [
                  Padding(
                    padding: EdgeInsets.only(
                      left: widget.accent != null ? 5 : 0,
                    ),
                    child: Padding(
                      padding: widget.padding,
                      child: widget.child,
                    ),
                  ),
                  if (widget.accent != null)
                    Positioned(
                      left: 0,
                      top: 0,
                      bottom: 0,
                      width: 5,
                      child: ColoredBox(color: widget.accent!),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A bar that fills smoothly to [value] (0 to 1).
class SkyProgress extends StatelessWidget {
  const SkyProgress({
    super.key,
    required this.value,
    this.color = Sky.strong,
    this.height = 8,
  });

  final double value;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: Container(
        height: height,
        color: Sky.tint,
        alignment: Alignment.centerLeft,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: value.clamp(0.0, 1.0)),
          duration: const Duration(milliseconds: 700),
          curve: Curves.easeOutCubic,
          builder: (_, v, _) => FractionallySizedBox(
            widthFactor: v,
            child: Container(
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(height),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One option of a [SkyToggle].
class SkyOption<T> {
  const SkyOption(this.value, this.label, [this.icon]);
  final T value;
  final String label;
  final IconData? icon;
}

/// A pill-shaped switch between a few options; the chosen one is a raised
/// white pill that slides into place.
class SkyToggle<T> extends StatelessWidget {
  const SkyToggle({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
  });

  final List<SkyOption<T>> options;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final index = options.indexWhere((o) => o.value == value);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Sky.tint,
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: Sky.line),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final w = box.maxWidth / options.length;
          return SizedBox(
            height: 40,
            child: Stack(
              children: [
                AnimatedPositioned(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  left: (index < 0 ? 0 : index) * w,
                  top: 0,
                  bottom: 0,
                  width: w,
                  child: Container(
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(26),
                      boxShadow: Sky.shadow,
                    ),
                  ),
                ),
                Row(
                  children: [
                    for (final o in options)
                      Expanded(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(26),
                          onTap: () => onChanged(o.value),
                          child: Center(
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (o.icon != null) ...[
                                  Icon(
                                    o.icon,
                                    size: 17,
                                    color: o.value == value
                                        ? Sky.deep
                                        : Sky.mute,
                                  ),
                                  const SizedBox(width: 6),
                                ],
                                Flexible(
                                  child: Text(
                                    o.label,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: o.value == value
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      color: o.value == value
                                          ? Sky.ink
                                          : Sky.mute,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// A rounded filter chip that fills with light blue when chosen.
class SkyChip extends StatelessWidget {
  const SkyChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      decoration: BoxDecoration(
        color: selected ? Sky.main : Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: selected ? Sky.strong : Sky.line),
        boxShadow: selected ? Sky.shadow : null,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(
                    icon,
                    size: 16,
                    color: selected ? Colors.white : Sky.deep,
                  ),
                  const SizedBox(width: 6),
                ],
                Flexible(
                  child: Text(
                    label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: selected ? Colors.white : Sky.ink,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The main light blue action button.
class SkyButton extends StatelessWidget {
  const SkyButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.expand = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final button = Container(
      decoration: BoxDecoration(
        gradient: enabled ? Sky.gradient : null,
        color: enabled ? null : Sky.line,
        borderRadius: BorderRadius.circular(26),
        boxShadow: enabled ? Sky.shadow : null,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(26),
          onTap: onPressed,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 13),
            child: Row(
              mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 19, color: Colors.white),
                  const SizedBox(width: 8),
                ],
                Flexible(
                  child: Text(
                    label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return expand ? SizedBox(width: double.infinity, child: button) : button;
  }
}

/// A small label with a value under it, for the figures.
class SkyStat extends StatelessWidget {
  SkyStat({
    super.key,
    required this.label,
    required this.value,
    this.color,
    this.big = false,
  });

  final String label;
  final String value;
  final Color? color;
  final bool big;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(fontSize: 11, color: Sky.mute)),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            fontSize: big ? 22 : 14,
            fontWeight: FontWeight.w800,
            color: color ?? Sky.ink,
          ),
        ),
      ],
    );
  }
}

/// Figures side by side that move onto the next line on a narrow screen
/// instead of squeezing: each takes at least [minWidth] and at most an equal
/// share of the row.
class SkyStatRow extends StatelessWidget {
  const SkyStatRow({super.key, required this.stats, this.minWidth = 110});

  final List<Widget> stats;
  final double minWidth;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        const gap = 12.0;
        final fit = ((box.maxWidth + gap) / (minWidth + gap)).floor().clamp(
          1,
          stats.length,
        );
        final width = (box.maxWidth - gap * (fit - 1)) / fit;
        return Wrap(
          spacing: gap,
          runSpacing: 10,
          children: [for (final s in stats) SizedBox(width: width, child: s)],
        );
      },
    );
  }
}

/// A numbered section of a form.
class SkySection extends StatelessWidget {
  const SkySection({
    super.key,
    required this.number,
    required this.title,
    required this.child,
  });

  final int number;
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SkyCard(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 26,
                height: 26,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  gradient: Sky.gradient,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  '$number',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                title,
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                  color: Sky.ink,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}
