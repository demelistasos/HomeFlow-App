// Ρυθμίσεις → Οικογένεια, με ψεύτικη σύνδεση (χωρίς ίντερνετ)
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:homeflow/app/cloud.dart';
import 'package:homeflow/app/state.dart';
import 'package:homeflow/core/format.dart';
import 'package:homeflow/app/sync.dart';
import 'package:homeflow/data/activity.dart';
import 'package:homeflow/data/storage.dart';
import 'package:homeflow/main.dart';
import 'package:homeflow/data/phase4.dart';
import 'package:homeflow/data/tx.dart';
import 'package:homeflow/data/model.dart';
import 'package:homeflow/ui/forms.dart';
import 'package:homeflow/ui/forms3.dart';
import 'package:homeflow/ui/pages/login_screen.dart';
import 'package:homeflow/ui/pages/start_screens.dart';
import 'package:homeflow/ui/shell.dart';
import 'package:supabase/supabase.dart' show AuthRetryableFetchException;

class FakeCloud extends Cloud {
  FakeCloud(super.storage) : super(url: 'http://127.0.0.1:9', key: 'x');
  bool on = false;
  final log = <String>[];
  /// Με επιβεβαίωση email: η εγγραφή και η πρώτη σύνδεση ζητούν κωδικό
  bool confirms = false;
  @override
  Future<String?> sendCode(String email, {required bool signUp}) => _ok('code $email $signUp');
  @override
  Future<String?> useCode(String email, String code, String password, {required bool signUp}) async =>
      code == '123456' ? _ok('use $email $password $signUp', () { on = loaded = true; waitsForEmail = false; }) : 'Ο κωδικός από το email δεν είναι σωστός ή έχει λήξει.';
  @override
  bool get signedIn => on;
  @override
  String? get userId => on ? 'u1' : null;
  @override
  String? get email => on ? 'admin@example.com' : null;
  Future<String?> _ok(String s, [void Function()? f]) async { log.add(s); f?.call(); notifyListeners(); return null; }
  @override
  Future<String?> refresh() async => null;
  @override
  Future<String?> signUp(String email, String username, String password) => _ok('signUp $email', () { if (waitsForEmail = confirms) return; on = true; loaded = true; this.username = username == 'nikos' ? 'nikos2' : username; });
  @override
  Future<String?> setUsername(String name) => _ok('username $name', () => username = name);
  bool second = false, missing = false;
  @override
  bool get secondStep => second;
  @override
  bool get needsCode => missing;
  @override
  Future<String?> enterCode(String code) async => code == '123456' ? _ok('code', () { missing = false; on = loaded = true; }) : 'Ο 6ψήφιος κωδικός δεν είναι σωστός.';
  @override
  Future<({String? id, String key, String uri, String? error})> startSecondStep() async =>
      (id: 'f1', key: 'JBSWY3DPEHPK3PXPJBSWY3DPEHPK3PXP', uri: 'otpauth://totp/NIKOnomy:mama@example.com?secret=JBSWY3DPEHPK3PXPJBSWY3DPEHPK3PXP&issuer=NIKOnomy', error: null);
  @override
  Future<String?> finishSecondStep(String id, String code) async => code == '123456' ? _ok('second on', () => second = true) : 'Ο 6ψήφιος κωδικός δεν είναι σωστός.';
  @override
  Future<String?> stopSecondStep(String password, String code) async => password == 'Palios-12345' && code == '123456' ? _ok('second off', () => second = false) : 'Ο κωδικός δεν είναι σωστός.';
  @override
  Future<String?> changePassword(String now, String next, {String code = ''}) async => now == 'Palios-12345' && (!secondStep || code == '123456') ? null : 'Ο τωρινός κωδικός δεν είναι σωστός.';
  @override
  Future<String?> signIn(String email, String password) => _ok('signIn $email', () { if (waitsForEmail = confirms) return; on = true; loaded = true; });
  @override
  Future<String?> signOut() => _ok('signOut', () { on = false; loaded = false; members = []; familyId = null; });
  @override
  Future<String?> createFamily(String name, String myName) => _ok('create $name/$myName', () {
        familyId = 'h';
        familyName = name;
        members = [Member(userId: 'u1', name: myName, admin: true, seesAll: true), const Member(userId: 'u2', name: 'Μαρία', admin: false, seesAll: false)];
      });
  @override
  Future<({String? code, String? error})> invite({required bool seesAll}) async {
    invites = [Invite(id: 'i', seesAll: seesAll, expires: DateTime(2027, 1, 3))];
    notifyListeners();
    return (code: 'ABCDE-FGH23', error: null);
  }
  @override
  Future<String?> setSeesAll(Member m, bool all) => _ok('sees ${m.name} $all');
  @override
  Future<String?> setView(Member m, {required List<String> accounts, required List<String> items, required String person}) => _ok('view ${m.name} ${[...accounts, ...items].join('+')} $person', () {
        members = [for (final x in members) x.userId != m.userId ? x : Member(userId: x.userId, name: x.name, admin: x.admin, seesAll: false, accounts: accounts, items: items, person: person)];
      });
  @override
  Future<String?> renameFamily(String name) => _ok('family $name', () => familyName = name);
  @override
  Future<String?> renameMember(Member m, String name, {required String person}) => _ok('rename ${m.name} $name $person', () {
        members = [for (final x in members) x.userId != m.userId ? x : Member(userId: x.userId, name: name, admin: x.admin, seesAll: x.seesAll, accounts: x.accounts, items: x.items, person: person)];
      });
  @override
  Future<String?> deleteAccount(String password, {String code = ''}) async => password == 'Palios-12345' ? _ok('delete account') : 'Ο κωδικός δεν είναι σωστός.';
  @override
  Future<String?> deleteFamily(String password, {String code = ''}) async => password == 'Palios-12345' ? _ok('delete family', () { members = []; familyId = familyName = null; }) : 'Ο κωδικός δεν είναι σωστός.';
  final sent = <String>[];
  List<Activity> acts = [];
  @override
  Future<List<Activity>> activity(String family, {int? after, int? before, String? user, int limit = 50}) async {
    final l = [for (final a in acts) if (a.id > (after ?? 0) && a.id < (before ?? 1 << 40) && (user == null || a.userId == user)) a];
    return (after != null ? l : l.reversed.toList()).take(limit).toList();
  }
  List<CloudRecord> rows = [];
  @override
  Future<void> restore() async {}
  @override
  Future<void> load() async {}
  @override
  Future<List<CloudRecord>> pull(String family, int after) async => [for (final r in rows) if (r.rev > after) r];
  @override
  Future<List<Refused>> push(String family, List<Map<String, dynamic>> changes, {bool import = false}) async {
    for (final c in changes) { sent.add('${c['key']}'); rows.add((key: '${c['key']}', data: c['data'], deleted: c['data'] == null, rev: rows.length + 1)); }
    return [];
  }
  @override
  Future<String?> remove(Member m) => _ok('remove ${m.name}');
}

