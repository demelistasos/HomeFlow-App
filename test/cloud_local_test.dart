// Οι λογαριασμοί και η οικογένεια με αληθινή βάση στον υπολογιστή του προγραμματιστή (supabase start).
//   CLOUD_LOCAL_KEY=<PUBLISHABLE_KEY> flutter test test/cloud_local_test.dart
// Χωρίς το κλειδί δεν τρέχει. Δεν αγγίζει ποτέ το κανονικό project.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:homeflow/app/cloud.dart';
import 'package:homeflow/data/storage.dart';

void main() {
  final key = Platform.environment['CLOUD_LOCAL_KEY'];
  final run = DateTime.now().microsecondsSinceEpoch;
  final dirs = <Directory>[];
  Storage store() { final d = Directory.systemTemp.createTempSync('nk-cloud-'); dirs.add(d); return Storage.at(d.path); }
  Cloud open(Storage s) => Cloud(s, url: 'http://127.0.0.1:54321', key: key!);
  tearDownAll(() { for (final d in dirs) { d.deleteSync(recursive: true); } });

  test('από τον λογαριασμό ως την αποχώρηση, με δύο συσκευές', skip: key == null ? 'χρειάζεται supabase start' : false, () async {
    final sa = store(), a = open(sa), b = open(store());
    // λογαριασμός
    expect(await a.signIn('dad$run@example.com', 'lathos-kodikos'), contains('δεν είναι σωστά'));
    expect(await a.signUp('dad$run@example.com', 'dokimi-1234'), isNull);
    expect(a.signedIn, isTrue);
    expect(a.familyId, isNull);
    expect(await b.signUp('dad$run@example.com', 'dokimi-1234'), contains('Υπάρχει ήδη'));
    expect(await b.signUp('mum$run@example.com', 'dokimi-1234'), isNull);
    // οικογένεια και πρόσκληση
    expect(await a.createFamily('Δοκιμή', 'Μπαμπάς'), isNull);
    expect(a.me!.admin, isTrue);
    expect(await b.join('ABCDE-FGHJK', 'Μαμά'), contains('δεν ισχύει'));
    final i = await a.invite(seesAll: false);
    expect(i.error, isNull);
    expect(a.invites, hasLength(1));
    expect(await b.join(i.code!.toLowerCase(), 'Μαμά'), isNull);
    expect(b.members.map((m) => m.name), ['Μπαμπάς', 'Μαμά']);
    expect(b.me!.seesAll, isFalse);
    expect(b.invites, isEmpty);
    expect((await b.invite(seesAll: true)).code, isNull);
    // δικαιώματα
    await a.refresh();
    expect(a.invites, isEmpty);
    expect(await a.setSeesAll(a.members.last, true), isNull);
    await b.refresh();
    expect(b.me!.seesAll, isTrue);
    // άκυρη πρόσκληση
    final x = await a.invite(seesAll: true);
    expect(await a.cancelInvite(a.invites.single), isNull);
    expect(a.invites, isEmpty);
    // ξανανοίγει η εφαρμογή: μένει συνδεδεμένος
    final a2 = open(sa);
    await a2.restore();
    expect(a2.familyName, 'Δοκιμή');
    // αποχώρηση, αποσύνδεση
    expect(await b.remove(b.me!), isNull);
    expect(b.familyId, isNull);
    expect(await b.join(x.code!, 'Μαμά'), contains('δεν ισχύει'));
    expect(await a.signOut(), isNull);
    expect(a.signedIn, isFalse);
    expect(sa.cfg('cloudSession'), isNull);
    for (final c in [a, a2, b]) { c.dispose(); }
  });

  test('χωρίς ίντερνετ: απλό μήνυμα', () async {
    final c = Cloud(store(), url: 'http://127.0.0.1:9', key: 'x');
    expect(await c.signIn('a@example.com', 'dokimi-1234'), contains('σύνδεση στο ίντερνετ'));
    c.dispose();
  });
}
