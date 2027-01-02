// Συγχρονισμός (lib/app/sync.dart) με ψεύτικη βάση στη μνήμη: μαζί, χωρίς ίντερνετ, δικαιώματα, ασφάλειες
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:homeflow/app/cloud.dart';
import 'package:homeflow/app/state.dart';
import 'package:homeflow/app/sync.dart';
import 'package:homeflow/core/format.dart';
import 'package:homeflow/data/activity.dart';
import 'package:homeflow/data/changes.dart';
import 'package:homeflow/data/db.dart';
import 'package:homeflow/data/model.dart';
import 'package:homeflow/data/storage.dart';
import 'package:homeflow/data/tx.dart';

/// Η βάση: κρατάει την τελευταία αλλαγή, με αύξοντα rev. Οι αληθινοί κανόνες δοκιμάζονται στο supabase/tests.
class Server {
  final rows = <String, CloudRecord>{};
  int rev = 0;
  final forbidden = <String>{};
  final history = <Activity>[];
  void put(String key, Object? data, [String user = '', bool import = false]) {
    final r = rows[key], was = r == null || r.deleted ? null : r.data;
    if (!import) {
      history.add(Activity(id: history.length + 1, key: key, kind: was == null ? 'add' : data == null ? 'remove' : 'edit', userId: user, user: user, at: DateTime(2026, 12, 15),
          before: was is Map ? was.cast() : null, after: data is Map ? data.cast() : null));
    }
    rows[key] = (key: key, data: data ?? r?.data, deleted: data == null, rev: ++rev);
  }
  int get alive => rows.values.where((r) => !r.deleted).length;
}

class FakeCloud extends Cloud {
  FakeCloud(super.storage, this.server, this.user, {this.admin = true}) : super(url: 'http://127.0.0.1:9', key: 'x') { familyId = 'h'; }
  final Server server;
  final String user;
  final bool admin;
  bool online = true, member = true, seesAll = true;
  int pushes = 0;
  /// Τρέχει μία φορά αφού η βάση δεχτεί τις αλλαγές
  void Function()? afterPush;
  bool _sees(String key) => admin || seesAll || key.startsWith('categories/') || key.startsWith('settings/');
  void _net() { if (!online) throw const SocketException('χωρίς ίντερνετ'); }
  @override
  bool get signedIn => true;
  @override
  String? get userId => user;
  @override
  Future<void> restore() async {}
  @override
  Future<void> load() async {
    _net();
    familyId = member ? 'h' : null;
    members = [if (member) Member(userId: user, name: user, admin: admin, seesAll: seesAll)];
  }
  @override
  Future<List<CloudRecord>> pull(String family, int after) async {
    _net();
    return [for (final r in server.rows.values) if (r.rev > after && _sees(r.key)) r]..sort((a, b) => a.rev - b.rev);
  }
  @override
  Future<List<String>> hidden(String family, List<String> keys) async { _net(); return [for (final k in keys) if (!_sees(k)) k]; }
  @override
  Future<List<Activity>> activity(String family, {int? after, int? before, String? user, int limit = 50}) async {
    _net();
    final l = [for (final a in server.history) if (a.id > (after ?? 0) && a.id < (before ?? 1 << 40) && (user == null || a.userId == user)) a];
    return (after != null ? l : l.reversed.toList()).take(limit).toList();
  }
  @override
  Future<List<Refused>> push(String family, List<Map<String, dynamic>> changes, {bool import = false}) async {
    _net();
    pushes++;
    final bad = <Refused>[];
    for (final c in changes) {
      final k = '${c['key']}', d = c['data'], r = server.rows[k];
      if (r != null && c['new'] == true && k.startsWith('transactions/g_') && (d as Map)['planned'] == true) { bad.add((key: k, why: 'kept')); continue; }
      if (server.forbidden.contains(k) && !admin) { bad.add((key: k, why: 'forbidden')); continue; }
      server.put(k, jsonDecode(jsonEncode(d)), user, import);
    }
    final f = afterPush;
    afterPush = null;
    f?.call();
    return bad;
  }
}

