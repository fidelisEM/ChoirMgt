import '../theme/app_brightness.dart';
import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Navy, white and gold: the identity of the Reports module, kept apart from
/// the light-blue Payments screens (`Sky` in `contribution_ui.dart`) and the
/// rest of the app's default theme, but built with the same card/chip shapes
/// so it still feels like the same product.
class RColors {
  static const Color navy = Color(0xFF142B49);
  static const Color navyDeep = Color(0xFF0C1E33);
  static Color get navyMute =>
      AppBrightness.pick(Color(0xFF5B6B82), const Color(0xFF9AA8BC));
  static const Color gold = Color(0xFFC6A04A);
  static Color get goldSoft =>
      AppBrightness.pick(Color(0xFFF3E9D2), const Color(0xFF3A3220));
  static Color get bg =>
      AppBrightness.pick(Color(0xFFF4F6F9), const Color(0xFF0B1220));
  static Color get card =>
      AppBrightness.pick(Colors.white, const Color(0xFF131D30));
  static Color get line =>
      AppBrightness.pick(Color(0xFFDDE2E9), const Color(0xFF26324A));

  /// For bars and small marks in the report navy; a lighter blue on dark.
  static Color get accent => AppBrightness.pick(navy, const Color(0xFF7FA3E0));
  static Color get ink => AppBrightness.pick(navy, const Color(0xFFE6EBF4));
  static Color get mute => navyMute;

  /// The eight categorical hues of the project's data-visualisation
  /// palette, in a fixed order that is never reassigned when a filter
  /// changes which of them are on screen (so a series keeps its colour even
  /// if the ones beside it disappear). Validated for colour-blind and
  /// normal-vision separation as a set; don't reorder it per chart.
  static const List<Color> series = [
    Color(0xFF2A78D6), // 1 blue
    Color(0xFFEB6834), // 2 orange
    Color(0xFF1BAF7A), // 3 aqua
    Color(0xFFEDA100), // 4 yellow
    Color(0xFFE87BA4), // 5 magenta
    Color(0xFF008300), // 6 green
    Color(0xFF6250D6), // 7 violet
    Color(0xFFE34948), // 8 red
  ];

  // Both ends are dark on purpose: a hero card carries white text
  // (RStat(onSurfaceDark: true)) wherever it sits in the card, including the
  // right-hand items of a stat row, so no part of the gradient can be light
  // enough to make that text hard to read.
  static const LinearGradient hero = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [navy, navyDeep],
  );

  static List<BoxShadow> get shadow => [
    BoxShadow(
      color: navy.withValues(alpha: 0.08),
      blurRadius: 16,
      offset: const Offset(0, 6),
    ),
  ];
}

/// A fixed hue for a named category (payment method, payment type, event
/// type, ...), the same colour wherever that name appears, on the project's
/// validated eight-hue set. A name this report has never seen before still
/// gets a stable colour, by its position in [known] (or the next free slot).
Color categoryColor(String name, List<String> known) {
  final i = known.indexOf(name);
  final slot = i >= 0 ? i : known.length;
  return RColors.series[slot % RColors.series.length];
}

/// A white rounded card on the navy/gold surface; an [accent] paints a
/// stripe down the left edge to flag state (overdue, warning, success...).
class RCard extends StatelessWidget {
  const RCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(16),
    this.margin = const EdgeInsets.only(bottom: 12),
    this.gradient,
    this.accent,
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final Gradient? gradient;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      decoration: BoxDecoration(
        color: gradient == null ? RColors.card : null,
        gradient: gradient,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: RColors.line),
        boxShadow: RColors.shadow,
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Stack(
            children: [
              if (accent != null)
                Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  width: 4,
                  child: ColoredBox(color: accent!),
                ),
              Padding(padding: padding, child: child),
            ],
          ),
        ),
      ),
    );
  }
}

