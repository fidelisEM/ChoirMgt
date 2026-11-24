import 'package:flutter/material.dart';

import '../data/church_locations.dart';
import '../theme/app_colors.dart';
import '../utils/app_translations.dart';

/// Where a choir is: country, diocese and parish.
class ChoirLocation {
  const ChoirLocation({this.country = '', this.diocese = '', this.parish = ''});

  final String country;
  final String diocese;
  final String parish;

  bool get isEmpty =>
      country.trim().isEmpty && diocese.trim().isEmpty && parish.trim().isEmpty;
}

/// The same choices as the main choir form: pick the country from a searchable
/// list, then the diocese listed for it (or type your own), then choose a
/// parish we know of or type yours. Country and diocese are required.
class ChoirLocationFields extends StatefulWidget {
  const ChoirLocationFields({
    super.key,
    this.initial = const ChoirLocation(),
    required this.onChanged,
  });

  final ChoirLocation initial;
  final ValueChanged<ChoirLocation> onChanged;

  @override
  State<ChoirLocationFields> createState() => _ChoirLocationFieldsState();
}

class _ChoirLocationFieldsState extends State<ChoirLocationFields> {
  static const _other = '__other__';

  late final _countryText = TextEditingController(text: widget.initial.country);
  late final _countryFocus = FocusNode();
  late final _dioceseText = TextEditingController();
  late final _parishText = TextEditingController(text: widget.initial.parish);
  late final _parishFocus = FocusNode();

  /// The country picked from the list; empty until one is.
  late String _country = _isListed(widget.initial.country)
      ? widget.initial.country
      : '';

  /// The diocese picked from the list, or [_other] to type one.
  String _dioceseChoice = '';

  bool _isListed(String name) => churchCountries.any((c) => c['name'] == name);

  List<Map<String, String>> get _dioceses => dioceseByCountry[_country] ?? [];

  /// With no diocese on record for the country, the person types it.
  bool get _typesDiocese => _dioceses.isEmpty || _dioceseChoice == _other;

  String get _diocese =>
      _typesDiocese ? _dioceseText.text.trim() : _dioceseChoice;

  @override
  void initState() {
    super.initState();
    // Work out how a diocese that was already entered is shown.
    final d = widget.initial.diocese;
    if (d.isNotEmpty) {
      if (_dioceses.any((x) => x['name'] == d)) {
        _dioceseChoice = d;
      } else {
        _dioceseChoice = _dioceses.isEmpty ? '' : _other;
        _dioceseText.text = d;
      }
    }
  }

  @override
  void dispose() {
    _countryText.dispose();
    _countryFocus.dispose();
    _dioceseText.dispose();
    _parishText.dispose();
    _parishFocus.dispose();
    super.dispose();
  }

  void _notify() => widget.onChanged(
    ChoirLocation(
      country: _country,
      diocese: _diocese,
      parish: _parishText.text.trim(),
    ),
  );

  void _pickCountry(String name) {
    setState(() {
      _country = name;
      // A new country means a new list of dioceses.
      _dioceseChoice = '';
      _dioceseText.clear();
      _parishText.clear();
    });
    _notify();
  }

