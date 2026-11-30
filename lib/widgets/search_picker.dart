import 'package:flutter/material.dart';

import '../utils/app_translations.dart';

/// One choice in a [SearchPickerField].
class PickerItem<T> {
  const PickerItem({
    required this.value,
    required this.title,
    this.subtitle = '',
  });

  final T value;
  final String title;
  final String subtitle;
}

/// A field that shows the chosen item and, when tapped, opens a list with a
/// search box, for choices that are too many to scroll through.
class SearchPickerField<T> extends FormField<T> {
  SearchPickerField({
    super.key,
    required String label,
    required IconData icon,
    required List<PickerItem<T>> items,
    required T? value,
    required ValueChanged<T?> onChanged,
    String? Function(T?)? validator,
    String? emptyText,
  }) : super(
         initialValue: value,
         validator: validator,
         builder: (state) {
           final context = state.context;
           final chosen = items.where((i) => i.value == value).toList();
           return InkWell(
             borderRadius: BorderRadius.circular(4),
             onTap: () async {
               final picked = await showModalBottomSheet<PickerItem<T>>(
                 context: context,
                 isScrollControlled: true,
                 builder: (_) => _PickerSheet<T>(
                   title: label,
                   items: items,
                   emptyText: emptyText,
                 ),
               );
               if (picked != null) {
                 state.didChange(picked.value);
                 onChanged(picked.value);
               }
             },
             child: InputDecorator(
               decoration: InputDecoration(
                 labelText: label,
                 prefixIcon: Icon(icon),
                 suffixIcon: const Icon(Icons.arrow_drop_down),
                 border: const OutlineInputBorder(),
                 errorText: state.errorText,
               ),
               child: Text(
                 chosen.isEmpty
                     ? ''
                     : chosen.first.subtitle.isEmpty
                     ? chosen.first.title
                     : '${chosen.first.title}  ·  ${chosen.first.subtitle}',
                 overflow: TextOverflow.ellipsis,
               ),
             ),
           );
         },
       );
}

class _PickerSheet<T> extends StatefulWidget {
  const _PickerSheet({
    required this.title,
    required this.items,
    this.emptyText,
  });

  final String title;
  final List<PickerItem<T>> items;
  final String? emptyText;

  @override
  State<_PickerSheet<T>> createState() => _PickerSheetState<T>();
}

class _PickerSheetState<T> extends State<_PickerSheet<T>> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final shown = [
      for (final i in widget.items)
        if (q.isEmpty ||
            i.title.toLowerCase().contains(q) ||
            i.subtitle.toLowerCase().contains(q))
          i,
    ];
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.75,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Text(
                widget.title,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                autofocus: true,
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search),
                  hintText: context.tr('ctSearchHint'),
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
                onChanged: (v) => setState(() => _query = v),
              ),
            ),
            Expanded(
              child: shown.isEmpty
                  ? Center(
                      child: Text(
                        widget.emptyText ?? context.tr('ctNoMatches'),
                      ),
                    )
                  : ListView.builder(
                      itemCount: shown.length,
                      itemBuilder: (context, i) => ListTile(
                        title: Text(shown[i].title),
                        subtitle: shown[i].subtitle.isEmpty
                            ? null
                            : Text(shown[i].subtitle),
                        onTap: () => Navigator.pop(context, shown[i]),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