/// A filter chip in the navy/gold identity.
class RChip extends StatelessWidget {
  const RChip({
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
    return Material(
      color: selected ? RColors.navy : RColors.card,
      shape: StadiumBorder(
        side: BorderSide(color: selected ? RColors.navy : RColors.line),
      ),
      child: InkWell(
        onTap: onTap,
        customBorder: const StadiumBorder(),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(
                  icon,
                  size: 16,
                  color: selected ? RColors.gold : RColors.navyMute,
                ),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: selected ? Colors.white : RColors.ink,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A label with a value under it, for a summary/KPI tile. An optional
/// [onSurfaceDark] draws it in white, for use on a navy card.
class RStat extends StatelessWidget {
  RStat({
    super.key,
    required this.label,
    required this.value,
    this.color,
    this.big = false,
    this.onSurfaceDark = false,
    this.icon,
  });

  final String label;
  final String value;
  final Color? color;
  final bool big;
  final bool onSurfaceDark;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final labelColor = onSurfaceDark
        ? Colors.white.withValues(alpha: 0.72)
        : RColors.mute;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Beside other children of a Row there is no width limit to share, so
        // the label may only be made flexible when there is one.
        LayoutBuilder(
          builder: (context, box) {
            final text = Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: labelColor),
            );
            return Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 14, color: labelColor),
                  const SizedBox(width: 4),
                ],
                if (box.hasBoundedWidth) Flexible(child: text) else text,
              ],
            );
          },
        ),
        const SizedBox(height: 3),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: big ? 22 : 15,
            fontWeight: FontWeight.w800,
            color: onSurfaceDark ? Colors.white : (color ?? RColors.ink),
          ),
        ),
      ],
    );
  }
}

/// Stat tiles that share a row and wrap onto the next line rather than
/// squeeze, on a narrow screen.
class RStatRow extends StatelessWidget {
  const RStatRow({super.key, required this.stats, this.minWidth = 120});

  final List<Widget> stats;
  final double minWidth;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        const gap = 16.0;
        final fit = ((box.maxWidth + gap) / (minWidth + gap)).floor().clamp(
          1,
          stats.isEmpty ? 1 : stats.length,
        );
        final width = (box.maxWidth - gap * (fit - 1)) / fit;
        return Wrap(
          spacing: gap,
          runSpacing: 14,
          children: [for (final s in stats) SizedBox(width: width, child: s)],
        );
      },
    );
  }
}

/// A section heading with an icon, used above a chart or a table.
class RSectionTitle extends StatelessWidget {
  const RSectionTitle({
    super.key,
    required this.title,
    this.icon,
    this.trailing,
  });

  final String title;
  final IconData? icon;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(icon, size: 18, color: RColors.gold),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 15,
                color: RColors.ink,
              ),
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

/// One labelled, thin horizontal bar: a magnitude or a ranked part, with the
/// value printed beside it (never inside the fill, so the label is always
/// readable regardless of the bar's own colour).
class RBarRow extends StatelessWidget {
  const RBarRow({
    super.key,
    required this.label,
    required this.value,
    required this.valueLabel,
    required this.share,
    this.color,
    this.onTap,
  });

  final String label;
  final double value;

  /// What to print beside the bar (already formatted, e.g. as money).
  final String valueLabel;

  /// This bar's length as a share of the longest bar in its chart, 0 to 1.
  final double share;
  final Color? color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final bar = Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          SizedBox(
            width: 92,
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: RColors.ink),
            ),
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) {
                return Stack(
                  children: [
                    Container(
                      height: 10,
                      decoration: BoxDecoration(
                        color: RColors.bg,
                        borderRadius: BorderRadius.circular(5),
                      ),
                    ),
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      height: 10,
                      width: box.maxWidth * share.clamp(0.0, 1.0),
                      decoration: BoxDecoration(
                        color: color ?? RColors.accent,
                        borderRadius: BorderRadius.circular(5),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 92,
            child: Text(
              valueLabel,
              textAlign: TextAlign.right,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: RColors.ink,
              ),
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return bar;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: bar,
    );
  }
}

/// A ranked-bar chart: every bar scaled against the largest value so they
/// compare on one baseline. Nothing is shown when [items] is empty.
class RBarChart extends StatelessWidget {
  const RBarChart({
    super.key,
    required this.items,
    this.colorOf,
    this.onTapItem,
  });

  /// Each entry's label, its value and how to print it; largest first is
  /// not required, this widget sorts by [RChartItem.value] itself.
  final List<RChartItem> items;
  final Color Function(RChartItem item)? colorOf;
  final void Function(RChartItem item)? onTapItem;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final sorted = [...items]..sort((a, b) => b.value.compareTo(a.value));
    final max = sorted.first.value <= 0 ? 1.0 : sorted.first.value;
    return Column(
      children: [
        for (final item in sorted)
          RBarRow(
            label: item.label,
            value: item.value,
            valueLabel: item.valueLabel,
            share: item.value / max,
            color: colorOf?.call(item) ?? RColors.accent,
            onTap: onTapItem == null ? null : () => onTapItem!(item),
          ),
      ],
    );
  }
}