  List<String> get _parishOptions {
    final q = _parishText.text.trim().toLowerCase();
    final known = knownParishesFor(_country, _diocese);
    return [
      for (final p in known)
        if (q.isEmpty || p.toLowerCase().contains(q)) p,
    ];
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Country: type to search the list, then pick one.
        RawAutocomplete<Map<String, String>>(
          textEditingController: _countryText,
          focusNode: _countryFocus,
          displayStringForOption: (c) => c['name'] ?? '',
          optionsBuilder: (value) {
            final q = value.text.trim().toLowerCase();
            return churchCountries.where(
              (c) => q.isEmpty || (c['name'] ?? '').toLowerCase().contains(q),
            );
          },
          onSelected: (c) => _pickCountry(c['name'] ?? ''),
          fieldViewBuilder: (context, controller, focus, submit) =>
              TextFormField(
                controller: controller,
                focusNode: focus,
                onChanged: (v) {
                  // Typing again means the country has to be picked again.
                  if (_country.isNotEmpty && v != _country) {
                    setState(() {
                      _country = '';
                      _dioceseChoice = '';
                    });
                    _notify();
                  }
                },
                decoration: InputDecoration(
                  labelText: context.tr('choirCountryLabel'),
                  helperText: context.tr('locCountryHelp'),
                  prefixIcon: const Icon(Icons.public),
                  suffixIcon: _country.isEmpty
                      ? const Icon(Icons.search)
                      : const Icon(
                          Icons.check_circle,
                          color: AppColors.success,
                        ),
                ),
                validator: (_) =>
                    _country.isEmpty ? context.tr('locCountryRequired') : null,
              ),
          optionsViewBuilder: (context, onSelected, options) => Align(
            alignment: Alignment.topLeft,
            child: Material(
              elevation: 4,
              borderRadius: BorderRadius.circular(12),
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxHeight: 260,
                  maxWidth: 420,
                ),
                child: ListView(
                  padding: EdgeInsets.zero,
                  shrinkWrap: true,
                  children: [
                    for (final c in options)
                      ListTile(
                        dense: true,
                        leading: Text(
                          c['flag'] ?? '',
                          style: const TextStyle(fontSize: 22),
                        ),
                        title: Text(c['name'] ?? ''),
                        onTap: () => onSelected(c),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),

        // Diocese: the ones listed for the country, or type your own.
        if (_country.isEmpty)
          InputDecorator(
            decoration: InputDecoration(
              labelText: context.tr('choirDioceseLabel'),
              prefixIcon: const Icon(Icons.account_balance),
              helperText: context.tr('locPickCountryFirst'),
            ),
            child: const SizedBox(height: 20),
          )
        else ...[
          if (_dioceses.isNotEmpty)
            DropdownButtonFormField<String>(
              key: ValueKey('diocese-$_country'),
              initialValue: _dioceseChoice.isEmpty ? null : _dioceseChoice,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: context.tr('choirDioceseLabel'),
                prefixIcon: const Icon(Icons.account_balance),
              ),
              items: [
                for (final d in _dioceses)
                  DropdownMenuItem(
                    value: d['name'],
                    child: Text(
                      d['name'] ?? '',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                DropdownMenuItem(
                  value: _other,
                  child: Text(context.tr('locOtherDiocese')),
                ),
              ],
              onChanged: (v) {
                setState(() {
                  _dioceseChoice = v ?? '';
                  _parishText.clear();
                });
                _notify();
              },
              validator: (v) => (v == null || v.isEmpty)
                  ? context.tr('locDioceseRequired')
                  : null,
            ),
          if (_typesDiocese) ...[
            if (_dioceses.isNotEmpty) const SizedBox(height: 14),
            TextFormField(
              controller: _dioceseText,
              textCapitalization: TextCapitalization.words,
              onChanged: (_) {
                setState(() {});
                _notify();
              },
              decoration: InputDecoration(
                labelText: _dioceses.isEmpty
                    ? context.tr('choirDioceseLabel')
                    : context.tr('locOtherDiocese'),
                prefixIcon: const Icon(Icons.edit_outlined),
              ),
              validator: (v) => (v ?? '').trim().isEmpty
                  ? context.tr('locDioceseRequired')
                  : null,
            ),
          ],
        ],
        const SizedBox(height: 14),

        // Parish: choose one we know of, or type yours.
        RawAutocomplete<String>(
          textEditingController: _parishText,
          focusNode: _parishFocus,
          optionsBuilder: (value) => _parishOptions,
          onSelected: (p) {
            _parishText.text = p;
            _notify();
          },
          fieldViewBuilder: (context, controller, focus, submit) => TextFormField(
            controller: controller,
            focusNode: focus,
            textCapitalization: TextCapitalization.words,
            enabled: _country.isNotEmpty && _diocese.isNotEmpty,
            onChanged: (_) {
              setState(() {});
              _notify();
            },
            decoration: InputDecoration(
              labelText:
                  '${context.tr('choirParishLabel')} (${context.tr('optional')})',
              helperText: context.tr('locParishHelp'),
              prefixIcon: const Icon(Icons.church_outlined),
            ),
          ),
          optionsViewBuilder: (context, onSelected, options) => Align(
            alignment: Alignment.topLeft,
            child: Material(
              elevation: 4,
              borderRadius: BorderRadius.circular(12),
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxHeight: 240,
                  maxWidth: 420,
                ),
                child: ListView(
                  padding: EdgeInsets.zero,
                  shrinkWrap: true,
                  children: [
                    for (final p in options)
                      ListTile(
                        dense: true,
                        leading: const Icon(Icons.church_outlined, size: 18),
                        title: Text(p),
                        onTap: () => onSelected(p),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
