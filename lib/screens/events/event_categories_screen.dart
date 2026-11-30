import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../../services/event_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/event_ui.dart';
import '../../utils/helpers.dart';
import '../../widgets/page_column.dart';

/// Lets the choir admin add the choir's own event categories next to the
/// defaults, and remove the ones they added.
class EventCategoriesScreen extends StatefulWidget {
  const EventCategoriesScreen({super.key, required this.choirId});

  final String choirId;

  @override
  State<EventCategoriesScreen> createState() => _EventCategoriesScreenState();
}

class _EventCategoriesScreenState extends State<EventCategoriesScreen> {
  final _service = EventService();
  List<EventCategory> _categories = [];
  bool _loading = true;

  static const _palette = [
    '#6366F1',
    '#0EA5E9',
    '#10B981',
    '#F59E0B',
    '#EF4444',
    '#EC4899',
    '#8B5CF6',
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final rows = await _service.categories(widget.choirId);
    if (!mounted) return;
    setState(() {
      _categories = rows;
      _loading = false;
    });
  }

  Future<void> _add() async {
    final name = TextEditingController();
    var color = _palette.first;
    var registration = false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text(context.tr('evAddCategory')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: name,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: context.tr('evCategoryName'),
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                children: [
                  for (final c in _palette)
                    GestureDetector(
                      onTap: () => setState(() => color = c),
                      child: CircleAvatar(
                        radius: 14,
                        backgroundColor: colorFromHex(c),
                        child: color == c
                            ? const Icon(
                                Icons.check,
                                size: 16,
                                color: Colors.white,
                              )
                            : null,
                      ),
                    ),
                ],
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(context.tr('evRegistrationRequired')),
                value: registration,
                onChanged: (v) => setState(() => registration = v),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(context.tr('cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(context.tr('evSave')),
            ),
          ],
        ),
      ),
    );
    final text = name.text;
    name.dispose();
    if (ok != true || text.trim().isEmpty) return;
    final saved = await _service.addCategory(
      choirId: widget.choirId,
      name: text,
      color: color,
      registrationDefault: registration,
    );
    if (!mounted) return;
    if (!saved) Helpers.showErrorSnackbar(context.tr('evSaveFailed'));
    await _load();
  }

  Future<void> _delete(EventCategory category) async {
    final ok = await _service.deleteCategory(category.id);
    if (!mounted) return;
    if (!ok) Helpers.showErrorSnackbar(context.tr('evSaveFailed'));
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('evCategoriesTitle')),
        actions: [IconButton(icon: const Icon(Icons.add), onPressed: _add)],
      ),
      body: Container(
        decoration: const BoxDecoration(gradient: AppColors.backgroundGradient),
        child: PageColumn(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    for (final c in _categories)
                      Card(
                        child: ListTile(
                          leading: CircleAvatar(
                            radius: 12,
                            backgroundColor: colorFromHex(c.color),
                          ),
                          title: Text(c.name),
                          subtitle: c.isDefault
                              ? Text(context.tr('evDefaultCategory'))
                              : null,
                          trailing: c.isDefault
                              ? null
                              : IconButton(
                                  icon: const Icon(Icons.delete_outline),
                                  onPressed: () => _delete(c),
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
