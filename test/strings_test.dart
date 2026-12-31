import 'dart:io';

import 'package:duha_app/l10n/strings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('bosanski i engleski imaju iste ključeve', () {
    final bs = AppStrings.values['bs']!.keys.toSet();
    final en = AppStrings.values['en']!.keys.toSet();
    expect(bs.difference(en), isEmpty, reason: 'Nedostaje u engleskom');
    expect(en.difference(bs), isEmpty, reason: 'Nedostaje u bosanskom');
  });

  test('svaki ključ korišten u kodu postoji u prevodima', () {
    final keys = AppStrings.values['bs']!.keys.toSet();
    final used = <String>{};
    final pattern = RegExp(r"""(?:tr|AppStrings\.of\([^,]+,)\(?\s*'([A-Za-z_]+)'""");
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) {
      if (!f.path.endsWith('.dart')) continue;
      for (final m in pattern.allMatches(f.readAsStringSync())) {
        used.add(m.group(1)!);
      }
    }
    // Ključevi za aktivnost se slažu dinamički: 'act_' + vrsta radnje.
    const actions = [
      'task_created',
      'part_done',
      'part_undone',
      'task_done',
      'task_auto_done',
      'task_reopened',
      'member_joined',
      'member_left',
      'comment',
    ];
    used.addAll(actions.map((a) => 'act_$a'));
    expect(used.difference(keys), isEmpty);
  });
}