void main() {
  test('λάθος του server δεν λέγεται «χωρίς ίντερνετ»', () {
    const offline = 'Δεν υπάρχει σύνδεση στο ίντερνετ. Ξαναδοκιμάστε σε λίγο.';
    // όπως το στέλνει η Supabase όταν το Gmail δεν δέχεται τα στοιχεία του SMTP
    final mail = cloudError(AuthRetryableFetchException(message: '{"code":500,"error_code":"unexpected_failure","msg":"Error sending recovery email"}', statusCode: '500'));
    expect(mail, startsWith('Το email δεν στάλθηκε.'));
    expect(cloudError(AuthRetryableFetchException(message: '', statusCode: '503')), startsWith('Η υπηρεσία δεν απαντάει σωστά'));
    expect(cloudError(AuthRetryableFetchException(message: 'SocketException: Failed host lookup')), offline);
  });

  setUpAll(() async {
    clock = () => DateTime(2026, 12, 29, 10); // τα ψεύτικα στοιχεία είναι του Δεκεμβρίου 2026
    await (FontLoader('Commissioner')..addFont(rootBundle.load('assets/fonts/Commissioner.ttf'))).load();
    await (FontLoader('MaterialIcons')..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });

  Future<(AppState, FakeCloud)> open(WidgetTester t, Size size, {bool cloud = true, String? owner = 'u1', bool signedIn = false, Map<String, dynamic>? pin}) async {
    t.view.physicalSize = size * 2;
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final dir = Directory.systemTemp.createTempSync('hf-family-');
    addTearDown(() { try { dir.deleteSync(recursive: true); } catch (_) {} });
    final st = Storage.at(dir.path)..owner = owner;
    final app = AppState(st);
    late FakeCloud fake;
    await t.runAsync(() async {
      fake = FakeCloud(st);
      await app.init(timers: false);
      await app.replaceData(jsonDecode(File('test/parity/fixture.json').readAsStringSync()) as Map<String, dynamic>, 'δοκιμή');
      if (pin != null) { app.db!.settings['pin'] = pin; await app.persist(); }
      fake.on = fake.loaded = signedIn;
      if (cloud) app.cloud = fake;
      await app.follow();
    });
    addTearDown(fake.dispose);
    app.go('settings', tab: 'family');
    await t.pumpWidget(HomeFlowApp(app: app));
    await t.pump(const Duration(seconds: 4));
    return (app, fake);
  }

  // εικόνες για έλεγχο με το μάτι: FAMILY_SHOTS=<φάκελος> flutter test test/family_test.dart
  final shots = Platform.environment['FAMILY_SHOTS'];
  Future<void> shot(WidgetTester t, String name) async {
    await t.pumpAndSettle();
    if (shots != null) await expectLater(find.byType(HomeFlowApp), matchesGoldenFile('$shots/$name.png'));
  }

  for (final (n, size) in [('mobile', const Size(400, 1000)), ('desktop', const Size(1280, 860))]) {
    testWidgets('$n: λογαριασμός, οικογένεια, μέλη, πρόσκληση', (t) async {
      final (app, cloud) = await open(t, size);
      Future<void> tap(Finder f) async { await Scrollable.ensureVisible(t.element(f), alignment: .3); await t.pump(); await t.tap(f); await t.pumpAndSettle(); }

      // πρώτα σύνδεση: τίποτα από την εφαρμογή δεν φαίνεται
      expect(find.byType(Shell), findsNothing);
      await shot(t, '$n-0');
      await tap(find.text('Εγγραφή'));
      await tap(find.text('Δημιουργία λογαριασμού'));
      expect(find.text('Γράψτε σωστά το email σας.'), findsOneWidget);
      await t.enterText(find.widgetWithText(TextField, 'Email'), 'admin@example.com');
      await tap(find.text('Δημιουργία λογαριασμού'));
      expect(find.textContaining('Το username θέλει'), findsOneWidget);
      await t.enterText(find.widgetWithText(TextField, 'Username'), 'nikos');
      await t.enterText(find.widgetWithText(TextField, 'Κωδικός'), 'dokimi-1234567');
      await tap(find.text('Δημιουργία λογαριασμού'));
      expect(find.text('Ο κωδικός θέλει ένα μικρό και ένα κεφαλαίο λατινικό γράμμα.'), findsOneWidget);
      await t.enterText(find.widgetWithText(TextField, 'Κωδικός'), 'Dokimi-12345');
      await tap(find.text('Δημιουργία λογαριασμού'));
      expect(find.text('Οι δύο κωδικοί δεν είναι ίδιοι.'), findsOneWidget);
      expect(cloud.log, isEmpty);
      await shot(t, '$n-1');
      await t.enterText(find.widgetWithText(TextField, 'Επανάληψη κωδικού'), 'Dokimi-12345');
      await tap(find.text('Δημιουργία λογαριασμού'));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await t.pumpAndSettle();

      expect(find.textContaining('Πήρατε το «nikos2»'), findsOneWidget);
      await t.pump(const Duration(seconds: 9));
      await t.pumpAndSettle();
      await t.enterText(find.widgetWithText(TextField, 'Το όνομά σας'), 'Μπαμπάς');
      await t.enterText(find.widgetWithText(TextField, 'Όνομα ομάδας'), 'Η οικογένειά μας');
      await shot(t, '$n-2');
      await tap(find.text('Δημιουργία ομάδας'));
      expect(find.text('Μπαμπάς (εσείς)'), findsOneWidget);
      expect(find.text('Μαρία'), findsOneWidget);

      await tap(find.text('Νέος κωδικός'));
      expect(find.text('ABCDE-FGH23'), findsOneWidget);
      await t.drag(find.byType(ListView).first, const Offset(0, 600));
      await t.pumpAndSettle();
      await shot(t, '$n-3');

      // μία λίστα: και όσοι δεν έχουν λογαριασμό
      expect(app.persons, ['Μπαμπάς', 'Μαρία', ...app.savedPersons]);
      await t.enterText(find.widgetWithText(TextField, 'Νέο όνομα'), 'Γιαγιά');
      await tap(find.text('Προσθήκη'));
      expect(app.savedPersons.last, 'Γιαγιά');
      await t.enterText(find.widgetWithText(TextField, 'Νέο όνομα'), 'μαρια');
      await tap(find.text('Προσθήκη'));
      expect(find.textContaining('υπάρχει ήδη'), findsOneWidget);
      await tap(find.byTooltip('Επιλογές για Μπαμπάς'));
      await tap(find.text('Όνομα στις κινήσεις…'));
      final first = app.savedPersons.first;
      await tap(find.widgetWithText(SimpleDialogOption, first));
      expect(app.persons.first, first);
      expect(app.persons, isNot(contains('Μπαμπάς')));
      expect(app.myPerson, first);
      await shot(t, '$n-3b');
      app.hooks!.openTx('expense');
      await t.pumpAndSettle();
      expect(t.widget<HfChip>(find.widgetWithText(HfChip, first).last).sel, isTrue);
      await shot(t, '$n-3c');
      app.navKey.currentState!.pop();
      await t.pumpAndSettle();
      app.db!.settings.remove('memberPersons');
      app.changed();
      await t.pumpAndSettle();

      await tap(find.byTooltip('Επιλογές για Μαρία'));
      await tap(find.widgetWithText(CheckedPopupMenuItem<String>, 'Βλέπει όλα'));
      await tap(find.byTooltip('Επιλογές για Μαρία'));
      await tap(find.text('Αφαίρεση από την ομάδα'));
      expect(cloud.log, isNot(contains('remove Μαρία'))); // ρωτάει πρώτα
      expect(find.textContaining('στις κινήσεις'), findsNothing);
      await tap(find.text('Αφαίρεση'));
      expect(app.savedPersons, contains('Μαρία')); // μένει στα πρόσωπα χωρίς λογαριασμό
      expect(cloud.log.sublist(2), ['sees Μαρία true', 'remove Μαρία']);
      expect(t.takeException(), isNull);
    });
  }

  for (final (n, size) in [('mobile', const Size(400, 1000)), ('desktop', const Size(1280, 860))]) {
    testWidgets('$n: αλλαγή username και κωδικού', (t) async {
      final (_, cloud) = await open(t, size, signedIn: true);
      cloud.username = 'tasos';
      await cloud.createFamily('Οικογένεια', 'Τάσος');
      await t.pumpAndSettle();
      Future<void> tap(Finder f) async { await t.ensureVisible(f); await t.pump(); await t.tap(f); await t.pumpAndSettle(); }
      await t.scrollUntilVisible(find.text('Αλλαγή username'), 200, scrollable: find.byType(Scrollable).last);
      await shot(t, '$n-user-0');
      await tap(find.text('Αλλαγή username'));
      await t.enterText(find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)), 'τάσος');
      await tap(find.text('Αποθήκευση'));
      expect(find.textContaining('Το username θέλει'), findsOneWidget);
      await t.enterText(find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)), 'tasos.d');
      await tap(find.text('Αποθήκευση'));
      expect(cloud.log.last, 'username tasos.d');
      expect(find.text('Username: tasos.d'), findsOneWidget);
      await tap(find.text('Αλλαγή κωδικού'));
      Future<void> fill(String now, String next) async {
        await t.enterText(find.widgetWithText(TextField, 'Τωρινός κωδικός'), now);
        for (final x in ['Νέος κωδικός', 'Επανάληψη νέου κωδικού']) { await t.enterText(find.widgetWithText(TextField, x), next); }
        await tap(find.text('Αποθήκευση'));
      }
      await fill('Palios-12345', 'mikros');
      expect(find.textContaining('12 χαρακτήρες'), findsOneWidget);
      await shot(t, '$n-user-1');
      await fill('lathos', 'Neos-1234567');
      expect(find.textContaining('τωρινός κωδικός δεν'), findsOneWidget);
      await fill('Palios-12345', 'Neos-1234567');
      expect(find.byType(AlertDialog), findsNothing);
      expect(t.takeException(), isNull);
    });
  }

  for (final (n, size) in [('mobile', const Size(400, 1000)), ('small', const Size(320, 640)), ('desktop', const Size(1280, 860))]) {
    testWidgets('$n: δεύτερο βήμα στη σύνδεση', (t) async {
      final (app, cloud) = await open(t, size, signedIn: true);
      await cloud.createFamily('Οικογένεια', 'Τάσος');
      await t.pumpAndSettle();
      Future<void> tap(Finder f) async { await t.ensureVisible(f); await t.pumpAndSettle(); await t.tap(f); await t.pumpAndSettle(); }
      Finder inDialog(Finder f) => find.descendant(of: find.byType(AlertDialog), matching: f);
      final code = find.widgetWithText(TextField, 'Κωδικός από το κινητό');
      await t.scrollUntilVisible(find.text('Άνοιγμα…'), 200, scrollable: find.byType(Scrollable).last);
      await shot(t, '$n-2fa-0');
      await tap(find.text('Άνοιγμα…'));
      expect(find.text('JBSW Y3DP EHPK 3PXP JBSW Y3DP EHPK 3PXP'), findsOneWidget);
      await shot(t, '$n-2fa-1');
      await tap(inDialog(find.text('Άνοιγμα')));
      expect(cloud.second, isFalse);
      await t.enterText(code, '111111');
      await tap(inDialog(find.text('Άνοιγμα')));
      expect(find.textContaining('δεν είναι σωστός'), findsOneWidget);
      await t.enterText(code, '123456');
      await tap(inDialog(find.text('Άνοιγμα')));
      expect((cloud.second, find.byType(AlertDialog).evaluate().length), (true, 0));
      await t.pump(const Duration(seconds: 9));
      await t.pumpAndSettle();
      // από εδώ και πέρα ζητιέται και ο 6ψήφιος όπου ζητιέται ο κωδικός
      await tap(find.text('Αλλαγή κωδικού'));
      await t.enterText(find.widgetWithText(TextField, 'Τωρινός κωδικός'), 'Palios-12345');
      for (final x in ['Νέος κωδικός', 'Επανάληψη νέου κωδικού']) { await t.enterText(find.widgetWithText(TextField, x), 'Neos-1234567'); }
      await tap(find.text('Αποθήκευση'));
      expect(find.textContaining('και τα 6 ψηφία'), findsOneWidget);
      await shot(t, '$n-2fa-2');
      await t.enterText(code, '123456');
      await tap(find.text('Αποθήκευση'));
      expect(find.byType(AlertDialog), findsNothing);
      await t.pump(const Duration(seconds: 9));
      await t.pumpAndSettle();
      // κλείσιμο
      await tap(find.text('Κλείσιμο…'));
      await t.enterText(inDialog(find.widgetWithText(TextField, 'Ο κωδικός σας')), 'Palios-12345');
      await tap(inDialog(find.text('Κλείσιμο')));
      expect(cloud.second, isTrue);
      await t.enterText(code, '123456');
      await shot(t, '$n-2fa-3');
      await tap(inDialog(find.text('Κλείσιμο')));
      expect(cloud.second, isFalse);
      // σύνδεση: όσο λείπει ο κωδικός δεν φαίνεται τίποτα
      cloud.on = false;
      cloud.missing = true;
      await t.runAsync(app.follow);
      app.changed();
      await t.pumpAndSettle();
      expect(find.byType(Shell), findsNothing);
      expect(find.text('Δεύτερο βήμα'), findsOneWidget);
      await shot(t, '$n-2fa-4');
      await t.enterText(code, '111111');
      await tap(find.text('Είσοδος'));
      expect(find.textContaining('δεν είναι σωστός'), findsOneWidget);
      await t.enterText(code, '123456');
      await tap(find.text('Είσοδος'));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await t.pumpAndSettle();
      expect(find.byType(Shell), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  for (final (n, size) in [('mobile', const Size(400, 1000)), ('small', const Size(320, 640)), ('desktop', const Size(1280, 860))]) {
    testWidgets('$n: διαγραφή ομάδας και λογαριασμού', (t) async {
      final (app, cloud) = await open(t, size, signedIn: true);
      await cloud.createFamily('Οικογένεια', 'Τάσος');
      await t.pumpAndSettle();
      Future<void> tap(Finder f) async { await t.ensureVisible(f); await t.pumpAndSettle(); await t.tap(f); await t.pumpAndSettle(); }
      Finder inDialog(Finder f) => find.descendant(of: find.byType(AlertDialog), matching: f);
      final group = find.text('Διαγραφή ομάδας και όλων των δεδομένων…'), mine = find.text('Διαγραφή λογαριασμού…');
      await t.scrollUntilVisible(group, 200, scrollable: find.byType(Scrollable).last);
      expect(mine, findsNothing); // πρώτα η ομάδα
      await shot(t, '$n-del-0');
      await tap(group);
      await shot(t, '$n-del-1');
      final ok = inDialog(find.widgetWithText(FilledButton, 'Διαγραφή ομάδας')), pass = inDialog(find.widgetWithText(TextField, 'Ο κωδικός σας'));
      await t.enterText(pass, 'Palios-12345');
      await tap(ok);
      expect(find.textContaining('όπως φαίνεται'), findsOneWidget);
      await t.enterText(inDialog(find.widgetWithText(TextField, 'Γράψτε το όνομα της ομάδας')), 'Οικογένεια');
      await t.enterText(pass, 'lathos');
      await tap(ok);
      expect(find.text('Ο κωδικός δεν είναι σωστός.'), findsOneWidget);
      expect(cloud.log, isNot(contains('delete family')));
      await t.enterText(pass, 'Palios-12345');
      final before = app.db!.transactions.length;
      await tap(ok);
      expect(cloud.log.last, 'delete family');
      expect(app.db!.transactions.length, before); // η συσκευή κρατάει τα δικά της

      await t.pump(const Duration(seconds: 9));
      await t.pumpAndSettle();
      await t.scrollUntilVisible(mine, 200, scrollable: find.byType(Scrollable).last);
      await tap(mine);
      await shot(t, '$n-del-2');
      await t.enterText(pass, 'Palios-12345');
      await t.ensureVisible(inDialog(find.widgetWithText(FilledButton, 'Διαγραφή λογαριασμού')));
      await t.runAsync(() async { await t.tap(inDialog(find.widgetWithText(FilledButton, 'Διαγραφή λογαριασμού'))); await Future<void>.delayed(const Duration(milliseconds: 400)); });
      await t.pumpAndSettle();
      expect(cloud.log.sublist(cloud.log.length - 2), ['delete account', 'signOut']);
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.byType(Shell), findsNothing);
      expect((app.db, app.storage.owner, app.storage.hasDeviceData), (null, null, true));
      expect(t.takeException(), isNull);
      await t.pump(const Duration(seconds: 9));
    });
  }

  for (final (n, size) in [('mobile', const Size(400, 1000)), ('desktop', const Size(1280, 860))]) {
    testWidgets('$n: λάθος όνομα στην αρχή, αλλάζει μετά', (t) async {
      final (app, cloud) = await open(t, size, signedIn: true);
      await cloud.createFamily('Οικογενια', 'Τασως');
      await t.pumpAndSettle();
      Future<void> tap(Finder f) async { await t.ensureVisible(f); await t.pump(); await t.tap(f); await t.pumpAndSettle(); }
      Future<void> write(String v) async {
        await t.enterText(find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)), v);
        await tap(find.text('Αποθήκευση'));
      }
      Future<void> rename(String who, String v) async { await tap(find.byTooltip('Επιλογές για $who')); await tap(find.text('Αλλαγή ονόματος…')); await write(v); }
      await shot(t, '$n-name-0');
      await tap(find.text('Αλλαγή ονόματος ομάδας'));
      await shot(t, '$n-name-1');
      await write('  Οικογένεια ');
      expect(cloud.log.last, 'family Οικογένεια');
      expect(find.textContaining('Οικογένεια', findRichText: true), findsWidgets);

      // οι παλιές κινήσεις ακολουθούν, των άλλων μένουν
      final db = app.db!, a = db.transactions[0], b = db.transactions[1];
      a['person'] = 'Τασως';
      b['person'] = 'Μαρία';
      await rename('Τασως', 'Μαρια');
      expect(find.textContaining('υπάρχει ήδη'), findsOneWidget);
      expect(cloud.log.last, 'family Οικογένεια');
      await rename('Τασως', 'Τάσος');
      expect(cloud.log.last, 'rename Τασως Τάσος Τάσος');
      expect((a['person'], b['person'], app.myPerson), ('Τάσος', 'Μαρία', 'Τάσος'));
      expect(app.persons, isNot(contains('Τασως')));
      // ένα όνομα που ορίστηκε χωριστά για τις κινήσεις μένει
      final p = app.savedPersons.first;
      db.settings['memberPersons'] = {...db.settings['memberPersons'] as Map, 'u2': p};
      app.changed();
      await t.pumpAndSettle();
      await rename('Μαρία', 'Μαίρη');
      expect(cloud.log.last, 'rename Μαρία Μαίρη $p');
      expect(app.memberPersons, {'u1': 'Τάσος', 'u2': p});
      await t.pumpAndSettle();
      await shot(t, '$n-name-2');
      expect(t.takeException(), isNull);
    });
  }

  for (final (n, size) in [('mobile', const Size(400, 1000)), ('desktop', const Size(1280, 860))]) {
    testWidgets('$n: συγχρονισμός', (t) async {
      final (app, cloud) = await open(t, size, signedIn: true);
      await cloud.createFamily('Η οικογένειά μας', 'Μπαμπάς');
      final sync = app.sync = Sync(app, cloud);
      addTearDown(sync.dispose);
      app.refresh();
      Future<void> settle() async { for (var i = 0; i < 4; i++) { await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 120))); await t.pump(const Duration(milliseconds: 400)); } }
      Future<void> go() async { sync.run(); await settle(); }
      Future<void> tap(Finder f) async { await t.ensureVisible(f); await t.pump(); await t.tap(f); await settle(); }
      await t.pumpAndSettle();

      // ρωτάει πριν φύγει οτιδήποτε
      await tap(find.text('Έναρξη σε αυτή τη συσκευή'));
      expect(find.text('Ανέβασμα στην ομάδα'), findsOneWidget);
      if (shots != null) await expectLater(find.byType(HomeFlowApp), matchesGoldenFile('$shots/$n-4.png'));
      await tap(find.text('Ακύρωση'));
      expect(cloud.sent, isEmpty);
      await tap(find.text('Έναρξη σε αυτή τη συσκευή'));
      await tap(find.text('Ανέβασμα'));
      await go();
      expect(cloud.sent, isNotEmpty);
      expect(find.textContaining('Όλα είναι ενημερωμένα'), findsOneWidget);
      if (shots != null) await expectLater(find.byType(HomeFlowApp), matchesGoldenFile('$shots/$n-5.png'));

      // με ανοιχτό παράθυρο τα δεδομένα δεν αλλάζουν από κάτω
      bool has() => app.db!.transactions.any((t) => t['id'] == 'new1');
      await tap(find.text('Διακοπή σε αυτή τη συσκευή'));
      final x = {...cloud.rows.firstWhere((r) => r.key.startsWith('transactions/')).data! as Map, 'id': 'new1'};
      cloud.rows.add((key: 'transactions/new1', data: x, deleted: false, rev: cloud.rows.length + 1));
      await go();
      expect(has(), isFalse);
      await tap(find.text('Ακύρωση'));
      await go();
      expect(has(), isTrue);
      await settle();

      // νέα από άλλο μέλος: στην Αρχική, και στη λίστα με όνομα
      const y = {'type': 'expense', 'amount': 45, 'categoryId': 'x_super', 'date': '2026-12-28', 'note': 'λαϊκή', 'planned': false};
      final at = DateTime.now();
      cloud.acts = [
        Activity(id: 1, key: 'transactions/z0', kind: 'add', userId: 'u1', user: 'Μπαμπάς', at: at.subtract(const Duration(days: 1)), after: {...y, 'amount': 20}),
        Activity(id: 2, key: 'transactions/g_r1_2027-01', kind: 'add', userId: 'u1', user: 'Μπαμπάς', at: at, after: {...y, 'planned': true}, auto: true),
        Activity(id: 3, key: 'transactions/z1', kind: 'add', userId: 'u2', user: 'Μαρία', at: at, after: y),
        Activity(id: 4, key: 'transactions/z1', kind: 'edit', userId: 'u2', user: 'Μαρία', at: at, before: y, after: {...y, 'amount': 54}),
        Activity(id: 5, key: 'cars/c1/services/s9', kind: 'add', userId: 'u2', user: 'Μαρία', at: at, after: const {'work': 'Λάδια', 'cost': 80, 'date': '2026-12-28'}),
      ];
      await go();
      expect(sync.news, hasLength(3));
      app.go('home');
      await settle();
      expect(find.text('3 νέα από την ομάδα'), findsOneWidget);
      expect(find.widgetWithText(SnackBar, 'Δείτε το'), findsOneWidget);
      if (size.width > 900) expect(t.getTopLeft(find.textContaining('νέα στα οικονομικά')).dx, greaterThan(size.width / 2));
      if (shots != null) await expectLater(find.byType(HomeFlowApp), matchesGoldenFile('$shots/$n-6b.png'));
      await t.pump(const Duration(seconds: 9)); // το μήνυμα φεύγει μόνο του
      await settle();
      expect(find.byType(SnackBar), findsNothing);
      await settle();
      if (shots != null) await expectLater(find.byType(HomeFlowApp), matchesGoldenFile('$shots/$n-6.png'));
      await tap(find.text('Δείτε τα'));
      expect(find.textContaining('από 45,00'), findsOneWidget);
      expect(find.textContaining('  νέο'), findsNWidgets(3));
      if (shots != null) await expectLater(find.byType(HomeFlowApp), matchesGoldenFile('$shots/$n-7.png'));
      await tap(find.widgetWithText(ChoiceChip, 'Μαρία'));
      expect(find.textContaining('Εσείς:'), findsNothing);
      app.go('home');
      await settle();
      expect(find.textContaining('από την ομάδα'), findsNothing);
      app.go('settings', tab: 'family');
      await settle();
      if (shots != null) await expectLater(find.byType(HomeFlowApp), matchesGoldenFile('$shots/$n-8.png'));
      // και από το μενού, όποτε θέλει
      if (size.width < 900) await tap(find.text('Περισσότερα'));
      await tap(size.width < 900 ? find.text('Δραστηριότητα').last : find.text('Δραστηριότητα').first);
      expect(app.page, 'activity');
      expect(find.textContaining('από 45,00'), findsOneWidget);
      await tap(find.widgetWithText(FilterChip, 'Αυτοκίνητα'));
      expect(sync.newsOn('cars'), isFalse);
      app.go('settings', tab: 'family');
      await settle();

      await tap(find.text('Διακοπή σε αυτή τη συσκευή'));
      await tap(find.widgetWithText(FilledButton, 'Διακοπή'));
      expect(sync.on, isFalse);
      expect(app.shownPages, isNot(contains(activityPage)));
      expect(find.text('Έναρξη σε αυτή τη συσκευή'), findsOneWidget);
      expect(has(), isTrue);
      expect(t.takeException(), isNull);
    });
  }

  for (final (n, size) in [('mobile', const Size(400, 1000)), ('desktop', const Size(1280, 860))]) {
    testWidgets('$n: ο admin ανοίγει ενοίκιο, φόρο και αυτοκίνητο, και το μέλος τα βλέπει χωρίς να τα αλλάζει', (t) async {
      final (app, cloud) = await open(t, size, signedIn: true);
      await cloud.createFamily('Η οικογένειά μας', 'Μπαμπάς');
      await t.pumpAndSettle();
      Future<void> tap(Finder f) async { await t.ensureVisible(f); await t.pump(); await t.tap(f); await t.pumpAndSettle(); }
      final db = app.db!;
      await tap(find.byTooltip('Επιλογές για Μαρία'));
      await tap(find.text('Τι βλέπει…'));
      await shot(t, '$n-view-0');
      for (final (group, item) in [('Ενοίκια', 'Ενοικιαστής Α'), ('Εφορία', 'ΕΝΦΙΑ 2026'), ('Αυτοκίνητα', 'Αυτοκίνητο Α')]) {
        await tap(find.descendant(of: find.byType(AlertDialog), matching: find.textContaining(group)).first);
        await tap(find.ancestor(of: find.textContaining(item), matching: find.byType(CheckboxListTile)).first);
      }
      await shot(t, '$n-view-1');
      await tap(find.text('Αποθήκευση'));
      expect(cloud.log.last, 'view Μαρία cars/c1+taxes/tx1+tenants/ten_a Μαρία');
      expect(find.textContaining('Ενοίκια (Ενοικιαστής Α · Ακίνητο 1)'), findsOneWidget);

      // η συσκευή του μέλους
      db.tenants.removeWhere((x) => x['id'] != 'ten_a');
      db.taxes.removeWhere((x) => x['id'] != 'tx1');
      db.cars.removeWhere((x) => x['id'] != 'c1');
      db.recurring.removeRange(1, db.recurring.length);
      for (final x in [db.tenants.single, db.taxes.single, db.cars.single, db.recurring.single]) { x['limited'] = true; }
      for (final x in [...db.taxes.single['installments'] as List, ...db.cars.single['services'] as List, ...db.cars.single['km'] as List]) { (x as Map)['limited'] = true; }
      db.transactions..clear()..addAll([
        {'id': 'p1', 'type': 'income', 'amount': 200, 'date': '2026-12-03', 'categoryId': 'x_rent', 'tenantId': 'ten_a', 'limited': true},
        {'id': 'k1', 'type': 'income', 'amount': 20, 'date': '2026-12-04', 'categoryId': 'x_pension'},
      ]);
      expect(db.generateRecurring(), 0);
      expect(db.sum(db.txIn(2026, 12, type: 'income')), 20); // το ενοίκιο δεν είναι δικό του έσοδο
      expect(db.yearAgg(2026).mInc[11], 20);
      app.go('rent');
      await t.pumpAndSettle();
      expect(find.textContaining('λείπουν 300,00'), findsOneWidget);
      for (final x in ['Νέος ενοικιαστής', 'Για τη δήλωση', 'Αποχώρηση']) { expect(find.textContaining(x, findRichText: true), findsNothing); }
      await shot(t, '$n-view-2');
      app.openTenant('ten_a');
      await t.pumpAndSettle();
      expect(find.textContaining('Στοιχεία', findRichText: true), findsNothing);
      await tap(find.byType(ActionChip).first); // πληρωμή που πέρασε άλλος
      expect(find.text('Αλλαγή πληρωμής ενοικίου'), findsNothing);
      await t.pump(const Duration(seconds: 10));
      await t.pumpAndSettle();
      app.go('home');
      await t.pumpAndSettle();
      app.go('rent');
      await t.pumpAndSettle();
      await tap(find.ancestor(of: find.textContaining('Πληρωμή', findRichText: true), matching: find.byType(FilledButton)).first);
      expect(find.text('Πληρωμή ενοικίου'), findsWidgets);
      expect(find.text('Από ποιον λογαριασμό'), findsNothing);
      await shot(t, '$n-view-3');
      await tap(find.textContaining('Αποθήκευση').last);
      expect(db.tenantMonthStatus(db.tenants.single, '2026-12').cls, 'ok');
      expect(db.transactions.last.containsKey('accountId'), isFalse);

      app.go('tax');
      await t.pumpAndSettle();
      expect(find.byTooltip('Αλλαγή'), findsNothing);
      await shot(t, '$n-view-4');
      app.go('cars');
      app.openCar('c1');
      await t.pumpAndSettle();
      expect(find.textContaining('✎', findRichText: true), findsNothing);
      await shot(t, '$n-view-5');
      app.go('recurring');
      await t.pumpAndSettle();
      expect(find.textContaining('Αλλαγή', findRichText: true), findsNothing);
      expect(t.takeException(), isNull);
    });
  }

  for (final (n, size) in [('mobile', const Size(400, 1000)), ('desktop', const Size(1280, 860))]) {
    testWidgets('$n: ο admin διαλέγει λογαριασμούς για ένα μέλος, και τα λεφτά που του βάζει γράφουν το όνομά του', (t) async {
      final (app, cloud) = await open(t, size, signedIn: true);
      await cloud.createFamily('Η οικογένειά μας', 'Μπαμπάς');
      await t.pumpAndSettle();
      Future<void> tap(Finder f) async { await t.ensureVisible(f); await t.pump(); await t.tap(f); await t.pumpAndSettle(); }
      final a = app.db!.openAccounts.firstWhere((x) => x['currency'] == 'EUR'), label = app.db!.accLabel(a);
      await tap(find.byTooltip('Επιλογές για Μαρία'));
      await tap(find.text('Τι βλέπει…'));
      await tap(find.textContaining('Λογαριασμοί').last);
      await tap(find.widgetWithText(CheckboxListTile, label));
      await shot(t, '$n-acc-1');
      await tap(find.text('Αποθήκευση'));
      expect(cloud.log.last, 'view Μαρία ${a['id']} Μαρία');
      expect(find.textContaining('και από: Λογαριασμοί ($label)'), findsOneWidget);
      await shot(t, '$n-acc-2');

      openAccMove(app.navKey.currentContext!, app, a, 'in');
      await t.pumpAndSettle();
      expect(find.text('Για ποιον είναι τα λεφτά'), findsOneWidget);
      expect(t.widget<HfChip>(find.widgetWithText(HfChip, 'Μαρία')).sel, isTrue);
      await t.enterText(find.descendant(of: find.byType(AmountField), matching: find.byType(TextField)), '50');
      await shot(t, '$n-acc-3');
      await tap(find.textContaining('Αποθήκευση').last);
      expect((a['moves'] as List).last, containsPair('person', 'Μαρία'));

      // η συσκευή του μέλους: ούτε υπόλοιπα ούτε σύνολα
      final id = '${a['id']}';
      app.db!.transactions.removeWhere((x) => x['accountId'] != id);
      app.db!.accounts..clear()..add({'id': id, 'bank': 'Τράπεζα', 'name': 'Χαρτζιλίκι', 'currency': 'EUR', 'kind': 'current', 'limited': true,
          'moves': <dynamic>[{'id': 'm1', 'date': '2026-12-20', 'amount': 50, 'kind': 'in', 'created': '2026-12-20', 'person': 'Μαρία', 'text': 'Μεταφορά'}]});
      app.db!.transactions..clear()..add({'id': 'k1', 'type': 'expense', 'amount': 12, 'date': '2026-12-21', 'categoryId': 'x_super', 'accountId': id, 'person': 'Μαρία'});
      app.go('money');
      await t.pumpAndSettle();
      expect(find.textContaining('Σύνολο'), findsNothing);
      expect(find.textContaining('38,00'), findsOneWidget);
      await shot(t, '$n-acc-4');
      await tap(find.textContaining('Χαρτζιλίκι'));
      expect(find.textContaining('Δεν είναι το υπόλοιπο'), findsOneWidget);
      expect(find.textContaining('Νέο υπόλοιπο'), findsNothing);
      await shot(t, '$n-acc-5');
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('χωρίς λογαριασμό: τίποτα για συγχρονισμό, μόνο τα ονόματα για το «Ποιος»', (t) async {
    await open(t, const Size(400, 1000), cloud: false);
    expect(find.text('Συγχρονισμός'), findsNothing);
    expect(find.widgetWithText(TextField, 'Νέο όνομα'), findsOneWidget); // μόνο τα ονόματα για το «Ποιος»
  });

  testWidgets('πρόσωπα: ένα ένα χωρίς κόμματα, και «Ποιος» μόνο για τον διαχειριστή', (t) async {
    final (app, fake) = await open(t, const Size(400, 1000), cloud: false);
    Future<void> tap(Finder f) async { await Scrollable.ensureVisible(t.element(f), alignment: 0.5); await t.pump(); await t.tap(f); await t.pumpAndSettle(); }
    app.savePersons(['Νίκος']);
    app.go('settings', tab: 'general');
    await t.pumpAndSettle();
    expect(find.textContaining('Πρόσωπα'), findsNothing);
    app.go('settings', tab: 'family');
    await t.pumpAndSettle();
    await t.scrollUntilVisible(find.widgetWithText(TextField, 'Νέο όνομα'), 200, scrollable: find.byType(Scrollable).first);
    await t.enterText(find.widgetWithText(TextField, 'Νέο όνομα'), 'Ελένη');
    await tap(find.text('Προσθήκη'));
    await shot(t, 'persons-settings');
    expect(app.savedPersons, ['Νίκος', 'Ελένη']);
    await tap(find.byTooltip('Αφαίρεση: Νίκος'));
    expect(app.savedPersons, ['Ελένη']);
    app.hooks!.openTx('expense');
    await t.pumpAndSettle();
    expect(find.descendant(of: find.byType(TxForm), matching: find.textContaining('Ποιος')), findsOneWidget); // χωρίς λογαριασμούς διαλέγει όποιος την έχει
    app.navKey.currentState!.pop();
    await t.pumpAndSettle();

    // μέλος που δεν είναι διαχειριστής: στο όνομά του, χωρίς επιλογή
    fake.on = true;
    fake.members = [const Member(userId: 'u2', name: 'Μπαμπάς', admin: true, seesAll: true), Member(userId: fake.userId!, name: 'Μαρία', admin: false, seesAll: true)];
    app.cloud = fake;
    expect((app.picksPerson, app.myPerson), (false, 'Μαρία'));
    app.hooks!.openTx('expense');
    await t.pumpAndSettle();
    expect(find.descendant(of: find.byType(TxForm), matching: find.textContaining('Ποιος')), findsNothing);
    expect(t.widget<TxForm>(find.byType(TxForm)).draft.person, 'Μαρία');
    expect(t.takeException(), isNull);
  });

  testWidgets('ξέχασα τον κωδικό: κωδικός στο email, νέος κωδικός πρόσβασης, είσοδος', (t) async {
    final (_, cloud) = await open(t, const Size(400, 1000));
    await t.pumpAndSettle();
    Future<void> tap(String s) async { await t.ensureVisible(find.text(s)); await t.tap(find.text(s)); await t.pump(); await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50))); await t.pumpAndSettle(); }
    Future<void> type(String l, String s) => t.enterText(find.widgetWithText(TextField, l), s);
    await type('Email ή username', 'nikos');
    await tap('Ξέχασα τον κωδικό');
    await tap('Στείλτε μου κωδικό'); // με username δεν γίνεται
    expect(find.text('Γράψτε σωστά το email σας.'), findsOneWidget);
    await type('Email', 'admin@example.com');
    await shot(t, 'forgot-1');
    await tap('Στείλτε μου κωδικό');
    expect(cloud.log, ['code admin@example.com false']);
    await tap('Αλλαγή και είσοδος');
    expect(find.text('Γράψτε τα 6 ψηφία από το email.'), findsOneWidget);
    await type('Κωδικός από το email', '00 0000');
    await type('Νέος κωδικός πρόσβασης', 'eykolos');
    await tap('Αλλαγή και είσοδος');
    expect(find.textContaining('τουλάχιστον 12'), findsOneWidget);
    await type('Νέος κωδικός πρόσβασης', 'Neos-1234567');
    await type('Επανάληψη κωδικού', 'Neos-1234567');
    await tap('Αλλαγή και είσοδος');
    expect(find.textContaining('δεν είναι σωστός ή έχει λήξει'), findsOneWidget);
    await shot(t, 'forgot-2');
    // νέος κωδικός στο email, το νωρίτερο σε ένα λεπτό
    await tap('Άλλος κωδικός: σε ένα λεπτό');
    expect(cloud.log, hasLength(1));
    await t.pump(const Duration(seconds: 61));
    await tap('Στείλτε μου άλλον κωδικό');
    expect(cloud.log, hasLength(2));
    await type('Κωδικός από το email', '123456');
    await tap('Αλλαγή και είσοδος');
    expect(cloud.log.last, 'use admin@example.com Neos-1234567 false');
    expect(find.byType(LoginScreen), findsNothing);
    await t.pump(const Duration(seconds: 61));
    expect(t.takeException(), isNull);
  });

  testWidgets('επιβεβαίωση email: στην εγγραφή, και αργότερα από τη σύνδεση', (t) async {
    final (_, cloud) = await open(t, const Size(400, 1000));
    await t.pumpAndSettle();
    cloud.confirms = true;
    Future<void> tap(String s) async { await t.ensureVisible(find.text(s)); await t.tap(find.text(s)); await t.pump(); await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50))); await t.pumpAndSettle(); }
    Future<void> type(String l, String s) => t.enterText(find.widgetWithText(TextField, l), s);
    await tap('Εγγραφή');
    await type('Email', 'admin@example.com');
    await type('Username', 'maria');
    await type('Κωδικός', 'Dokimi-12345');
    await type('Επανάληψη κωδικού', 'Dokimi-12345');
    await tap('Δημιουργία λογαριασμού');
    expect(find.text('Επιβεβαίωση email'), findsOneWidget);
    await shot(t, 'confirm');
    await tap('Πίσω στη σύνδεση');
    await type('Κωδικός', 'Dokimi-12345');
    await tap('Είσοδος');
    await type('Κωδικός από το email', '123456');
    await tap('Επιβεβαίωση');
    expect(cloud.log, ['signUp admin@example.com', 'signIn admin@example.com', 'use admin@example.com Dokimi-12345 true']);
    expect(find.byType(LoginScreen), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('σύνδεση στο άνοιγμα, αποσύνδεση, και άνοιγμα χωρίς ίντερνετ', (t) async {
    final (app, fake) = await open(t, const Size(400, 1000), pin: {'hash': 'x'});
    await t.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget); // πρώτα σύνδεση, μετά PIN
    expect(find.byType(LockScreen), findsNothing);
    await t.enterText(find.widgetWithText(TextField, 'Email ή username'), 'admin@example.com');
    await t.enterText(find.widgetWithText(TextField, 'Κωδικός'), 'Dokimi-12345');
    await t.tap(find.text('Να με θυμάσαι'));
    await t.pumpAndSettle();
    await t.tap(find.text('Είσοδος'));
    await t.pump();
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await t.pumpAndSettle();
    expect(fake.log, ['signIn admin@example.com']);
    expect(fake.remember, isFalse);
    expect(find.byType(LoginScreen), findsNothing);
    expect(find.byType(LockScreen), findsOneWidget);
    app.db!.settings.remove('pin');
    app.locked = false;
    app.refresh();
    await t.pumpAndSettle();
    expect((app.page, find.byType(Shell).evaluate().length), ('settings', 1));

    // το προφίλ πάνω δεξιά: ρυθμίσεις και αποσύνδεση
    app.go('home');
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Το προφίλ μου'));
    await t.pumpAndSettle();
    await shot(t, 'mobile-profile');
    await t.tap(find.text('Ρυθμίσεις').last);
    await t.pumpAndSettle();
    expect(app.page, 'settings');
    t.view.physicalSize = const Size(2560, 1720);
    app.go('money');
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Το προφίλ μου'));
    await t.pumpAndSettle();
    await shot(t, 'desktop-profile');
    await t.tap(find.text('Αποσύνδεση'));
    await t.pump();
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await t.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.byType(Shell), findsNothing);
    expect(app.db, isNull); // κλείνουν, και μένουν στη συσκευή
    expect(app.storage.hasDeviceData, isTrue);

    // χωρίς ίντερνετ, με σύνδεση που θυμάται η συσκευή
    app.storage.setCfg('cloudSession', '{"user": {"id": "u1"}}');
    await t.runAsync(app.follow);
    await t.pumpAndSettle();
    expect(find.byType(LoginScreen), findsNothing);
    expect(app.db!.transactions, isNotEmpty);
    expect(t.takeException(), isNull);
  });

  for (final (n, size) in [('mobile', const Size(400, 1000)), ('desktop', const Size(1280, 860))]) {
    testWidgets('$n: χωρίς λογαριασμό η εφαρμογή δουλεύει, και η σύνδεση φαίνεται και είναι προαιρετική', (t) async {
      final (app, _) = await open(t, size, cloud: false, owner: null);
      await t.pumpAndSettle();
      final had = app.db!.transactions.length;
      Future<void> settle() async { await t.pump(const Duration(milliseconds: 500)); await t.runAsync(app.follow); await t.pumpAndSettle(); }
      expect((app.familyOn, app.cloud), (false, null));
      expect(find.byType(Shell), findsOneWidget);
      await shot(t, '$n-no-account');
      // Ρυθμίσεις → Μέλη
      await t.tap(find.text('Σύνδεση ή εγγραφή'));
      await settle();
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(app.sync!.on, isFalse); // δεν ξεκινάει συγχρονισμό
      expect(File('${app.storage.configDir}/config.json').readAsStringSync(), contains('"family": true')); // μένει και μετά από επανεκκίνηση
      await shot(t, '$n-login-optional');
      await t.ensureVisible(find.text('Συνέχεια χωρίς λογαριασμό'));
      await t.tap(find.text('Συνέχεια χωρίς λογαριασμό'));
      await settle();
      expect((app.familyOn, app.cloud, app.sync), (false, null, null));
      expect(find.byType(LoginScreen), findsNothing);
      expect(app.db!.transactions.length, had);
      // προφίλ πάνω δεξιά
      await t.tap(find.byTooltip('Το προφίλ μου'));
      await t.pumpAndSettle();
      expect(find.text('Αποσύνδεση'), findsNothing);
      await shot(t, '$n-no-account-menu');
      await t.tap(find.text('Σύνδεση ή εγγραφή').last);
      await settle();
      expect(find.byType(LoginScreen), findsOneWidget);
      // στοιχεία που ανήκουν σε λογαριασμό δεν ανοίγουν χωρίς αυτόν
      app.storage.owner = 'u1';
      app.cloud!.notifyListeners();
      app.withoutAccount();
      await settle();
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(app.db, isNull);
      app.storage.owner = null;
      app.withoutAccount();
      await settle();
      // το κλείσιμο της σύνδεσης περνάει και από αληθινό isolate
      for (var i = 0; i < 5; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await t.pump(const Duration(seconds: 1));
      }
      expect(t.takeException(), isNull);
    });
  }
}
