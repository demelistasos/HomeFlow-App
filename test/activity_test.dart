// «Ποιος έκανε τι» σε απλά λόγια (lib/data/activity.dart)
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:homeflow/data/activity.dart';
import 'package:homeflow/data/changes.dart';
import 'package:homeflow/data/db.dart';

void main() {
  final db = Db(normalize(jsonDecode(File('test/parity/fixture.json').readAsStringSync()) as Map));
  String? say(String key, {J? was, J? now, bool auto = false}) {
    final t = describe(Activity(id: 1, key: key, kind: was == null ? 'add' : now == null ? 'remove' : 'edit', userId: 'u', user: 'Μαρία', at: DateTime(2026), before: was, after: now, auto: auto), db);
    return t == null ? null : '${t.what} | ${t.detail}'.replaceAll('\u00a0', ' ');
  }
  const t = {'type': 'expense', 'amount': 45, 'categoryId': 'x_super', 'note': 'λαϊκή', 'date': '2026-12-10', 'planned': false};

  test('έσοδα και έξοδα', () {
    expect(say('transactions/a', now: t), 'πρόσθεσε έξοδο | 45,00 € · Σούπερ μάρκετ · λαϊκή · 10 Δεκ 2026');
    expect(say('transactions/a', was: t), startsWith('διέγραψε έξοδο | 45,00 €'));
    expect(say('transactions/a', was: t, now: {...t, 'amount': 54, 'note': 'x'}), endsWith('από 45,00 € σε 54,00 € · άλλαξε: σημείωση'));
    expect(say('transactions/a', was: t, now: {...t, 'date': '2026-12-11'}), endsWith('από 10 Δεκ 2026 σε 11 Δεκ 2026'));
    expect(say('transactions/a', was: t, now: {...t, 'created': 'x'}), isNull);
  });

  test('πάγια', () {
    final p = {...t, 'planned': true};
    expect(say('transactions/g_r1_2026-12', now: p, auto: true), startsWith('μπήκε αυτόματα έξοδο'));
    expect(say('transactions/g_r1_2026-12', was: p, now: t), startsWith('σημείωσε «Έγινε» σε έξοδο'));
    expect(say('transactions/g_r1_2026-12', was: p, now: {...p, 'amount': 50}), isNull); // ακολουθεί την αλλαγή του πάγιου
    const r = {'amount': 30, 'categoryId': 'x_super', 'active': true, 'skip': <String>[]};
    expect(say('recurring/r1', was: r, now: {...r, 'active': false}), 'διέκοψε πάγιο | 30,00 € · Σούπερ μάρκετ');
    expect(say('recurring/r1', was: r, now: {...r, 'skip': ['2026-12']}), isNull);
  });

  test('οι άλλες ενότητες λένε και σε ποιον ανήκουν', () {
    expect(say('cars/c1/services/s9', now: {'work': 'Λάδια', 'cost': 80}), 'πρόσθεσε σέρβις | 80,00 € · Αυτοκίνητο Α · Λάδια');
    expect(say('people/p1/entries/e9', now: {'amount': 20, 'text': 'ρεύμα'}), 'πρόσθεσε ποσό στις Οφειλές | 20,00 € · Συγγενής Δ · ρεύμα');
    expect(say('settings/persons', was: {'value': ['Α']}, now: {'value': ['Α', 'Β']}), 'άλλαξε κοινή ρύθμιση | Πρόσωπα · άλλαξε: τιμή');
  });

  test('κάθε εγγραφή των δεδομένων έχει κείμενο, και δεν φαίνεται πουθενά κλειδί ή null', () {
    for (final e in recordsOf(db.data).entries) {
      final v = jsonDecode(e.value), x = say(e.key, now: v is Map ? v.cast() : {'value': v});
      expect(x, isNotNull, reason: e.key);
      expect(x, isNot(contains('εγγραφή')), reason: e.key);
      expect(x, isNot(contains('null')), reason: e.key);
    }
  });
}
