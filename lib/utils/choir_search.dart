import '../models/choir_model.dart';

/// Whether a choir matches what was typed in the search box: its name,
/// description, acronym or code (KTB, KTB-001), country, diocese or parish.
/// Capitals do not matter. An empty search matches everything.
bool choirMatchesQuery(ChoirModel choir, String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return true;
  final fields = [
    choir.name,
    choir.description,
    choir.acronym ?? '',
    choir.code ?? '',
    choir.country ?? '',
    choir.diocese ?? '',
    choir.parish ?? '',
  ];
  return fields.any((f) => f.toLowerCase().contains(q));
}

/// "Parish, Diocese, Country" with whatever the choir has filled in.
String choirPlace(ChoirModel choir) => [
  choir.parish,
  choir.diocese,
  choir.country,
].where((p) => p != null && p.trim().isNotEmpty).join(', ');