class Device {
  Device(this.app, this.cloud, this.sync);
  final AppState app;
  final FakeCloud cloud;
  final Sync sync;
  Db get db => app.db!;
  Iterable<J> get plain => db.transactions.where((t) => !strOf(t['id']).startsWith('g_'));
  Future<String> add(num amount) async {
    final t = db.saveTx(TxDraft(type: 'expense')..amountStr = '$amount'..categoryId = strOf(db.activeCats('expense').first['id'])..date = '2026-12-10');
    await app.persist();
    return strOf(t.rec['id']);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Server server;
  final open = <Device>[];
  final dirs = <Directory>[];
  setUp(() { clock = () => DateTime(2026, 12, 15, 10); server = Server(); });
  tearDown(() {
    clock = DateTime.now;
    for (final d in open) { d.sync.dispose(); d.app.dispose(); d.cloud.dispose(); }
    open.clear();
    for (final d in dirs) { d.deleteSync(recursive: true); }
    dirs.clear();
  });

  /// [demo]: με τα δεδομένα των δοκιμών, αλλιώς καινούργιο αρχείο. [root]: η ίδια συσκευή που ξανανοίγει.
  Future<Device> device(String user, {bool demo = false, bool admin = true, String? root}) async {
    if (root == null) { final d = Directory.systemTemp.createTempSync('nk-sync-'); dirs.add(d); root = d.path; }
    final st = Storage.at(root), app = AppState(st);
    if (demo) { File(st.dataFile)..parent.createSync(recursive: true)..writeAsStringSync(File('test/parity/fixture.json').readAsStringSync()); }
    await app.init(timers: false);
    if (app.db == null) await app.startFresh();
    final cloud = FakeCloud(st, server, user, admin: admin);
    await cloud.load();
    final d = Device(app, cloud, app.sync = Sync(app, cloud));
    await d.sync.start(timers: false);
    open.add(d);
    return d;
  }

  void same(Device a, Device b) => expect(changesBetween(recordsOf(a.db.data), recordsOf(b.db.data)).map((c) => '$c'), isEmpty);

  /// Ο μπαμπάς έχει ανεβάσει, η μαμά έχει μπει
  Future<(Device, Device)> family() async {
    final a = await device('dad', demo: true);
    await a.sync.startUpload();
    final b = await device('mum', admin: false);
    await b.sync.startFrom(await b.sync.look());
    return (a, b);
  }

  test('χωρίς έναρξη δεν φεύγει τίποτα', () async {
    final a = await device('dad', demo: true);
    await a.add(5);
    await a.sync.run();
    expect(a.sync.status, SyncStatus.off);
    expect(server.rows, isEmpty);
  });

  test('πρώτο ανέβασμα, δεύτερη συσκευή, και μετά καμία περιττή αποστολή', () async {
    final (a, b) = await family();
    expect(a.sync.status, SyncStatus.ok);
    expect(b.sync.status, SyncStatus.ok);
    same(a, b);
    expect(server.rows.keys.where((k) => k.contains('pin')), isEmpty);
    expect(b.cloud.pushes, 0);
    final n = a.cloud.pushes, r = server.rev;
    await a.sync.run();
    a.db.generateRecurring();
    b.db.generateRecurring();
    await b.sync.run();
    await a.sync.run();
    expect((a.cloud.pushes, server.rev), (n, r));
    // και το αρχείο που γράφτηκε ανοίγει ίδιο
    final b2 = await device('mum', admin: false, root: dirs.last.path);
    expect(b2.sync.status, SyncStatus.ok);
    expect(b2.cloud.pushes, 0);
    same(a, b2);
  });

  test('προσθήκη, αλλαγή και διαγραφή περνούν στην άλλη συσκευή, οι προσωπικές ρυθμίσεις όχι', () async {
    final (a, b) = await family();
    final id = await b.add(12.5);
    b.db.settings['theme'] = 'dark';
    await b.sync.run();
    await a.sync.run();
    final t = a.db.transactions.firstWhere((t) => t['id'] == id);
    expect(t['amount'], 12.5);
    expect(a.db.settings['theme'], isNot('dark'));
    t['amount'] = 20;
    await a.sync.run();
    await b.sync.run();
    expect(b.db.transactions.firstWhere((t) => t['id'] == id)['amount'], 20);
    final x = b.db.deleteTx(id)!;
    await b.sync.run();
    await a.sync.run();
    expect(a.db.transactions.any((t) => t['id'] == id), isFalse);
    b.db.undoDelete(x); // η αναίρεση μετά από συγχρονισμό δουλεύει ακόμα
    await b.sync.run();
    await a.sync.run();
    expect(a.db.transactions.any((t) => t['id'] == id), isTrue);
    same(a, b);
  });

  test('χωρίς ίντερνετ: συνεχίζουν και οι δύο, και μετά έχουν και οι δύο όλα', () async {
    final (a, b) = await family();
    a.cloud.online = b.cloud.online = false;
    final x = await a.add(1), y = await b.add(2);
    await a.sync.run();
    await b.sync.run();
    expect(a.sync.status, SyncStatus.offline);
    expect(a.sync.waiting, 1);
    // κλείνει και ξανανοίγει χωρίς ίντερνετ
    a.cloud.online = b.cloud.online = true;
    final a2 = await device('dad', root: dirs.first.path);
    await b.sync.run();
    await a2.sync.run();
    for (final d in [a2, b]) { expect(d.db.transactions.map((t) => t['id']), containsAll([x, y])); }
    same(a2, b);
  });

  test('ίδια κίνηση, δύο αλλαγές: μένει η τελευταία που έφτασε', () async {
    final (a, b) = await family();
    final id = await a.add(1);
    await a.sync.run();
    await b.sync.run();
    J t(Device d) => d.db.transactions.firstWhere((t) => t['id'] == id);
    t(a)['amount'] = 10;
    t(b)['amount'] = 30;
    await a.sync.run();
    await b.sync.run();
    await a.sync.run();
    expect((t(a)['amount'], t(b)['amount']), (30, 30));
  });

  test('πάγια του νέου μήνα: μία φορά, και δεν σβήνουν το «Έγινε»', () async {
    final (a, b) = await family();
    clock = () => DateTime(2027, 1, 5);
    final n = a.db.transactions.length;
    final added = a.db.generateRecurring();
    expect(added, greaterThan(0));
    final paid = a.db.transactions.last..['planned'] = false;
    await a.sync.run();
    b.db.generateRecurring();
    await b.sync.run();
    await a.sync.run();
    expect(a.db.transactions.length, n + added);
    expect(b.db.transactions.length, n + added);
    expect(b.db.transactions.firstWhere((t) => t['id'] == paid['id'])['planned'], false);
    // πληρωμένη χωρίς ίντερνετ, ενώ η άλλη συσκευή την έχει ήδη στείλει προγραμματισμένη
    clock = () => DateTime(2027, 2, 5);
    a.db.generateRecurring();
    b.db.generateRecurring();
    final p2 = b.db.transactions.last..['planned'] = false;
    await a.sync.run();
    await b.sync.run();
    await a.sync.run();
    expect(a.db.transactions.firstWhere((t) => t['id'] == p2['id'])['planned'], false);
    same(a, b);
  });

  test('σβησμένη κίνηση πάγιου δεν ξαναφτιάχνεται από συσκευή που έμεινε πίσω', () async {
    final (a, b) = await family();
    clock = () => DateTime(2027, 1, 5);
    a.db.generateRecurring();
    final id = strOf(a.db.transactions.last['id']);
    a.db.deleteTx(id);
    await a.sync.run();
    b.db.generateRecurring();
    await b.sync.run();
    await a.sync.run();
    expect(b.db.transactions.any((t) => t['id'] == id), isFalse);
    expect(b.db.generateRecurring(), 0);
    same(a, b);
  });

  test('αλλαγή σε κάτι που πέρασε άλλος: γυρίζει πίσω μόνο αυτή', () async {
    final (a, b) = await family();
    final id = strOf(a.plain.first['id']), was = a.plain.first['amount'];
    server.forbidden.add('transactions/$id');
    b.db.transactions.firstWhere((t) => t['id'] == id)['amount'] = 9999;
    final mine = await b.add(3);
    await b.sync.run();
    expect(b.db.transactions.firstWhere((t) => t['id'] == id)['amount'], was);
    expect(b.db.transactions.any((t) => t['id'] == mine), isTrue);
    expect(b.sync.status, SyncStatus.ok);
  });

  test('εγγραφή χωρίς όλα τα πεδία δεν φαίνεται σαν αλλαγή που περιμένει', () async {
    final (a, b) = await family();
    a.db.recurring.add({'id': 'r9', 'type': 'expense', 'amount': 5, 'categoryId': 'x_super', 'from': '2027-05'});
    await a.sync.run();
    expect(a.sync.waiting, 0);
    await b.sync.run();
    b.db.recurring.firstWhere((r) => r['id'] == 'r9')['amount'] = 6;
    await b.sync.run();
    await a.sync.run();
    expect(a.db.recurring.firstWhere((r) => r['id'] == 'r9')['amount'], 6);
  });

  test('νέα για τον admin: μόνο των άλλων, μένουν μέχρι να τα δει, και κλειστή ενότητα δεν ειδοποιεί', () async {
    final (a, b) = await family();
    expect(a.sync.news, isEmpty); // το πρώτο ανέβασμα δεν είναι νέο
    await a.add(1);
    await a.sync.run();
    await b.add(12.5);
    b.db.saveNote(null, 'Ραντεβού', '2026-12-20', '');
    await b.sync.run();
    await a.sync.run();
    await a.sync.run();
    expect(a.sync.news.map((x) => x.section), unorderedEquals(['notes', 'transactions']));
    expect(b.sync.news, isEmpty);
    a.sync.setNewsOn('transactions', false);
    expect(a.sync.news.map((x) => x.section), ['notes']);
    a.sync.setNewsOn('transactions', true);
    final a2 = await device('dad', root: dirs.first.path); // ξανανοίγει: τα αδιάβαστα είναι ακόμα εκεί
    expect(a2.sync.news, hasLength(2));
    a2.sync.newsSeen();
    await a2.sync.run();
    expect(a2.sync.news, isEmpty);
    final a3 = await device('dad', root: dirs.first.path);
    expect(a3.sync.news, isEmpty);
  });

  test('αλλαγή την ώρα που στέλνεται δεν χάνεται', () async {
    final (a, b) = await family();
    final id = await a.add(1);
    a.cloud.afterPush = () => a.db.transactions.firstWhere((t) => t['id'] == id)['amount'] = 2;
    await a.sync.run();
    await b.sync.run();
    expect(b.db.transactions.firstWhere((t) => t['id'] == id)['amount'], 2);
  });

  test('ο admin αλλάζει τι βλέπει το μέλος: τα υπόλοιπα φεύγουν από τη συσκευή του, δεν σβήνονται', () async {
    final (a, b) = await family();
    final n = server.alive;
    b.cloud.seesAll = false;
    await b.sync.run();
    expect(b.db.transactions, isEmpty);
    expect(b.db.categories, isNotEmpty);
    expect(server.alive, n);
    b.cloud.seesAll = true;
    await b.sync.run();
    same(a, b);
    expect(server.alive, n);
  });

  test('πολλές διαγραφές μαζί περιμένουν απάντηση', () async {
    final (a, b) = await family();
    final n = server.alive;
    b.db.data['transactions'] = <J>[];
    b.db.data['categories'] = <J>[];
    await b.sync.run();
    expect(b.sync.status, SyncStatus.manyDeletes);
    expect(server.alive, n);
    await b.sync.undoDeletes();
    expect(b.sync.status, SyncStatus.ok);
    same(a, b);
    b.db.data['transactions'] = <J>[];
    b.db.data['categories'] = <J>[];
    await b.sync.run();
    await b.sync.confirmDeletes();
    expect(server.alive, lessThan(n));
  });

  test('άλλα δεδομένα στη συσκευή ή αφαίρεση από την οικογένεια: σταματάει, δεν πειράζει τη βάση', () async {
    final (a, b) = await family();
    final r = server.rev;
    await b.app.replaceData(normalize(defaultData()), 'άλλο αρχείο');
    expect(b.sync.on, isFalse);
    await b.sync.run();
    a.cloud.member = false;
    await a.sync.run();
    expect(a.sync.on, isFalse);
    expect(a.db.transactions, isNotEmpty);
    expect(server.rev, r);
  });

  /// Όπως ανοίγει αληθινά: με σύνδεση
  Future<void> signIn(Device d) async { d.app.cloud = d.cloud; await d.app.follow(); for (var i = 0; i < 20; i++) { await Future<void>.delayed(const Duration(milliseconds: 5)); } }

  test('νέο μέλος σε άδεια συσκευή: κατεβαίνουν μόνα τους όσα του επιτρέπονται', () async {
    final a = await device('dad', demo: true);
    final b = await device('mum', admin: false);
    await signIn(b);
    expect((b.sync.on, b.sync.startsAlone), (false, true)); // ο διαχειριστής δεν έχει ανεβάσει ακόμα
    await a.sync.startUpload();
    final alive = server.alive, rev = server.rev;
    await b.sync.run();
    expect((b.sync.on, b.sync.status, b.sync.hasBefore), (true, SyncStatus.ok, false));
    same(a, b);
    expect((server.alive, server.rev), (alive, rev)); // δεν ανέβασε τίποτα

    // τον σταμάτησε: δεν ξαναρχίζει μόνος του
    b.sync.stop();
    await b.app.startFresh();
    await b.sync.run();
    expect((b.sync.on, b.sync.startsAlone), (false, false));

    // βλέπει μόνο τα δικά του
    final c = await device('kid', admin: false);
    c.cloud.seesAll = false;
    await c.cloud.load();
    await signIn(c);
    expect((c.sync.on, c.db.transactions.length), (true, 0));
  });

  test('δεν ξεκινάει μόνος του αν η συσκευή έχει στοιχεία του μέλους, ούτε για τον διαχειριστή', () async {
    final a = await device('dad', demo: true);
    await signIn(a);
    expect((a.sync.on, server.alive), (false, 0));
    final b = await device('mum', admin: false);
    await signIn(b);
    final id = await b.add(77);
    await a.sync.startUpload();
    await b.sync.run();
    expect((b.sync.on, b.plain.single['id'], server.rows.containsKey('transactions/$id')), (false, id, false));
    final a2 = await device('dad');
    await signIn(a2);
    expect(a2.sync.on, isFalse);
  });

  test('διακοπή και επαναφορά όσων είχε πριν η συσκευή', () async {
    final a = await device('dad', demo: true);
    await a.sync.startUpload();
    final b = await device('mum', admin: false);
    final id = await b.add(77);
    await b.sync.startFrom(await b.sync.look());
    expect(b.db.transactions.any((t) => t['id'] == id), isFalse);
    expect(server.rows.keys, isNot(contains('transactions/$id')));
    expect(b.sync.hasBefore, isTrue);
    expect(await b.sync.stopAndRestore(), isNull);
    expect(b.plain.map((t) => t['id']), [id]);
    expect(b.sync.on, isFalse);
  });

  test('το ανέβασμα που κόπηκε στη μέση συνεχίζει', () async {
    final a = await device('dad', demo: true);
    a.cloud.afterPush = () => a.cloud.online = false;
    await a.sync.startUpload();
    expect(a.sync.status, SyncStatus.offline);
    a.cloud.online = true;
    final a2 = await device('dad', root: dirs.first.path);
    expect(a2.sync.status, SyncStatus.ok);
    expect(server.alive, recordsOf(a2.db.data).length);
  });

  test('ξεκίνημα από την αρχή: αδειάζει μόνο αυτή η συσκευή, η οικογένεια δεν χάνει τίποτα', () async {
    final a = await device('admin', demo: true);
    await a.sync.startUpload();
    final alive = server.alive, rev = server.rev;
    expect(alive, greaterThan(0));
    a.cloud.online = false;
    final id = await a.add(7); // δεν πρόλαβε να σταλεί
    a.cloud.online = true;
    expect(await a.app.resetAll(), isNull);
    expect(a.sync.on, isFalse);
    await a.sync.run();
    await a.app.startFresh();
    await a.sync.run();
    expect((server.alive, server.rev), (alive, rev));
    expect(a.app.storage.listResets().single.file.readAsStringSync(), contains(id));
    await a.sync.startFrom(await a.sync.look());
    expect(a.db.transactions, isNotEmpty);
    expect(server.alive, alive);
  });
}
