/// The parts of a Mass or service a song can be for, in the order they usually
/// come. The key is what is stored; the name shown comes from the translations.
const massParts = [
  'mass_setting',
  'entrance',
  'kyrie',
  'gloria',
  'psalm',
  'acclamation',
  'creed',
  'offertory',
  'presentation',
  'sanctus',
  'memorial',
  'great_amen',
  'our_father',
  'agnus_dei',
  'communion',
  'post_communion',
  'tithes',
  'thanksgiving',
  'recessional',
  'hymn',
  'other',
];

/// The parts of an ordinary Sunday Mass, in order. A new programme starts
/// with these, ready for songs to be chosen.
const standardMassOrder = [
  'entrance',
  'kyrie',
  'gloria',
  'psalm',
  'acclamation',
  'offertory',
  'sanctus',
  'memorial',
  'great_amen',
  'our_father',
  'agnus_dei',
  'communion',
  'post_communion',
  'recessional',
];

/// The kinds of service a programme can be for.
const serviceTypes = [
  'sunday_mass',
  'weekday_mass',
  'solemnity',
  'wedding',
  'funeral',
  'christmas',
  'easter',
  'other',
];

/// The letters in front of a song's number, as in KTB-001.
const songCodePrefix = 'KTB';

/// The keys a song can be in.
final musicalKeys = [
  for (final mode in ['Major', 'Minor'])
    for (final note in [
      'C',
      'C#',
      'Db',
      'D',
      'Eb',
      'E',
      'F',
      'F#',
      'G',
      'Ab',
      'A',
      'Bb',
      'B',
    ])
      '$note $mode',
];

/// "G" becomes "G Major", "Am" becomes "A Minor"; anything else is kept.
String normaliseKey(String text) {
  final t = text.trim();
  final major = RegExp(r'^([A-Ga-g][#b]?)(\s*maj(or)?)?$').firstMatch(t);
  if (major != null) {
    final n = major.group(1)!;
    return '${n[0].toUpperCase()}${n.substring(1)} Major';
  }
  final minor = RegExp(
    r'^([A-Ga-g][#b]?)\s*(m|min|minor)$',
    caseSensitive: false,
  ).firstMatch(t);
  if (minor != null) {
    final n = minor.group(1)!;
    return '${n[0].toUpperCase()}${n.substring(1)} Minor';
  }
  return t;
}

class ChoirSong {
  const ChoirSong({
    required this.id,
    required this.choirId,
    required this.title,
    this.composer = '',
    this.category = 'other',
    this.language = '',
    this.musicalKey = '',
    this.rhythm = '',
    this.songNo,
    this.archived = false,
  });

  factory ChoirSong.fromJson(Map<String, dynamic> json) => ChoirSong(
    id: (json['id'] ?? '') as String,
    choirId: (json['choir_id'] ?? '') as String,
    title: (json['title'] ?? '') as String,
    composer: (json['composer'] ?? '') as String,
    category: (json['category'] ?? 'other') as String,
    language: (json['language'] ?? '') as String,
    musicalKey: (json['musical_key'] ?? '') as String,
    rhythm: (json['rhythm'] ?? '') as String,
    songNo: json['song_no'] as int?,
    archived: (json['archived'] ?? false) as bool,
  );

  final String id;
  final String choirId;
  final String title;
  final String composer;
  final String category;
  final String language;
  final String musicalKey;

  /// The time signature, e.g. 2/4 or 3/8.
  final String rhythm;

  /// The number given when the song was added, per choir.
  final int? songNo;
  final bool archived;

  /// KTB-001, or empty before the song is saved.
  String get code => songNo == null
      ? ''
      : '$songCodePrefix-${songNo.toString().padLeft(3, '0')}';

  /// Two songs are the same when title and composer match, ignoring case.
  String get identity =>
      '${title.trim().toLowerCase()}|${composer.trim().toLowerCase()}';
}

class ServiceProgramme {
  const ServiceProgramme({
    required this.id,
    required this.choirId,
    required this.title,
    required this.serviceDate,
    this.serviceTime,
    this.venue = '',
    this.notes = '',
    this.serviceType = 'sunday_mass',
  });

  factory ServiceProgramme.fromJson(Map<String, dynamic> json) =>
      ServiceProgramme(
        id: (json['id'] ?? '') as String,
        choirId: (json['choir_id'] ?? '') as String,
        title: (json['title'] ?? '') as String,
        serviceDate:
            DateTime.tryParse((json['service_date'] ?? '') as String) ??
            DateTime.now(),
        serviceTime: _time(json['service_time']),
        venue: (json['venue'] ?? '') as String,
        notes: (json['notes'] ?? '') as String,
        serviceType: (json['service_type'] ?? 'sunday_mass') as String,
      );

