import 'package:flutter/material.dart';

import '../../utils/app_translations.dart';
import '../../utils/governance_directory.dart';
import '../../widgets/dashboard/dash_palette.dart';
import 'gov_common.dart';

/// The choir's own list of positions for a body: add one, rename it, change
/// how many seats it has, or switch it off. A choir admin only.
class GovPositionsScreen extends StatefulWidget {
  const GovPositionsScreen({super.key, required this.ctx, required this.body});

  final GovCtx ctx;
  final String body;

  @override
  State<GovPositionsScreen> createState() => _GovPositionsScreenState();
}

class _GovPositionsScreenState extends State<GovPositionsScreen> {
  late List<GovPosition> _positions = widget.ctx.positionsOf(widget.body);

  Future<void> _reload() async {
    final list = await widget.ctx.service.positions(
      widget.ctx.choirId,
      body: widget.body,
    );
    if (mounted) setState(() => _positions = list);
    await widget.ctx.reload();
  }

  Future<void> _edit([GovPosition? p]) async {
    final done = await showDialog<bool>(
      context: context,
      builder: (_) =>
          _PositionDialog(ctx: widget.ctx, body: widget.body, position: p),
    );
    if (done == true) await _reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Dash.paper,
    appBar: AppBar(
      title: Text(context.tr('gvPositions')),
      backgroundColor: Dash.navy,
      foregroundColor: Colors.white,
    ),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: _edit,
      backgroundColor: Dash.gold,
      foregroundColor: Dash.navy,
      icon: const Icon(Icons.add),
      label: Text(context.tr('gvAddPosition')),
    ),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
      children: [
        Text(
          context.tr('gvPositionsHelp'),
          style: const TextStyle(color: Dash.mute),
        ),
        const SizedBox(height: 12),
        for (final p in _positions)
          Card(
            elevation: 0,
            child: ListTile(
              onTap: () => _edit(p),
              title: Text(
                p.label(swahili: widget.ctx.swahili),
                style: TextStyle(
                  decoration: p.active ? null : TextDecoration.lineThrough,
                ),
              ),
              subtitle: Text(
                '${context.tr('gvSeats')}: ${p.seats ?? context.tr('gvNoLimit')}'
                '${(p.nameSw ?? '').isEmpty ? '' : ' · ${widget.ctx.swahili ? p.name : p.nameSw}'}',
              ),
              trailing: p.active ? null : Text(context.tr('gvSwitchedOff')),
            ),
          ),
      ],
    ),
  );
}

class _PositionDialog extends StatefulWidget {
  const _PositionDialog({required this.ctx, required this.body, this.position});

  final GovCtx ctx;
  final String body;
  final GovPosition? position;

  @override
  State<_PositionDialog> createState() => _PositionDialogState();
}

class _PositionDialogState extends State<_PositionDialog> {
  late final _name = TextEditingController(text: widget.position?.name ?? '');
  late final _nameSw = TextEditingController(
    text: widget.position?.nameSw ?? '',
  );
  late final _seats = TextEditingController(
    text: widget.position?.seats?.toString() ?? '',
  );
  late bool _active = widget.position?.active ?? true;
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _nameSw.dispose();
    _seats.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final seatsText = _seats.text.trim();
    final seats = seatsText.isEmpty ? null : int.tryParse(seatsText);
    if (_name.text.trim().isEmpty) {
      setState(() => _error = context.tr('gvNameRequired'));
      return;
    }
    if (seatsText.isNotEmpty && (seats == null || seats < 1)) {
      setState(() => _error = context.tr('gvSeatsInvalid'));
      return;
    }
    setState(() => _saving = true);
    final err = await widget.ctx.service.savePosition(
      id: widget.position?.id,
      choirId: widget.ctx.choirId,
      body: widget.body,
      name: _name.text,
      nameSw: _nameSw.text,
      seats: seats,
      active: _active,
    );
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _saving = false;
        _error = err;
      });
      return;
    }
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      context.tr(widget.position == null ? 'gvAddPosition' : 'gvEditPosition'),
    ),
    content: SizedBox(
      width: 400,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _name,
              autofocus: true,
              decoration: InputDecoration(
                labelText: context.tr('gvPositionName'),
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _nameSw,
              decoration: InputDecoration(
                labelText: context.tr('gvPositionNameSw'),
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _seats,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: context.tr('gvSeats'),
                helperText: context.tr('gvSeatsHelp'),
                border: const OutlineInputBorder(),
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(context.tr('gvPositionActive')),
              value: _active,
              onChanged: (v) => setState(() => _active = v),
            ),
            if (_error != null)
              Text(_error!, style: const TextStyle(color: Dash.absent)),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context, false),
        child: Text(context.tr('cancel')),
      ),
      FilledButton(
        onPressed: _saving ? null : _save,
        style: FilledButton.styleFrom(backgroundColor: Dash.navy),
        child: Text(context.tr('evSave')),
      ),
    ],
  );
}
