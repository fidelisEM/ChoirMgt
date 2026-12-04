import 'package:flutter/material.dart';

import '../../utils/app_translations.dart';
import 'dash_palette.dart';

/// A white card with a navy heading and a thin gold mark, used by every
/// dashboard section. It shows a loading, an unavailable or an empty message
/// in place of its content when told to.
class DashPanel extends StatelessWidget {
  const DashPanel({
    super.key,
    required this.title,
    required this.child,
    this.icon,
    this.period,
    this.trailing,
    this.loading = false,
    this.unavailable = false,
    this.onRetry,
  });

  final String title;
  final IconData? icon;

  /// What time the figures cover, for example "Last 30 days".
  final String? period;
  final Widget? trailing;
  final Widget child;
  final bool loading;

  /// The figures could not be read.
  final bool unavailable;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Dash.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Dash.line),
        boxShadow: Dash.shadow,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 4,
                  height: 20,
                  decoration: BoxDecoration(
                    color: Dash.gold,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 10),
                if (icon != null) ...[
                  Icon(icon, size: 18, color: Dash.navyMid),
                  const SizedBox(width: 6),
                ],
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                      color: Dash.navy,
                    ),
                  ),
                ),
                if (period != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: Dash.goldSoft,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      period!,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: Dash.goldInk,
                      ),
                    ),
                  ),
                ?trailing,
              ],
            ),
            const SizedBox(height: 14),
            if (loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 28),
                child: Center(
                  child: SizedBox(
                    width: 26,
                    height: 26,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: Dash.navyLight,
                    ),
                  ),
                ),
              )
            else if (unavailable)
              DashMessage(
                icon: Icons.cloud_off_rounded,
                text: context.tr('dashUnavailable'),
                action: onRetry == null
                    ? null
                    : TextButton(
                        onPressed: onRetry,
                        child: Text(context.tr('retry')),
                      ),
              )
            else
              child,
          ],
        ),
      ),
    );
  }
}

/// A short message in the place of content: nothing yet, or not loadable.
class DashMessage extends StatelessWidget {
  const DashMessage({
    super.key,
    required this.icon,
    required this.text,
    this.action,
  });

  final IconData icon;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 18),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 30, color: Dash.mute.withValues(alpha: 0.7)),
            const SizedBox(height: 8),
            Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(color: Dash.mute, fontSize: 13),
            ),
            ?action,
          ],
        ),
      ),
    );
  }
}

/// One summary figure. A null [value] shows a dash, and [unavailable] says why:
/// the figure could not be read. A real zero is shown as 0.
class DashStatTile extends StatelessWidget {
  const DashStatTile({
    super.key,
    required this.label,
    required this.icon,
    this.value,
    this.lines,
    this.subtitle,
    this.unavailable = false,
    this.loading = false,
    this.onTap,
  });

  final String label;
  final IconData icon;

  /// The figure, as shown; null when there is none.
  final String? value;

  /// Several figures instead of one, for example one per currency.
  final List<String>? lines;
  final String? subtitle;
  final bool unavailable;
  final bool loading;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final shown = lines != null && lines!.isNotEmpty ? lines! : [value ?? '—'];
    return Container(
      decoration: BoxDecoration(
        color: Dash.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Dash.line),
        boxShadow: Dash.shadow,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: Dash.navy,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(icon, size: 18, color: Dash.gold),
                    ),
                    const Spacer(),
                    if (unavailable)
                      Tooltip(
                        message: context.tr('dashUnavailable'),
                        child: Icon(
                          Icons.info_outline_rounded,
                          size: 18,
                          color: Dash.mute,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                if (loading)
                  const SizedBox(
                    height: 30,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Dash.navyLight,
                        ),
                      ),
                    ),
                  )
                else
                  for (final line in shown)
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        line,
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: shown.length > 1 ? 18 : 26,
                          fontWeight: FontWeight.w800,
                          color: value == null && lines == null
                              ? Dash.mute
                              : Dash.navy,
                        ),
                      ),
                    ),
                const SizedBox(height: 4),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Dash.ink,
                  ),
                ),
                Text(
                  unavailable ? context.tr('dashUnavailable') : subtitle ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: Dash.mute),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Bars for a series of values, oldest first. A null value is a week or month
/// with nothing to measure: it is drawn as an empty slot, not as zero.
class DashBars extends StatelessWidget {
  const DashBars({
    super.key,
    required this.values,
    required this.labels,
    this.max,
    this.format,
    this.color = Dash.navyLight,
    this.height = 110,
  });

  final List<double?> values;
  final List<String> labels;

  /// The value a full bar stands for; the largest value when null.
  final double? max;
  final String Function(double value)? format;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final top =
        max ??
        values.whereType<double>().fold<double>(0, (a, b) => a > b ? a : b);
    final last = values.lastIndexWhere((v) => v != null);
    return SizedBox(
      height: height + 38,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < values.length; i++)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    SizedBox(
                      height: 16,
                      child: values[i] == null
                          ? null
                          : FittedBox(
                              child: Text(
                                format?.call(values[i]!) ??
                                    values[i]!.toStringAsFixed(0),
                                style: TextStyle(
                                  fontSize: 10,
                                  color: Dash.mute,
                                ),
                              ),
                            ),
                    ),
                    Container(
                      height: values[i] == null || top <= 0
                          ? 4
                          : (values[i]! / top * height).clamp(4, height),
                      decoration: BoxDecoration(
                        color: values[i] == null
                            ? Dash.line
                            : i == last
                            ? Dash.gold
                            : color,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(6),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      labels[i],
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 10, color: Dash.mute),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A labelled horizontal bar, for sharing something out between groups.
class DashShare {
  const DashShare(this.label, this.value, this.color);

  final String label;
  final int value;
  final Color color;
}

/// Horizontal bars, each as long as its share of the largest.
class DashHBars extends StatelessWidget {
  const DashHBars({super.key, required this.rows});

  final List<DashShare> rows;

  @override
  Widget build(BuildContext context) {
    final top = rows.fold<int>(0, (a, r) => r.value > a ? r.value : a);
    return Column(
      children: [
        for (final r in rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                SizedBox(
                  width: 78,
                  child: Text(
                    r.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: Dash.mute),
                  ),
                ),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(5),
                    child: Stack(
                      children: [
                        Container(height: 10, color: Dash.line),
                        FractionallySizedBox(
                          widthFactor: top == 0 ? 0 : r.value / top,
                          child: Container(height: 10, color: r.color),
                        ),
                      ],
                    ),
                  ),
                ),
                SizedBox(
                  width: 34,
                  child: Text(
                    '${r.value}',
                    textAlign: TextAlign.end,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                      color: Dash.navy,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// A small figure with a label, for the rows of numbers inside a panel. A null
/// [value] is a dash.
class DashMini extends StatelessWidget {
  const DashMini({
    super.key,
    required this.label,
    required this.value,
    this.color = Dash.navy,
    this.onTap,
  });

  final String label;
  final String? value;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(10),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value ?? '—',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: value == null ? Dash.mute : color,
            ),
          ),
          Text(label, style: TextStyle(fontSize: 11, color: Dash.mute)),
        ],
      ),
    ),
  );
}
