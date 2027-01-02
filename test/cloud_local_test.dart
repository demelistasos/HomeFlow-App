// Οι λογαριασμοί και η οικογένεια με αληθινή βάση στον υπολογιστή του προγραμματιστή (supabase start).
//   CLOUD_LOCAL_KEY=<PUBLISHABLE_KEY> flutter test test/cloud_local_test.dart
// Χωρίς το κλειδί δεν τρέχει. Δεν αγγίζει ποτέ το κανονικό project.
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:homeflow/app/cloud.dart';
import 'package:homeflow/app/state.dart';
import 'package:homeflow/app/sync.dart';
import 'package:homeflow/data/changes.dart';
import 'package:homeflow/data/db.dart';
import 'package:homeflow/data/storage.dart';
import 'package:homeflow/data/model.dart';
import 'package:homeflow/data/tx.dart';
import 'package:homeflow/data/phase3.dart';
import 'package:homeflow/data/phase4.dart';
import 'package:supabase/supabase.dart';

/// Ο 6ψήφιος που θα έδειχνε τώρα η εφαρμογή κωδικών (RFC 6238)
String totp(String secret) {
  final bits = secret.split('').map((c) => 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567'.indexOf(c).toRadixString(2).padLeft(5, '0')).join();
  final key = [for (var i = 0; i + 8 <= bits.length; i += 8) int.parse(bits.substring(i, i + 8), radix: 2)];
  final t = DateTime.now().millisecondsSinceEpoch ~/ 30000;
  final h = Hmac(sha1, key).convert([0, 0, 0, 0, for (var i = 24; i >= 0; i -= 8) t >> i & 255]).bytes, o = h.last & 15;
  return '${((h[o] & 127) << 24 | h[o + 1] << 16 | h[o + 2] << 8 | h[o + 3]) % 1000000}'.padLeft(6, '0');
}
String wrong(String code) => code == '000000' ? '000001' : '000000';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null; // το binding των δοκιμών κόβει το δίκτυο
  final key = Platform.environment['CLOUD_LOCAL_KEY'];
  final run = DateTime.now().microsecondsSinceEpoch;
  final dirs = <Directory>[];
  Storage store() { final d = Directory.systemTemp.createTempSync('nk-cloud-'); dirs.add(d); return Storage.at(d.path); }
  Cloud open(Storage s) => Cloud(s, url: 'http://127.0.0.1:54321', key: key!);
  /// Ο τελευταίος κωδικός που «έφτασε» στο email (Mailpit, η παγίδα του supabase start), μετά από [after] μηνύματα
  Future<String> mail(String to, {int after = 0}) async {
    Future<dynamic> get(String p) async => jsonDecode(await (await (await HttpClient().getUrl(Uri.parse('http://127.0.0.1:54324/api/v1/$p'))).close()).transform(utf8.decoder).join());
    for (var i = 0; i < 50; i++) {
      final l = (await get('search?query=to:$to') as Map)['messages'] as List;
      if (l.length > after) return RegExp(r'>(\d{6})<').firstMatch('${(await get('message/${(l.first as Map)['ID']}') as Map)['HTML']}')![1]!;
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    throw 'δεν ήρθε email στο $to';
  }
  /// Εγγραφή μέχρι το τέλος: και ο κωδικός από το email
  Future<String?> register(Cloud c, String email, String username, String password) async =>
      await c.signUp(email, username, password) ?? await c.useCode(email, await mail(email), password, signUp: true);
  tearDownAll(() { for (final d in dirs) { d.deleteSync(recursive: true); } });

  test('κωδικοί στο email: επιβεβαίωση και «ξέχασα τον κωδικό»', skip: key == null ? 'χρειάζεται supabase start' : false, () async {
    final to = 'mail$run@example.com', sc = store(), other = open(store()), c = open(sc);
    // κάποιος γράφεται με ξένο email· μετά ο αληθινός κάτοχος
    expect(await other.signUp(to, '', 'Xenos-123456'), isNull);
    expect((other.waitsForEmail, other.signedIn), (true, false));
    await Future<void>.delayed(const Duration(milliseconds: 1100)); // ένα email το δευτερόλεπτο
    expect(await c.signUp(to, '', 'Dikos-123456'), isNull);
    final k = await mail(to, after: 1);
    expect(await c.useCode(to, k == '000000' ? '000001' : '000000', 'Dikos-123456', signUp: true), contains('δεν είναι σωστός'));
    expect(c.signedIn, isFalse);
    expect(await c.useCode(to, k, 'Dikos-123456', signUp: true), isNull);
    expect((c.signedIn, c.email), (true, to));
    expect(await other.signIn(to, 'Xenos-123456'), contains('δεν είναι σωστά')); // ο ξένος κωδικός δεν ισχύει
    // «ξέχασα τον κωδικό»: ίδια απάντηση και για email που δεν υπάρχει
    final d = open(store());
    expect(await d.sendCode('kaneis$run@example.com', signUp: false), isNull);
    expect(await d.sendCode(to, signUp: false), isNull);
    final f = await mail(to, after: 2);
    expect(await d.useCode(to, f, 'eykolos', signUp: false), contains('πολύ εύκολος'));
    expect(d.signedIn, isFalse); // όχι μέσα πριν μπει ο νέος κωδικός
    expect(await d.useCode(to, f, 'Neos-1234567', signUp: false), isNull); // ο ίδιος κωδικός, δεύτερη προσπάθεια
    expect(d.signedIn, isTrue);
    expect(await other.signIn(to, 'Dikos-123456'), contains('δεν είναι σωστά'));
    // η παλιά συσκευή δεν ανανεώνει πια τη σύνδεσή της
    final old = SupabaseClient('http://127.0.0.1:54321', key!, authOptions: const AuthClientOptions(authFlowType: AuthFlowType.implicit));
    await expectLater(old.auth.setSession('${(jsonDecode(sc.cfg('cloudSession') as String) as Map)['refresh_token']}'), throwsA(isA<AuthException>()));
    await old.dispose();
    expect(await other.useCode(to, f, 'Kleftis-12345', signUp: false), contains('έχει λήξει')); // μία φορά
    // λογαριασμός που δεν επιβεβαιώθηκε: η σύνδεση στέλνει νέον κωδικό
    final late = 'late$run@example.com';
    expect(await other.signUp(late, '', 'Dokimi-12345'), isNull);
    await mail(late);
    await Future<void>.delayed(const Duration(milliseconds: 1100));
    expect(await other.signIn(late, 'Dokimi-12345'), isNull);
    expect((other.waitsForEmail, other.signedIn), (true, false));
    expect(await other.useCode(late, await mail(late, after: 1), 'Dokimi-12345', signUp: true), isNull);
    expect(other.signedIn, isTrue);
    for (final x in [other, c, d]) { x.dispose(); }
  });

  test('δεύτερο βήμα στη σύνδεση', skip: key == null ? 'χρειάζεται supabase start' : false, () async {
    final to = 'second$run@example.com', sa = store(), sb = store(), a = open(sa), b = open(sb);
    expect(await register(a, to, 'second.$run', 'Dokimi-12345'), isNull);
    expect(await a.createFamily('Δοκιμή', 'Ένας'), isNull);
    expect(await b.signIn(to, 'Dokimi-12345'), isNull);
    expect((a.secondStep, b.needsCode), (false, false));
    // ένα άνοιγμα που έμεινε στη μέση δεν ζητάει τίποτα και δεν εμποδίζει το επόμενο
    expect((await a.startSecondStep()).error, isNull);
    expect(a.secondStep, isFalse);
    await a.load();
    final s = await a.startSecondStep();
    expect((s.error, s.uri.startsWith('otpauth://totp/NIKOnomy')), (null, true));
    expect(await a.finishSecondStep(s.id!, wrong(totp(s.key))), contains('6ψήφιος'));
    expect(a.secondStep, isFalse);
    expect(await a.finishSecondStep(s.id!, totp(s.key)), isNull);
    expect((a.secondStep, a.needsCode, a.signedIn), (true, false, true));
    await a.load();
    // η άλλη συσκευή, που ήταν ήδη μέσα μόνο με τον κωδικό πρόσβασης: βγαίνει
    await expectLater(b.load(), throwsA(predicate((e) => cloudError(e!).contains('κωδικός από την εφαρμογή'))));
    await Future<void>.delayed(Duration.zero);
    expect((b.signedIn, b.hasSession, sb.cfg('cloudSession')), (false, false, null));
    expect(await b.signIn(to, 'Dokimi-12345'), isNull);
    expect((b.needsCode, b.signedIn), (true, false));
    expect(await b.enterCode(wrong(totp(s.key))), contains('6ψήφιος'));
    expect(await b.enterCode(totp(s.key)), isNull);
    expect((b.needsCode, b.signedIn), (false, true));
    await a.load(); // η πρώτη μένει μέσα
    // σύνδεση από την αρχή, με email και με username: μόνο ο κωδικός πρόσβασης δεν φτάνει
    for (final who in [to, 'second.$run']) {
      final sc = store(), c = open(sc);
      expect(await c.signIn(who, 'Dokimi-12345'), isNull);
      expect((c.needsCode, c.signedIn, c.sessionUser, c.familyId, sc.cfg('cloudSession')), (true, false, null, null, null));
      await expectLater(c.load(), throwsA(anything));
      expect(await c.enterCode(totp(s.key)), isNull);
      expect((c.signedIn, c.familyName, sc.cfg('cloudSession') != null), (true, 'Δοκιμή', true));
      c.dispose();
    }
    // «ξέχασα τον κωδικό»: το email μόνο του δεν φτάνει
    await Future<void>.delayed(const Duration(milliseconds: 1100));
    final d = open(store());
    expect(await d.sendCode(to, signUp: false), isNull);
    expect(await d.useCode(to, await mail(to, after: 1), 'Neos-1234567', signUp: false), isNull);
    expect((d.needsCode, d.signedIn), (true, false));
    final old = open(store());
    expect(await old.signIn(to, 'Dokimi-12345'), isNull); // δεν άλλαξε ακόμα
    expect(await d.enterCode(totp(s.key)), isNull);
    expect((d.needsCode, d.signedIn, d.familyName), (false, true, 'Δοκιμή'));
    expect(await old.signIn(to, 'Dokimi-12345'), contains('δεν είναι σωστά'));
    // αλλαγή κωδικού, κλείσιμο και διαγραφές: με τον κωδικό πρόσβασης και τον 6ψήφιο
    expect(await d.changePassword('Neos-1234567', 'Allos-1234567'), contains('Χρειάζεται και ο κωδικός'));
    expect(d.signedIn, isTrue);
    expect(await d.changePassword('Neos-1234567', 'Allos-1234567', code: totp(s.key)), isNull);
    expect(await d.deleteFamily('Allos-1234567', code: wrong(totp(s.key))), contains('6ψήφιος'));
    expect(await d.deleteFamily('Allos-1234567', code: totp(s.key)), isNull);
    expect(await d.stopSecondStep('lathos-kodikos', totp(s.key)), contains('δεν είναι σωστός'));
    expect(d.secondStep, isTrue);
    expect(await d.stopSecondStep('Allos-1234567', totp(s.key)), isNull);
    expect((d.secondStep, d.signedIn), (false, true));
    await d.load();
    expect(await old.signIn(to, 'Allos-1234567'), isNull);
    expect((old.needsCode, old.signedIn), (false, true));
    expect(await d.deleteAccount('Allos-1234567'), isNull);
    for (final x in [a, b, d, old]) { x.dispose(); }
  });

  test('από τον λογαριασμό ως την αποχώρηση, με δύο συσκευές', skip: key == null ? 'χρειάζεται supabase start' : false, () async {
    final sa = store(), a = open(sa), b = open(store());
    // λογαριασμός
    expect(await a.signIn('dad$run@example.com', 'lathos-kodikos'), contains('δεν είναι σωστά'));
    expect(await register(a, 'dad$run@example.com', 'Dad.$run', 'Dokimi-12345'), isNull);
    expect(a.signedIn, isTrue);
    expect(a.familyId, isNull);
    expect(await b.signUp('dad$run@example.com', '', 'Dokimi-12345'), contains('Υπάρχει ήδη'));
    expect(await register(b, 'mum$run@example.com', '', 'Dokimi-12345'), isNull);
    // username: το δικό του, μοναδικό, και σύνδεση με αυτό
    expect(a.username, 'dad.$run');
    expect(b.username, 'mum$run');
    expect(await b.setUsername('DAD.$run'), contains('έχει ήδη άλλος'));
    expect(await b.setUsername('mama.$run'), isNull);
    expect(await b.signOut(), isNull);
    expect(await b.signIn('mama.$run', 'lathos-kodikos'), contains('δεν είναι σωστά'));
    expect(await b.signIn('kaneis.$run', 'Dokimi-12345'), contains('δεν είναι σωστά'));
    expect(await b.signIn(' Mama.$run ', 'Dokimi-12345'), isNull);
    expect((b.signedIn, b.email, b.username), (true, 'mum$run@example.com', 'mama.$run'));
    // κωδικός: η βάση δεν δέχεται εύκολο, και η αλλαγή θέλει τον τωρινό
    expect(await open(store()).signUp('easy$run@example.com', '', 'dokimi-1234'), contains('πολύ εύκολος'));
    expect(await b.changePassword('lathos-kodikos', 'Allos-12345678'), contains('τωρινός'));
    expect(await b.changePassword('Dokimi-12345', 'Allos-12345678'), isNull);
    expect(await b.signOut(), isNull);
    expect(await b.signIn('mama.$run', 'Dokimi-12345'), contains('δεν είναι σωστά'));
    expect(await b.signIn('mama.$run', 'Allos-12345678'), isNull);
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
    // χωρίς «Να με θυμάσαι»: συνδεδεμένος τώρα, αλλά το επόμενο άνοιγμα ζητάει κωδικό
    a.remember = false;
    expect(await a.signIn('dad$run@example.com', 'Dokimi-12345'), isNull);
    expect(a.hasSession, isTrue);
    final a3 = open(sa);
    await a3.restore();
    expect(a3.hasSession, isFalse);
    a3.dispose();
    // διαγραφή: μόνο με τον κωδικό, ο admin πρώτα την ομάδα
    expect(await b.join((await a.invite(seesAll: true)).code!, 'Μαμά'), isNull);
    expect(await b.deleteAccount('lathos-kodikos'), contains('δεν είναι σωστός'));
    expect(await b.deleteFamily('Allos-12345678'), isNotNull);
    expect(await a.deleteAccount('Dokimi-12345'), contains('πρώτα την ομάδα'));
    expect(await b.deleteAccount('Allos-12345678'), isNull);
    expect(await b.signOut(), isNull);
    expect((b.signedIn, b.hasSession), (false, false));
    expect(await b.signIn('mum$run@example.com', 'Allos-12345678'), contains('δεν είναι σωστά'));
    expect(await b.signIn('mama.$run', 'Allos-12345678'), contains('δεν είναι σωστά'));
    await a.refresh();
    expect(a.members.map((m) => m.name), ['Μπαμπάς']);
    expect(await a.deleteFamily('Dokimi-12345'), isNull);
    expect((a.familyId, a.loaded, a.signedIn), (null, true, true));
    expect(await a.createFamily('Νέα', 'Μπαμπάς'), isNull);
    expect(await a.deleteFamily('Dokimi-12345'), isNull);
    expect(await a.deleteAccount('Dokimi-12345'), isNull);
    expect(await a.signOut(), isNull);
    expect(await register(b, 'mum$run@example.com', '', 'Dokimi-12345'), isNull); // το email ελευθερώθηκε
    for (final c in [a, a2, b]) { c.dispose(); }
  });

  test('συγχρονισμός: ανέβασμα, μέλος που βλέπει όλα, μέλος που βλέπει μόνο τα δικά του', skip: key == null ? 'χρειάζεται supabase start' : false, () async {
    Future<(AppState, Cloud, Sync)> device({bool demo = false}) async {
      final st = store(), app = AppState(st);
      if (demo) { File(st.dataFile)..parent.createSync(recursive: true)..writeAsStringSync(File('test/parity/fixture.json').readAsStringSync()); }
      await app.init(timers: false);
      if (app.db == null) await app.startFresh();
      final cloud = open(st), sync = app.sync = Sync(app, cloud);
      await sync.start(timers: false);
      return (app, cloud, sync);
    }
    Future<void> add(AppState app, String id, num amount) async {
      app.db!.transactions.add({'id': id, 'type': 'expense', 'amount': amount, 'date': '2026-12-10', 'categoryId': app.db!.categories.first['id']});
      await app.persist();
    }
    Records recs(AppState x) => recordsOf(normalize(jsonDecode(jsonEncode(x.db!.data)) as Map));
    List<String> diff(AppState a, AppState b) => [for (final c in changesBetween(recs(a), recs(b))) '$c'];
    J? tx(AppState a, String id) => a.db!.transactions.where((t) => t['id'] == id).firstOrNull;

    final (a, ca, sa) = await device(demo: true);
    final (b, cb, sb) = await device();
    final (c, cc, sc) = await device();
    expect(await register(ca, 'sync-a$run@example.com', '', 'Dokimi-12345'), isNull);
    expect(await ca.createFamily('Συγχρονισμός', 'Μπαμπάς'), isNull);
    await sa.startUpload();
    expect((sa.status, sa.waiting), (SyncStatus.ok, 0));
    expect(await sa.look(), hasLength(recordsOf(a.db!.data).length));

    for (final (cl, s, name, all) in [(cb, sb, 'Μαμά', true), (cc, sc, 'Παιδί', false)]) {
      expect(await register(cl, 'sync-$name$run@example.com'.replaceAll('Μαμά', 'b').replaceAll('Παιδί', 'c'), '', 'Dokimi-12345'), isNull);
      expect(await cl.join((await ca.invite(seesAll: all)).code!, name), isNull);
      await s.startFrom(await s.look());
      expect((s.status, s.waiting), (SyncStatus.ok, 0));
    }
    expect(diff(a, b), isEmpty);
    expect(c.db!.transactions, isEmpty);
    expect(c.db!.categories, hasLength(a.db!.categories.length));

    // ο καθένας προσθέτει
    await add(b, 'mum1', 12.5);
    await add(c, 'kid1', 3);
    await sb.now();
    await sc.now();
    await sa.now();
    expect((tx(a, 'mum1')!['amount'], tx(a, 'kid1')!['amount']), (12.5, 3));
    expect(tx(c, 'mum1'), isNull);

    // το μέλος δεν αλλάζει ξένη κίνηση, πατάει όμως «Έγινε» σε πάγιο. Ο admin αλλάζει τα πάντα.
    final his = a.db!.transactions.firstWhere((t) => t['source'] != 'recurring' && t['id'] != 'mum1' && t['id'] != 'kid1');
    final was = his['amount'];
    final due = b.db!.transactions.firstWhere((t) => '${t['id']}'.startsWith('g_') && t['planned'] == true);
    tx(b, '${his['id']}')!['amount'] = 9999;
    due['planned'] = false;
    tx(a, 'kid1')!['amount'] = 4;
    await sb.now();
    await sa.now();
    await sc.now();
    expect(tx(b, '${his['id']}')!['amount'], was);
    expect(tx(a, '${due['id']}')!['planned'], false);
    expect(tx(c, 'kid1')!['amount'], 4);
    await sb.now();
    expect(diff(a, b), isEmpty);

    // δραστηριότητα
    final all = await ca.activity(ca.familyId!, limit: 100);
    expect(all.map((x) => (x.kind, x.user, x.key)), containsAll([('add', 'Μαμά', 'transactions/mum1'), ('add', 'Παιδί', 'transactions/kid1'), ('edit', 'Μπαμπάς', 'transactions/kid1')]));
    expect(all.length, lessThan(10)); // χωρίς το πρώτο ανέβασμα
    expect((await ca.activity(ca.familyId!, after: all.last.id, user: cb.userId)).every((x) => x.user == 'Μαμά' && x.id > all.last.id), isTrue);
    expect((await cc.activity(cc.familyId!)).map((x) => x.key).toSet(), {'transactions/kid1'});
    expect(sa.news.map((x) => x.key), containsAll(['transactions/mum1', 'transactions/kid1', 'transactions/${due['id']}']));

    // ο admin ανοίγει στο παιδί έναν λογαριασμό: μόνο όσα το αφορούν, χωρίς υπόλοιπο
    final acc = a.db!.openAccounts.firstWhere((x) => x['currency'] == 'EUR'), id = '${acc['id']}';
    final kid = ca.members.firstWhere((m) => m.name == 'Παιδί');
    expect(await ca.setView(kid, accounts: [id], items: [], person: 'Παιδί'), isNull);
    expect(await cb.setView(kid, accounts: [id], items: [], person: 'Παιδί'), isNotNull); // μόνο ο admin
    expect(a.db!.saveAccMove(AccMoveDraft(id, 'in')..amountStr = '50'..person = 'Παιδί').error, isNull);
    expect(a.db!.saveAccMove(AccMoveDraft(id, 'in')..amountStr = '900').error, isNull);
    for (final (k, who) in [('for-kid', 'Παιδί'), ('for-dad', 'Μπαμπάς')]) {
      a.db!.transactions.add({'id': k, 'type': 'expense', 'amount': 8, 'date': '2026-12-11', 'categoryId': a.db!.categories.first['id'], 'accountId': id, 'person': who});
    }
    await a.persist();
    await sa.now();
    await sc.now();
    expect((sc.status, sc.waiting), (SyncStatus.ok, 0));
    final seen = c.db!.accounts.single;
    expect((seen['id'], seen['limited'], (seen['moves'] as List).length, ((seen['history'] as List?) ?? const []).length), (id, true, 1, 0));
    expect((c.db!.lastBal(seen), c.db!.seenSum(seen)), (null, 42));
    expect(c.db!.transactions.map((t) => t['id']).toSet(), {'kid1', 'for-kid'});
    final file = File(c.storage.dataFile).readAsStringSync() + File(c.storage.syncFile.path).readAsStringSync();
    for (final other in a.db!.accounts) { if (other['id'] != id) expect(file, isNot(contains('"${other['id']}"'))); }
    expect(file, isNot(contains('for-dad')));
    expect(file, isNot(matches(RegExp(r'amount\\*":900')))); // σκέτο «900» μπορεί να τύχει μέσα σε κάποιο id
    expect(file, matches(RegExp(r'amount\\*":50')));
    // το παιδί περνάει δική του κίνηση στον λογαριασμό, και ο admin γράφει αλλού μία που ήταν δική του
    expect(c.db!.saveAccMove(AccMoveDraft(id, 'out')..amountStr = '5').error, isNull);
    await c.persist();
    await sc.now();
    tx(a, 'for-kid')!['person'] = 'Μπαμπάς';
    await a.persist();
    await sa.now();
    await sc.now();
    expect(tx(c, 'for-kid'), isNull);
    expect(c.db!.seenSum(c.db!.accounts.single), 45);
    // ενοίκιο, οφειλή και δόση φόρου που του ανοίγει ο admin
    final ten = a.db!.tenants.first, who = a.db!.people.first, tax = a.db!.taxes.first;
    a.db!.transactions.add({'id': 'rent-dad', 'type': 'income', 'amount': 100, 'date': '2026-11-03', 'categoryId': a.db!.rentCatId(), 'tenantId': ten['id'], 'accountId': id, 'note': 'μυστικό'});
    await a.persist();
    await sa.now();
    expect(await ca.setView(kid, accounts: [id], items: ['tenants/${ten['id']}', 'people/${who['id']}', 'taxes/${tax['id']}'], person: 'Παιδί'), isNull);
    await sc.now();
    expect(c.db!.tenants.map((x) => x['id']), [ten['id']]);
    expect((c.db!.people.length, c.db!.taxes.length, c.db!.cars.length), (1, 1, 0));
    expect(c.db!.currentRent(c.db!.tenants.single), a.db!.currentRent(ten));
    expect(tx(c, 'rent-dad')!.containsKey('accountId'), isFalse);
    expect(File(c.storage.dataFile).readAsStringSync(), isNot(contains('μυστικό')));
    c.db!.saveTx(c.db!.tenantPayDraft(c.db!.tenants.single)..amountStr = '123');
    (c.db!.people.single['entries'] as List).add({'id': 'kid-e', 'date': '2026-12-20', 'text': 'x', 'amount': 5, 'dir': 'in'});
    final due2 = c.db!.instOf(c.db!.taxes.single).indexWhere((i) => i['paid'] != true);
    expect(c.db!.taxPay(c.db!.taxes.single, due2, amountStr: '120,50', date: '2026-12-20', addExpense: false), isNull);
    await c.persist();
    await sc.now();
    expect((sc.status, sc.waiting), (SyncStatus.ok, 0));
    await sa.now();
    expect(a.db!.tenantPayments(ten).map((x) => x['amount']), contains(123));
    expect((a.db!.people.first['entries'] as List).map((x) => x['id']), contains('kid-e'));
    expect(a.db!.instOf(a.db!.taxes.first)[due2]['paid'], true);
    expect(a.db!.instOf(a.db!.taxes.first)[due2].containsKey('limited'), isFalse);
    expect(jsonEncode(a.db!.data), isNot(contains('"limited"')));
    // παίρνει πίσω την πληρωμή
    c.db!.taxUnpay(c.db!.taxes.single, due2);
    await c.persist();
    await sc.now();
    expect((sc.status, sc.waiting), (SyncStatus.ok, 0));
    await sa.now();
    expect(a.db!.instOf(a.db!.taxes.first)[due2]['paid'], false);
    // αλλάζει κάτι ξένο: γυρίζει πίσω
    c.db!.tenants.single['name'] = 'Άλλο όνομα';
    await c.persist();
    await sc.now();
    expect(c.db!.tenants.single['name'], ten['name']);
    // το όνομα γράφτηκε λάθος: αλλάζει παντού, και το παιδί συνεχίζει να βλέπει τα ίδια
    a.cloud = ca;
    final before = (c.db!.accounts.single['moves'] as List).length;
    expect(before, greaterThan(0));
    expect(await a.renameMember(ca.members.firstWhere((m) => m.name == 'Παιδί'), 'Κώστας'), isNull);
    expect(await ca.renameFamily('Σωστό'), isNull);
    expect(await cc.renameMember(kid, 'Χ', person: 'Χ'), isNotNull); // μόνο ο admin
    await a.persist();
    await sa.now();
    await sc.now();
    expect((sc.status, sc.waiting), (SyncStatus.ok, 0));
    expect((cc.familyName, cc.me!.name, cc.me!.person), ('Σωστό', 'Κώστας', 'Κώστας'));
    expect((c.db!.accounts.single['moves'] as List).length, before);
    expect(jsonEncode([for (final x in ['transactions', 'accounts']) a.db!.data[x]]), isNot(contains('Παιδί')));
    expect(jsonEncode([for (final x in ['transactions', 'accounts']) c.db!.data[x]]), isNot(contains('Παιδί')));
    expect(await a.renameMember(ca.members.firstWhere((m) => m.name == 'Κώστας'), 'μπαμπας'), contains('υπάρχει ήδη'));
    a.cloud = null;
    // κλείνει η πρόσβαση
    expect(await ca.setView(kid, accounts: [], items: [], person: 'Παιδί'), isNull);
    await sc.now();
    expect(c.db!.accounts, isEmpty);
    expect((c.db!.tenants.length, c.db!.taxes.length, tx(c, 'rent-dad')), (0, 0, null));
    await sb.now();
    expect(diff(a, b), isEmpty);

    // λιγότερα δικαιώματα: φεύγουν από τη συσκευή, μένουν στη βάση
    final n = (await sa.look()).length;
    expect(await ca.setSeesAll(ca.members.firstWhere((m) => m.name == 'Μαμά'), false), isNull);
    await sb.now();
    expect(b.db!.transactions.map((t) => t['id']), containsAll(['mum1']));
    expect(tx(b, '${his['id']}'), isNull);
    expect((await sa.look()).length, n);
    for (final x in [a, b, c]) { x.sync!.dispose(); x.cloud?.dispose(); x.dispose(); }
    for (final x in [ca, cb, cc]) { x.dispose(); }
  });

  test('νέο μέλος: συνδέεται, γράφει τον κωδικό πρόσκλησης, και όλα κατεβαίνουν μόνα τους', skip: key == null ? 'χρειάζεται supabase start' : false, () async {
    Future<(AppState, Cloud, Sync)> device({bool demo = false}) async {
      final st = store(), app = AppState(st);
      if (demo) { File(st.dataFile)..parent.createSync(recursive: true)..writeAsStringSync(File('test/parity/fixture.json').readAsStringSync()); }
      final cloud = open(st), sync = app.sync = Sync(app, cloud);
      app.cloud = cloud;
      await app.init(timers: false);
      await sync.start(timers: false);
      return (app, cloud, sync);
    }
    Future<void> until(bool Function() ok) async { for (var i = 0; i < 100 && !ok(); i++) { await Future<void>.delayed(const Duration(milliseconds: 50)); } }
    final (a, ca, sa) = await device(demo: true);
    expect(await register(ca, 'auto-a$run@example.com', '', 'Dokimi-12345'), isNull);
    await a.follow();
    await a.claimDevice(true);
    expect(await ca.createFamily('Αυτόματα', 'Μπαμπάς'), isNull);
    expect(sa.on, isFalse); // ο admin ανεβάζει μόνο ο ίδιος
    await sa.startUpload();
    final n = (await sa.look()).length;
    final (b, cb, sb) = await device();
    expect(await register(cb, 'auto-b$run@example.com', '', 'Dokimi-12345'), isNull);
    expect(await cb.join((await ca.invite(seesAll: true)).code!, 'Μαμά'), isNull);
    await until(() => sb.status == SyncStatus.ok);
    expect((sb.on, sb.status, sb.waiting), (true, SyncStatus.ok, 0));
    expect(b.db!.transactions.length, a.db!.transactions.length);
    expect((await sa.look()).length, n);
    for (final x in [a, b]) { x.cloud = null; x.sync!.dispose(); x.dispose(); }
    for (final x in [ca, cb]) { x.dispose(); }
  });

  test('χωρίς ίντερνετ: απλό μήνυμα', () async {
    final c = Cloud(store(), url: 'http://127.0.0.1:9', key: 'x');
    expect(await c.signIn('a@example.com', 'Dokimi-12345'), contains('σύνδεση στο ίντερνετ'));
    c.dispose();
  });
}