/// One entry of an [RBarChart].
class RChartItem {
  const RChartItem({
    required this.label,
    required this.value,
    required this.valueLabel,
    this.key,
  });

  final String label;
  final double value;
  final String valueLabel;

  /// The stable identity to colour this item by (`categoryColor`); falls
  /// back to [label] when not given.
  final String? key;
}

/// The library could not be loaded: say so, with a way to try again, rather
/// than an empty screen.
class RErrorState extends StatelessWidget {
  const RErrorState({super.key, required this.message, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48),
      child: Center(
        child: Column(
          children: [
            Icon(Icons.cloud_off, size: 44, color: RColors.mute),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text(
                message,
                textAlign: TextAlign.center,
                style: TextStyle(color: RColors.mute),
              ),
            ),
            if (onRetry != null) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('Try again'),
                style: OutlinedButton.styleFrom(foregroundColor: RColors.ink),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class REmptyState extends StatelessWidget {
  const REmptyState({
    super.key,
    required this.message,
    this.icon = Icons.insert_chart_outlined_rounded,
  });

  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48),
      child: Center(
        child: Column(
          children: [
            Icon(icon, size: 44, color: RColors.line),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(color: RColors.mute),
            ),
          ],
        ),
      ),
    );
  }
}

class RLoadingState extends StatelessWidget {
  const RLoadingState({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 56),
      child: Center(child: CircularProgressIndicator(color: RColors.ink)),
    );
  }
}

/// A status pill (not a chart colour): good/warning/critical, always with a
/// label, matching the icon+label rule for state so it is never read by hue
/// alone.
class RStatusPill extends StatelessWidget {
  const RStatusPill({
    super.key,
    required this.label,
    required this.tone,
    this.icon,
  });

  final String label;
  final RTone tone;
  final IconData? icon;

  Color get _color => switch (tone) {
    RTone.good => AppColors.success,
    RTone.warning => AppColors.warning,
    RTone.critical => AppColors.error,
    RTone.neutral => RColors.navyMute,
  };

