// Σταθερά id στα πάγια, προσωπικές/κοινές ρυθμίσεις, εντοπισμός αλλαγών (lib/data/changes.dart)
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:homeflow/core/format.dart';
import 'package:homeflow/data/changes.dart';
import 'package:homeflow/data/db.dart';
import 'package:homeflow/data/model.dart';
import 'package:homeflow/data/tx.dart';

Db load() => Db(normalize(jsonDecode(File('test/parity/fixture.json').readAsStringSync()) as Map));
J copy(J d) => (jsonDecode(jsonEncode(d)) as Map).cast<String, dynamic>();

void main() {
  setUp(() => clock = () => DateTime(2026, 12, 15, 10));
  tearDown(() => clock = DateTime.now);

  group('πάγια', () {
    test('δύο συσκευές φτιάχνουν τις ίδιες κινήσεις', () {
      final a = load()..generateRecurring(), b = load()..generateRecurring();
      Set<String> ids(Db d) => {for (final t in d.transactions) if (t['source'] == 'recurring') t['id'] as String};
      expect(ids(a), isNotEmpty);
      expect(ids(a), ids(b));
      expect(a.transactions.map((t) => t['id']).toSet().length, a.transactions.length);
      expect(a.generateRecurring(), 0);
    });

    test('αν αλλάξει μήνας σε μια κίνηση, δεν ξαναφτιάχνεται ούτε χάνεται άλλη', () {
      final d = load()..generateRecurring();
      final t = d.transactions.firstWhere((x) => strOf(x['id']).startsWith('g_') && strOf(x['date']).startsWith('2026-12'));
      final n = d.transactions.length;
      t['date'] = '2027-01-02';
      expect(d.generateRecurring(), 0);
      expect(d.transactions.length, n);
      // διαγραφή: δεν ξαναφτιάχνεται, και η αναίρεση την επαναφέρει
      final x = d.deleteTx(t['id'] as String)!;
      expect(x.ym, '2026-12');
      expect(d.generateRecurring(), 0);
      d.undoDelete(x);
      expect(d.generateRecurring(), 0);
      expect(d.transactions.length, n);
    });

    test('όσες υπάρχουν ήδη με παλιό id δεν διπλογράφονται', () {
      final d = load()..generateRecurring();
      for (final t in d.transactions) { if (strOf(t['id']).startsWith('g_')) t['id'] = uid(); }
      expect(d.generateRecurring(), 0);
    });
  });

  test('κάθε ρύθμιση του κώδικα είναι είτε προσωπική είτε κοινή', () {
    final used = <String>{};
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
      for (final m in RegExp(r"settings\['(\w+)'\]").allMatches(f.readAsStringSync())) { used.add(m[1]!); }
    }
    used.addAll((load().settings).keys);
    expect(used, contains('pin'));
    expect(used.difference({...personalSettings, ...sharedSettings}), isEmpty);
    expect(personalSettings.intersection(sharedSettings), isEmpty);
  });

  group('αλλαγές', () {
    late Db d;
    late Records before;
    setUp(() { d = load()..generateRecurring(); before = recordsOf(d.data); });
    List<String> diff() => [for (final c in changesBetween(before, recordsOf(d.data))) '$c'];

    test('χωρίς αλλαγή δεν βγαίνει τίποτα, ούτε μετά από αποθήκευση και άνοιγμα', () {
      expect(diff(), isEmpty);
      d.data['savedAt'] = 'x';
      expect(changesBetween(before, recordsOf(normalize(copy(d.data)))), isEmpty);
    });

    test('όλα τα κομμάτια του αρχείου καλύπτονται', () {
      final sections = {for (final k in before.keys) k.split('/').first};
      final top = {for (final e in d.data.entries) if (e.value is List && (e.value as List).isNotEmpty || e.value is Map) e.key};
      expect(top.difference(sections), isEmpty);
    });

    test('νέα, αλλαγή και διαγραφή κίνησης', () {
      final id = d.transactions.first['id'], other = d.transactions[1]['id'];
      d.transactions.first['amount'] = 54;
      d.transactions.removeWhere((t) => t['id'] == other);
      d.transactions.add({'id': 'new1', 'date': '2026-12-15', 'type': 'expense', 'amount': 5, 'categoryId': 'x_super'});
      expect(diff().toSet(), {'edit transactions/$id', 'remove transactions/$other', 'add transactions/new1'});
      final e = changesBetween(before, recordsOf(d.data)).firstWhere((c) => c.kind == ChangeKind.edit);
      expect(e.fields, {'amount'});
    });

    test('μία δόση, ένα χιλιόμετρο: μόνο αυτά, όχι όλη η καρτέλα', () {
      final i = listOf(d.taxes.first['installments']).firstWhere((x) => x['paid'] != true);
      i['paid'] = true;
      d.cars.first['km'] = [...listOf(d.cars.first['km']), {'date': '2026-12-14', 'km': 58100}];
      expect(diff().toSet(), {'edit taxes/${d.taxes.first['id']}/installments/${i['due']}', 'add cars/${d.cars.first['id']}/km/2026-12-14'});
    });

    test('το PIN και οι άλλες προσωπικές ρυθμίσεις δεν φεύγουν ποτέ', () {
      for (final k in personalSettings) { d.settings[k] = 'μυστικό'; }
      expect(diff(), isEmpty);
      expect(recordsOf(d.data).values.any((v) => v.contains('μυστικό')), isFalse);
      d.settings['persons'] = ['Άλλος'];
      expect(diff(), ['edit settings/persons']);
      // ούτε μπαίνουν από άλλον
      final theme = d.settings['theme'];
      applyChanges(d.data, [const Change('settings/theme', null, '"dark"'), const Change('settings/pin', null, '{}')]);
      expect(d.settings['theme'], theme);
      expect(d.settings['pin'], 'μυστικό');
    });

    test('δύο μέλη αλλάζουν διαφορετικά πράγματα και καταλήγουν στα ίδια', () {
      final a = Db(copy(d.data)), b = Db(copy(d.data));
      a.settings['theme'] = 'dark';
      a.transactions.add({'id': 'n_a', 'date': '2026-12-15', 'type': 'expense', 'amount': 45.5, 'categoryId': 'x_super'});
      a.accounts.first['moves'] = [...listOf(a.accounts.first['moves']), {'id': 'm_a', 'date': '2026-12-15', 'amount': -20}];
      a.transactions.removeWhere((t) => t['id'] == 't1');
      b.accounts.first['moves'] = [...listOf(b.accounts.first['moves']), {'id': 'm_b', 'date': '2026-12-15', 'amount': 30}];
      b.field['waterings'] = [...listOf(b.field['waterings']), {'id': 'w_b', 'date': '2026-12-15', 'hours': 1}];
      b.people.clear();
      final ca = changesBetween(before, recordsOf(a.data)), cb = changesBetween(before, recordsOf(b.data));
      applyChanges(a.data, cb);
      applyChanges(b.data, ca);
      expect(recordsOf(a.data), recordsOf(b.data));
      expect(listOf(a.accounts.first['moves']).map((m) => m['id']), containsAll(['m_a', 'm_b']));
      expect(a.transactions.any((t) => t['id'] == 't1'), isFalse);
      expect(a.people, isEmpty);
      expect(a.settings['theme'], 'dark');
      expect(b.settings['theme'], isNot('dark'));
      // και μετά από κλείσιμο και άνοιγμα της εφαρμογής μένουν ίδια
      expect(recordsOf(normalize(copy(a.data))), recordsOf(normalize(copy(b.data))));
    });

    test('από άδειο αρχείο φτιάχνονται όλα, με τα ίδια σύνολα', () {
      final fresh = normalize({'categories': <dynamic>[], 'transactions': <dynamic>[]});
      applyChanges(fresh, changesBetween(recordsOf(fresh), before));
      expect(recordsOf(fresh), before);
      expect(Db(fresh).sum(Db(fresh).txIn(2026, 12, type: 'expense')), d.sum(d.txIn(2026, 12, type: 'expense')));
      expect(listOf(Db(fresh).taxes.first['installments']).map((i) => i['due']), listOf(d.taxes.first['installments']).map((i) => i['due']));
    });
  });
}