  /// "09:30:00" to hours and minutes.
  static ({int hour, int minute})? _time(Object? value) {
    if (value is! String) return null;
    final parts = value.split(':');
    if (parts.length < 2) return null;
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    return h == null || m == null ? null : (hour: h, minute: m);
  }

  final String id;
  final String choirId;
  final String title;
  final DateTime serviceDate;
  final ({int hour, int minute})? serviceTime;
  final String venue;
  final String notes;
  final String serviceType;

  /// "09:30", or empty when no time was set.
  String get timeText => serviceTime == null
      ? ''
      : '${serviceTime!.hour.toString().padLeft(2, '0')}:${serviceTime!.minute.toString().padLeft(2, '0')}';
}

/// One song chosen for a part of a programme. [songId] is set when it came
/// from Our List and empty when the title was typed by hand.
class ProgrammeSong {
  const ProgrammeSong({
    this.songId,
    required this.title,
    this.composer = '',
    this.musicalKey = '',
  });

  factory ProgrammeSong.fromJson(Map<String, dynamic> json) => ProgrammeSong(
    songId: json['song_id'] as String?,
    title: (json['title'] ?? '') as String,
    composer: (json['composer'] ?? '') as String,
    musicalKey: (json['musical_key'] ?? '') as String,
  );

  final String? songId;
  final String title;
  final String composer;
  final String musicalKey;

  Map<String, dynamic> toJson() => {
    'song_id': songId,
    'title': title.trim(),
    'composer': composer.trim(),
    'musical_key': musicalKey.trim(),
  };
}

/// One part of a service (Entrance, Gloria...) with the songs for it, who
/// leads, and a note.
class ProgrammeItem {
  const ProgrammeItem({
    required this.id,
    required this.programmeId,
    required this.position,
    this.part = 'other',
    this.songs = const [],
    this.leader = '',
    this.notes = '',
  });

  factory ProgrammeItem.fromJson(Map<String, dynamic> json) {
    var songs = <ProgrammeSong>[];
    final raw = json['songs'];
    if (raw is List) {
      songs = [
        for (final s in raw)
          if (s is Map<String, dynamic>) ProgrammeSong.fromJson(s),
      ].where((s) => s.title.trim().isNotEmpty).toList();
    }
    // Parts saved before a part could have several songs.
    final legacyTitle = (json['song_title'] ?? '') as String;
    if (songs.isEmpty && legacyTitle.trim().isNotEmpty) {
      songs = [
        ProgrammeSong(
          songId: json['song_id'] as String?,
          title: legacyTitle,
          composer: (json['composer'] ?? '') as String,
          musicalKey: (json['musical_key'] ?? '') as String,
        ),
      ];
    }
    return ProgrammeItem(
      id: (json['id'] ?? '') as String,
      programmeId: (json['programme_id'] ?? '') as String,
      position: (json['position'] ?? 0) as int,
      part: (json['part'] ?? 'other') as String,
      songs: songs,
      leader: (json['leader'] ?? '') as String,
      notes: (json['notes'] ?? '') as String,
    );
  }

  final String id;
  final String programmeId;
  final int position;
  final String part;
  final List<ProgrammeSong> songs;
  final String leader;
  final String notes;

  /// The same part under a new id, for a copy that has not been saved yet.
  ProgrammeItem withNewId(String newId) => ProgrammeItem(
    id: newId,
    programmeId: '',
    position: position,
    part: part,
    songs: songs,
    leader: leader,
    notes: notes,
  );

  ProgrammeItem copyWith({
    int? position,
    String? part,
    List<ProgrammeSong>? songs,
    String? leader,
    String? notes,
  }) => ProgrammeItem(
    id: id,
    programmeId: programmeId,
    position: position ?? this.position,
    part: part ?? this.part,
    songs: songs ?? this.songs,
    leader: leader ?? this.leader,
    notes: notes ?? this.notes,
  );
}

/// A song attached to an event, such as a song to practise at a rehearsal.
class EventSong {
  const EventSong({
    required this.id,
    required this.eventId,
    required this.position,
    this.songId,
    required this.title,
    this.composer = '',
    this.musicalKey = '',
    this.rhythm = '',
  });

  factory EventSong.fromJson(Map<String, dynamic> json) => EventSong(
    id: (json['id'] ?? '') as String,
    eventId: (json['event_id'] ?? '') as String,
    position: (json['position'] ?? 0) as int,
    songId: json['song_id'] as String?,
    title: (json['title'] ?? '') as String,
    composer: (json['composer'] ?? '') as String,
    musicalKey: (json['musical_key'] ?? '') as String,
    rhythm: (json['rhythm'] ?? '') as String,
  );

  final String id;
  final String eventId;
  final int position;
  final String? songId;
  final String title;
  final String composer;
  final String musicalKey;
  final String rhythm;
}