  @override
  Widget build(BuildContext context) {
    final color = _color;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

enum RTone { good, warning, critical, neutral }

/// A generic table that can be searched, sorted by any column, and read a
/// page at a time, over the same (headers, rows) shape the reports' CSV/PDF
/// exports already use (`ReportSection`), so a table on screen and its
/// export always agree. Nothing here changes the data: filtering, sorting
/// and paging only decide what is shown.
class RDataTable extends StatefulWidget {
  const RDataTable({
    super.key,
    required this.headers,
    required this.rows,
    this.numericColumns = const {},
    this.searchable = true,
    this.pageSize = 10,
    this.onRowTap,
    this.emptyMessage = 'Nothing to show.',
    this.searchHint = 'Search',
  });

  final List<String> headers;
  final List<List<String>> rows;

  /// Column indexes sorted as numbers (money, counts) rather than as text.
  final Set<int> numericColumns;
  final bool searchable;
  final int pageSize;
  final void Function(List<String> row)? onRowTap;
  final String emptyMessage;
  final String searchHint;

  @override
  State<RDataTable> createState() => _RDataTableState();
}

class _RDataTableState extends State<RDataTable> {
  String _query = '';
  int? _sortColumn;
  bool _sortAscending = true;
  int _page = 0;

  double? _asNumber(String cell) => double.tryParse(
    cell.replaceAll(',', '').replaceAll(RegExp(r'[^0-9.\-]'), ''),
  );

  List<List<String>> get _filtered {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return widget.rows;
    return widget.rows
        .where((row) => row.any((cell) => cell.toLowerCase().contains(q)))
        .toList();
  }

  List<List<String>> get _sorted {
    final rows = [..._filtered];
    final col = _sortColumn;
    if (col == null || col >= widget.headers.length) return rows;
    final numeric = widget.numericColumns.contains(col);
    rows.sort((a, b) {
      final left = col < a.length ? a[col] : '';
      final right = col < b.length ? b[col] : '';
      final cmp = numeric
          ? (_asNumber(left) ?? 0).compareTo(_asNumber(right) ?? 0)
          : left.toLowerCase().compareTo(right.toLowerCase());
      return _sortAscending ? cmp : -cmp;
    });
    return rows;
  }

  @override
  void didUpdateWidget(RDataTable old) {
    super.didUpdateWidget(old);
    if (old.rows != widget.rows) _page = 0;
  }

  @override
  Widget build(BuildContext context) {
    final sorted = _sorted;
    final totalPages = (sorted.length / widget.pageSize).ceil().clamp(
      1,
      1 << 30,
    );
    final page = _page.clamp(0, totalPages - 1);
    final start = page * widget.pageSize;
    final pageRows = sorted.skip(start).take(widget.pageSize).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.searchable)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: TextField(
              onChanged: (v) => setState(() {
                _query = v;
                _page = 0;
              }),
              decoration: InputDecoration(
                isDense: true,
                hintText: widget.searchHint,
                prefixIcon: Icon(Icons.search, size: 18, color: RColors.mute),
                filled: true,
                fillColor: RColors.bg,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
              ),
            ),
          ),
        if (widget.rows.isEmpty)
          REmptyState(message: widget.emptyMessage)
        else if (sorted.isEmpty)
          REmptyState(
            message: 'Nothing matches "$_query".',
            icon: Icons.search_off,
          )
        else ...[
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              sortColumnIndex: _sortColumn,
              sortAscending: _sortAscending,
              headingRowHeight: 38,
              dataRowMinHeight: 36,
              dataRowMaxHeight: 44,
              columnSpacing: 22,
              headingTextStyle: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 12,
                color: RColors.ink,
              ),
              columns: [
                for (var i = 0; i < widget.headers.length; i++)
                  DataColumn(
                    label: Text(widget.headers[i]),
                    numeric: widget.numericColumns.contains(i),
                    onSort: (column, ascending) => setState(() {
                      _sortColumn = column;
                      _sortAscending = ascending;
                    }),
                  ),
              ],
              rows: [
                for (final row in pageRows)
                  DataRow(
                    onSelectChanged: widget.onRowTap == null
                        ? null
                        : (_) => widget.onRowTap!(row),
                    cells: [
                      for (final cell in row)
                        DataCell(
                          Text(cell, style: const TextStyle(fontSize: 12)),
                        ),
                    ],
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            runSpacing: 6,
            children: [
              Text(
                sorted.isEmpty
                    ? '0'
                    : '${start + 1}–${(start + pageRows.length).clamp(0, sorted.length)} of ${sorted.length}',
                style: TextStyle(fontSize: 12, color: RColors.mute),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Previous page',
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 32,
                      minHeight: 32,
                    ),
                    icon: const Icon(Icons.chevron_left, size: 20),
                    color: page > 0 ? RColors.ink : RColors.line,
                    onPressed: page > 0
                        ? () => setState(() => _page = page - 1)
                        : null,
                  ),
                  Text(
                    '${page + 1} / $totalPages',
                    style: TextStyle(fontSize: 12, color: RColors.mute),
                  ),
                  IconButton(
                    tooltip: 'Next page',
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 32,
                      minHeight: 32,
                    ),
                    icon: const Icon(Icons.chevron_right, size: 20),
                    color: page < totalPages - 1 ? RColors.ink : RColors.line,
                    onPressed: page < totalPages - 1
                        ? () => setState(() => _page = page + 1)
                        : null,
                  ),
                ],
              ),
            ],
          ),
        ],
      ],
    );
  }
}
