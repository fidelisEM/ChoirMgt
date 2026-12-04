import 'package:flutter/material.dart';

import '../../utils/app_translations.dart';
import '../../utils/community_feed.dart';
import '../../widgets/dashboard/dash_palette.dart';
import 'cm_common.dart';

/// The community's guidelines: the choir's own text when its moderators have
/// written one, otherwise the standard principles.
class CmGuidelinesTab extends StatefulWidget {
  const CmGuidelinesTab({super.key, required this.ctx});

  final CmCtx ctx;

  @override
  State<CmGuidelinesTab> createState() => _CmGuidelinesTabState();
}

class _CmGuidelinesTabState extends State<CmGuidelinesTab> {
  String? _own;
  bool _loading = true;
  bool _recognition = true;

  CmCtx get c => widget.ctx;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final g = await c.service.guidelines(c.choirId);
    final r = await c.service.recognitionAllowed(c.choirId, c.me);
    if (!mounted) return;
    setState(() {
      _own = g;
      _recognition = r;
      _loading = false;
    });
  }

  Future<void> _edit() async {
    final seed = _own ?? defaultGuidelines.map(context.tr).join('\n');
    final text = await askCmText(
      context,
      title: context.tr('cmEditGuidelines'),
      label: context.tr('cmGuidelines'),
      initial: seed,
      lines: 12,
      max: 4000,
    );
    if (text == null) return;
    final err = await c.service.setGuidelines(c.choirId, text);
    if (!mounted) return;
    if (err != null) c.toast(context, err, error: true);
    await _load();
  }

  Future<void> _toggleRecognition(bool v) async {
    setState(() => _recognition = v);
    final err = await c.service.setRecognitionAllowed(c.choirId, v);
    if (!mounted) return;
    if (err != null) {
      setState(() => _recognition = !v);
      c.toast(context, err, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    final lines = _own != null
        ? _own!.split('\n').where((l) => l.trim().isNotEmpty).toList()
        : [for (final k in defaultGuidelines) context.tr(k)];
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        CmCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      context.tr('cmGuidelines'),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: Dash.navy,
                      ),
                    ),
                  ),
                  if (c.moderator)
                    TextButton(
                      onPressed: _edit,
                      child: Text(context.tr('cmEdit')),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              for (final l in lines)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 3),
                        child: Icon(
                          Icons.check_circle_outline,
                          size: 16,
                          color: Dash.gold,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(child: Text(l)),
                    ],
                  ),
                ),
            ],
          ),
        ),
        CmCard(
          child: SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(context.tr('cmAllowRecognition')),
            subtitle: Text(context.tr('cmAllowRecognitionNote')),
            value: _recognition,
            onChanged: _toggleRecognition,
          ),
        ),
      ],
    );
  }
}
