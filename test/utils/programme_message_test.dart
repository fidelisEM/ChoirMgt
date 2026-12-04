import 'package:choir_management_system/models/models.dart';
import 'package:choir_management_system/utils/programme_message.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('writes the service, then each part with its songs in order', () {
    final text = programmeMessage(
      choirName: 'Kwaya ya Mt. Elizabeth',
      title: 'Sunday Mass',
      details: ['Sunday 22 November 2026', '09:00', ''],
      partLabel: (k) => k.toUpperCase(),
      notes: 'Rehearsal Friday 5pm.',
      items: [
        const ProgrammeItem(
          id: 'b',
          programmeId: 'p',
          position: 1,
          part: 'offertory',
          leader: 'Neema',
          notes: 'Slowly',
          songs: [
            ProgrammeSong(
              title: 'Sadaka Safi',
              composer: 'Fubusa',
              musicalKey: 'F',
            ),
            ProgrammeSong(title: 'Twende Wote'),
          ],
        ),
        const ProgrammeItem(
          id: 'a',
          programmeId: 'p',
          position: 0,
          part: 'entrance',
          songs: [ProgrammeSong(title: 'Tazama Anakuja')],
        ),
        const ProgrammeItem(
          id: 'c',
          programmeId: 'p',
          position: 2,
          part: 'kyrie',
        ),
      ],
    );
    expect(text, '''*Kwaya ya Mt. Elizabeth*
*Sunday Mass*
Sunday 22 November 2026 | 09:00

*ENTRANCE*
Tazama Anakuja

*OFFERTORY*
1. Sadaka Safi (Fubusa, F)
2. Twende Wote
Led by: Neema
_Slowly_

*KYRIE*
-

Rehearsal Friday 5pm.''');
  });

  test('a programme with nothing in it is just the heading', () {
    final text = programmeMessage(
      choirName: 'Kwaya',
      title: 'Mass',
      details: const [],
      items: const [],
      partLabel: (k) => k,
    );
    expect(text, '*Kwaya*\n*Mass*');
  });
}
