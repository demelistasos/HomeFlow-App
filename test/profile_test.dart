// Δύο λογαριασμοί στην ίδια συσκευή: ο καθένας ανοίγει μόνο τα δικά του, και κανείς δεν χάνει τίποτα
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:homeflow/app/cloud.dart';
import 'package:homeflow/app/state.dart';
import 'package:homeflow/app/sync.dart';
import 'package:homeflow/data/storage.dart';
import 'package:homeflow/main.dart';
import 'package:homeflow/ui/pages/login_screen.dart';
import 'package:homeflow/ui/shell.dart';

class FakeCloud extends Cloud {
  FakeCloud(super.storage) : super(url: 'http://127.0.0.1:9', key: 'x');
  String? user;
  @override
  String? get userId => user;
  @override
  bool get signedIn => user != null;
  @override
  Future<void> restore() async {}
  @override
  Future<void> load() async {}
  String? deleteError;
  @override
  Future<String?> deleteAccount(String password, {String code = ''}) async => deleteError;
  @override
  Future<String?> signOut() async { become(null); return null; }

  /// [role]: admin, member, none (χωρίς οικογένεια), null (δεν έχει έρθει ακόμα)
  void become(String? u, [String? role]) {
    user = u;
    loaded = role != null;
    familyId = role == 'admin' || role == 'member' ? 'h' : null;
    members = familyId == null ? [] : [Member(userId: u!, name: u, admin: role == 'admin', seesAll: true)];
    notifyListeners();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late AppState app;
  late FakeCloud cloud;
  final fixture = File('test/parity/fixture.json').readAsStringSync();
  String device() => File('${dir.path}/data/$dataFileName').readAsStringSync();

  Future<void> start({bool data = true, String? sync}) async {
    dir = Directory.systemTemp.createTempSync('nk-profile-');
    final st = Storage.at(dir.path);
    if (data) File('${dir.path}/data/$dataFileName')..createSync(recursive: true)..writeAsStringSync(fixture);
    if (sync != null) File('${dir.path}/sync.json').writeAsStringSync(jsonEncode({'family': 'h', 'user': sync, 'full': true, 'cursor': 0, 'mirror': {}, 'dead': []}));
    app = AppState(st);
    cloud = FakeCloud(st);
    app.cloud = cloud;
    await app.init(timers: false);
  }
  Future<void> settle() async { await app.follow(); await app.storage.openProfile(app.storage.profile); await Future<void>.delayed(const Duration(milliseconds: 30)); }
  tearDown(() async { await settle(); app.sync?.dispose(); app.dispose(); cloud.dispose(); dir.deleteSync(recursive: true); });
  Future<void> be(String? u, [String? role]) async { cloud.become(u, role); await app.follow(); }

  test('διαγραφή λογαριασμού: του μέλους φεύγει ο φάκελος, της συσκευής μένουν εκτός αν ζητηθεί', () async {
    await start();
    await be('dad', 'admin');
    await be(null);
    await be('kid', 'member');
    await app.persist();
    final kids = Directory('${dir.path}/profiles/kid');
    cloud.deleteError = 'Δεν υπάρχει σύνδεση';
    expect(await app.deleteAccount('x', wipe: true), 'Δεν υπάρχει σύνδεση');
    expect((kids.existsSync(), app.db != null, cloud.signedIn), (true, true, true)); // δεν έγινε: δεν σβήνεται τίποτα
    cloud.deleteError = null;
    final was = device();
    expect(await app.deleteAccount('x', wipe: true), isNull);
    expect((kids.existsSync(), app.db, cloud.signedIn), (false, null, false));
    expect((device(), app.storage.owner), (was, 'dad')); // του άλλου ανέγγιχτα

    await be('dad', 'none');
    final n = app.db!.transactions.length;
    expect(await app.deleteAccount('x'), isNull);
    expect((app.db, app.storage.owner, app.storage.hasDeviceData), (null, null, true));
    // ο επόμενος ερωτάται, και τα ξαναβρίσκει
    await be('dad2', 'none');
    expect(app.asksWhose, isTrue);
    await app.claimDevice(true);
    expect(app.db!.transactions.length, n);
    expect(await app.deleteAccount('x', wipe: true), isNull);
    expect(app.storage.hasDeviceData, isFalse);
    expect(app.storage.listBackups(), isEmpty);
  });

  test('το μέλος δεν βλέπει τίποτα από όσα έχει η συσκευή, και ο διαχειριστής τα ξαναβρίσκει', () async {
    await start();
    expect(app.db, isNull); // χωρίς σύνδεση δεν φορτώνεται τίποτα
    await be('kid'); // πριν μάθουμε αν είναι διαχειριστής
    expect((app.db, app.opened, app.asksWhose), (null, false, false));
    await be('kid', 'member');
    expect((app.opened, app.db!.transactions.length, app.db!.accounts.length), (true, 0, 0));
    expect(app.savedPersons, isNot(contains('Πατέρας')));
    app.db!.transactions.add({'id': 'kid1', 'type': 'expense', 'amount': 3, 'date': '2026-12-10', 'categoryId': app.db!.categories.first['id']});
    app.changed();
    expect(app.backup, isNull);

    // αμέσως μετά ο διαχειριστής: η αποθήκευση που περίμενε δεν πέφτει στα δικά του
    await be(null);
    expect(app.db, isNull);
    await be('dad', 'admin');
    final n = (jsonDecode(fixture)['transactions'] as List).length;
    expect(app.db!.transactions.length, greaterThanOrEqualTo(n));
    expect(app.db!.transactions.any((t) => t['id'] == 'kid1'), isFalse);
    expect(app.storage.owner, 'dad');
    app.changed();

    await be('kid', 'member');
    expect(app.db!.transactions.single['id'], 'kid1');
    expect(device(), isNot(contains('kid1')));

    // νέο άνοιγμα χωρίς ίντερνετ, ακόμα και κατευθείαν από τον έναν στον άλλον
    await be('dad');
    expect(app.db!.accounts, isNotEmpty);
    await be('mum');
    expect(app.db!.accounts, isEmpty);
  });

  test('λογαριασμός χωρίς οικογένεια: ρωτάει', () async {
    await start();
    await be('new', 'none');
    expect((app.asksWhose, app.db), (true, null));
    await app.claimDevice(false);
    expect((app.opened, app.db!.accounts.length, app.storage.owner), (true, 0, null));
    await be('dad', 'none');
    await app.claimDevice(true);
    expect((app.opened, app.db!.accounts.isNotEmpty, app.storage.owner), (true, true, 'dad'));
  });

  test('άδεια συσκευή, και συσκευή που συγχρονιζόταν ήδη', () async {
    await start(data: false);
    await be('kid', 'member');
    expect((app.opened, app.storage.profile, app.storage.owner), (true, null, 'kid'));
    await settle();
    dir.deleteSync(recursive: true);
    cloud.dispose();
    app.dispose();
    await start(sync: 'mum');
    await be('dad', 'admin');
    expect(app.db!.accounts, isEmpty); // ανήκουν στη μαμά, όπως έλεγε ο συγχρονισμός
    await be('mum', 'member');
    expect(app.db!.accounts, isNotEmpty);
  });

  test('ο συγχρονισμός του ενός δεν συνεχίζει με τον άλλον', () async {
    await start(sync: 'dad');
    await be('dad', 'admin');
    app.sync = Sync(app, cloud);
    await app.sync!.start(timers: false);
    expect(app.sync!.on, isTrue);
    await be('kid', 'member');
    expect(app.sync!.on, isFalse);
    expect(File('${dir.path}/sync.json').existsSync(), isTrue);
    await be('dad', 'admin');
    expect(app.sync!.on, isTrue);
  });

  test('οι λογαριασμοί δεν κλείνουν από άλλον, για να μην ανοίξουν τα στοιχεία χωρίς κωδικό', () async {
    await start();
    await be('dad', 'admin');
    await be(null);
    app.withoutAccount();
    expect((app.cloud != null, app.familyOn), (true, true));
    await be('kid', 'member');
    app.withoutAccount();
    expect(app.cloud, isNotNull);
  });

  testWidgets('οθόνες: ερώτηση, και κανένα παράθυρο του προηγούμενου', (t) async {
    t.view.physicalSize = const Size(400, 900) * 2;
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.runAsync(start);
    await t.pumpWidget(HomeFlowApp(app: app));
    await t.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
    await t.runAsync(() => be('dad', 'none'));
    await t.pumpAndSettle();
    expect(find.text('Αυτή η συσκευή έχει ήδη στοιχεία. Είναι δικά σας;'), findsOneWidget);
    expect(find.byType(Shell), findsNothing);
    await t.runAsync(() => app.claimDevice(true));
    await t.pumpAndSettle();
    expect(find.byType(Shell), findsOneWidget);
    app.hooks!.openTx('expense');
    await t.pumpAndSettle();
    expect(app.navKey.currentState!.canPop(), isTrue);
    await t.runAsync(() => be('kid', 'member'));
    await t.pumpAndSettle();
    expect(app.navKey.currentState!.canPop(), isFalse);
    expect(app.db!.transactions, isEmpty);
    expect(t.takeException(), isNull);
  });
}
