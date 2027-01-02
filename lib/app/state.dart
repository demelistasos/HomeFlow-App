// HomeFlow · Η κατάσταση της εφαρμογής: δεδομένα, σελίδα, αποθήκευση, κλείδωμα
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/format.dart';
import '../core/pin.dart' as pin;
import '../data/db.dart';
import '../data/model.dart';
import '../data/reminders.dart';
import '../data/storage.dart';
import '../data/tx.dart';
import '../data/persons.dart';
import 'cloud.dart';
import 'notify.dart';
import 'profile.dart';
import 'sync.dart';
import 'updater.dart';

enum SaveState { ok, saving, error }

/// Οι σελίδες, με τη σειρά της πλαϊνής μπάρας, και σε ποια φάση έρχονται
class PageInfo {
  const PageInfo(this.key, this.label, this.icon, this.phase);
  final String key, label;
  final IconData icon;
  final int phase;
}

const pages = [
  PageInfo('home', 'Αρχική', Icons.home_rounded, 1),
  PageInfo('list', 'Κινήσεις', Icons.receipt_long_rounded, 2),
  PageInfo('rent', 'Ενοίκια', Icons.key_rounded, 3),
  PageInfo('money', 'Λογαριασμοί', Icons.account_balance_wallet_rounded, 4),
  PageInfo('recurring', 'Πάγια', Icons.repeat_rounded, 2),
  PageInfo('tax', 'Εφορία', Icons.account_balance_rounded, 3),
  PageInfo('people', 'Οφειλές', Icons.handshake_rounded, 3),
  PageInfo('cars', 'Αυτοκίνητα', Icons.directions_car_rounded, 3),
  PageInfo('field', 'Χωράφι', Icons.grass_rounded, 3),
  PageInfo('year', 'Έτος', Icons.calendar_month_rounded, 4),
  PageInfo('history', 'Ιστορικό', Icons.show_chart_rounded, 4),
  PageInfo('settings', 'Ρυθμίσεις', Icons.tune_rounded, 1),
];
/// Μπαίνει στο μενού μόνο όσο η συσκευή συγχρονίζεται με την ομάδα
const activityPage = PageInfo('activity', 'Δραστηριότητα', Icons.manage_history_rounded, 1);

/// Παράθυρα που ανοίγει η οθόνη (φόρμα κίνησης, υπενθύμιση, αναζήτηση)
abstract class UiHooks {
  void openTx(String type, {String? id, TxDraft? preset});
  void openNote([String? id]);
  void openSearch();
  /// Παράθυρα των Φάσεων 3 και 4 (forms3.dart, forms4.dart): tax-pay, tenant-edit, car-service, pol-pay, acc-edit …
  void openP3(String action, Map<String, dynamic> args);
  /// «Ο μήνας έκλεισε» (Φάση 4)
  void checkMonthClose();
}

class AppState extends ChangeNotifier {
  AppState(this.storage);
  final Storage storage;
  final messenger = GlobalKey<ScaffoldMessengerState>();
  /// Αλλάζει όταν ανοίγουν άλλα στοιχεία: μαζί φεύγει κάθε παράθυρο που έδειχνε τα προηγούμενα
  GlobalKey<NavigatorState> navKey = GlobalKey<NavigatorState>();
  UiHooks? hooks;
  /// Λογαριασμός και ομάδα (null: δεν έχει ενεργοποιηθεί σε αυτή την έκδοση)
  Cloud? get cloud => _cloud;
  Cloud? _cloud;
  set cloud(Cloud? c) { _cloud?.removeListener(follow); _cloud = c?..addListener(follow); follow(); }
  Sync? sync;
  final listFilter = ListFilter();

  Db? db;
  String? loadError;
  bool ready = false;

  String page = 'home';
  final tabs = <String, String>{};
  // καρτέλες μέσα στις σελίδες (ενοικιαστής, πρόσωπο, αυτοκίνητο) και χρονιές
  String? tenantId, personId, carId, powerId;
  int declYear = now.year, taxYear = now.year, yearView = now.year;
  int year = now.year, month = now.month;

  SaveState saveState = SaveState.ok;
  BackupState? backup;

  final _timers = <Timer>[];
  @override
  void dispose() {
    for (final t in _timers) { t.cancel(); }
    _cloud?.removeListener(follow);
    super.dispose();
  }

  // ---------- εκκίνηση ----------
  Future<void> init({bool timers = true}) async {
    await _follow();
    ready = true;
    follow(); // ό,τι άλλαξε στο μεταξύ
    notifyListeners();
    if (!timers) return;
    scheduleNotices();
    // Κάθε ώρα: αν άλλαξε ο μήνας, να εμφανιστούν τα νέα πάγια
    _timers.add(Timer.periodic(const Duration(hours: 1), (_) { if (db != null && db!.generateRecurring() > 0) { persist(); notifyListeners(); } }));
    _timers.add(Timer.periodic(const Duration(seconds: 30), (_) => autoLockCheck()));
    // Νέα έκδοση: λίγο μετά το άνοιγμα και κάθε 4 ώρες (μόνο στην κανονική εφαρμογή, όχι στις δοκιμές)
    if (updatesEnabled) {
      _afterUpdate();
      _timers.add(Timer(const Duration(seconds: 4), checkUpdates));
      _timers.add(Timer.periodic(const Duration(hours: 4), (_) => checkUpdates()));
    }
    // Κλείσιμο μήνα: λίγο μετά το άνοιγμα, και κάθε ώρα (αν άλλαξε ο μήνας)
    _timers.add(Timer(const Duration(seconds: 2), () => hooks?.checkMonthClose()));
    _timers.add(Timer.periodic(const Duration(hours: 1), (_) => hooks?.checkMonthClose()));
  }

  // ---------- ποιανού τα στοιχεία είναι ανοιχτά ----------
  /// Ο λογαριασμός που έχει ανοιχτά τα στοιχεία του ('' χωρίς λογαριασμούς, null: κανένας)
  String? _openFor;
  Future<void>? _following;
  /// Ανοιχτά τα στοιχεία του συνδεδεμένου, και κανενός άλλου
  bool get opened => _openFor != null && _openFor == (_cloud == null ? '' : _cloud!.sessionUser);
  /// Συσκευή με στοιχεία που δεν ξέρουμε σε ποιον ανήκουν
  bool get asksWhose => !opened && _cloud?.sessionUser != null && whoseData(storage, _cloud!, _cloud!.sessionUser!) == Whose.ask;

  /// Κάθε φορά που αλλάζει κάτι στη σύνδεση. Ένα ένα, ώστε να μην μπλεχτούν δύο αλλαγές.
  Future<void> follow() => !ready ? Future.value() : _queueFollow();
  Future<void> _queueFollow([Whose? answer]) {
    final before = _following;
    late final Future<void> job;
    Future<void> go() async {
      if (before != null) await before;
      try { await _follow(answer); } catch (e) { debugPrint('profile: $e'); }
    }
    job = go().whenComplete(() { if (identical(_following, job)) _following = null; });
    return _following = job;
  }

  Future<void> _follow([Whose? answer]) async {
    final c = _cloud, me = c == null ? '' : c.sessionUser;
    if (me != null && me == _openFor) return;
    final w = me == null ? null : c == null ? Whose.device : answer ?? whoseData(storage, c, me);
    if (me == null || w == Whose.unknown || w == Whose.ask) {
      if (_openFor != null || db != null) await _close();
      notifyListeners();
      return;
    }
    if (w == Whose.device && c != null) storage.owner = me;
    final profile = w == Whose.device ? null : me;
    if (db != null && storage.profile == profile && _openFor == '') { _openFor = me; notifyListeners(); return; } // μόλις άνοιξαν οι λογαριασμοί
    if (_openFor != null || db != null) await _close();
    await storage.openProfile(profile);
    _load();
    _openFor = me;
    if (db != null && db!.generateRecurring() > 0) { final saved = persist(); if (!ready) await saved; }
    backup = storage.backupStatus();
    locked = pinCfg != null;
    // μπαίνει πρώτη φορά σε συσκευή άλλου: κατευθείαν σε άδεια, δικά του στοιχεία
    if (db == null && loadError == null && profile != null && storage.listResets().isEmpty) {
      final saved = startFresh();
      if (!ready) await saved;
      if (storage.hasDeviceData) toast('Όσα είχε ήδη αυτή η συσκευή ανήκουν σε άλλον και δεν φαίνονται εδώ.');
    }
    notifyListeners();
    scheduleNotices();
    sync?.reopen();
  }

  /// Η απάντηση στο «είναι δικά σας όσα έχει η συσκευή;»
  Future<void> claimDevice(bool mine) => _queueFollow(mine ? Whose.device : Whose.own);

  Future<void> _close() async {
    sync?.close();
    _openFor = null;
    db = null; // από εδώ και πέρα καμία αποθήκευση δεν γράφει τα προηγούμενα
    navKey = GlobalKey<NavigatorState>();
    messenger.currentState?.clearSnackBars();
    Notifier.instance.clear();
    _blank();
    notifyListeners();
    await storage.openProfile(storage.profile); // να γραφτούν όσα περιμένουν
  }

  /// Οι οθόνες όπως στο πρώτο άνοιγμα
  void _blank() {
    loadError = null;
    locked = false;
    page = 'home';
    tabs.clear();
    tenantId = personId = carId = powerId = null;
    year = declYear = taxYear = yearView = now.year;
    month = now.month;
    listFilter..clear()..year = now.year;
  }

  void _load() {
    final res = storage.load();
    db = res.data != null && validData(res.data) ? Db(normalize(res.data!)) : null;
    loadError = db == null && res.data != null ? 'Το αρχείο δεδομένων δεν είναι σωστό αρχείο NIKOnomy.' : res.error;
  }

  // ---------- αποθήκευση ----------
  Future<void> persist() async {
    final d = db;
    if (d == null) return;
    d.data['savedAt'] = DateTime.now().toUtc().toIso8601String();
    final text = jsonEncode(d.data);
    saveState = SaveState.saving;
    notifyListeners();
    try {
      await storage.save(text);
      saveState = SaveState.ok;
    } catch (e) {
      saveState = SaveState.error;
      debugPrint('save: $e');
      // στο κινητό δεν υπάρχει πλαϊνή μπάρα: το πρόβλημα πρέπει να φανεί εδώ
      toast('⚠ Η αλλαγή ΔΕΝ αποθηκεύτηκε. Ελέγξτε αν υπάρχει ελεύθερος χώρος και ξαναδοκιμάστε.');
    }
    backup = storage.backupStatus();
    notifyListeners();
    scheduleNotices();
    sync?.poke();
  }

  /// Ειδοποιήσεις στο κινητό για τις επόμενες μέρες
  void scheduleNotices() { if (db != null) Notifier.instance.schedule(db!, enabled: db!.settings['notify'] != false); }

  void changed() { persist(); notifyListeners(); }

  // ---------- νέα έκδοση ----------
  /// Μόνο στην κανονική εφαρμογή (release), στα Windows και στο Android (όχι όταν δίνεται από το Google Play ή με σύνδεσμο)
  static bool get updatesEnabled => const bool.fromEnvironment('dart.vm.product') && channel == '' && (Platform.isWindows || Platform.isAndroid);
  UpdateLog get updLog => UpdateLog('${storage.configDir}${Platform.pathSeparator}ενημερώσεις.log');
  Release? update;
  /// Νεότερη έκδοση που δεν έχει αρχείο για το κινητό
  String? noApk;
  /// '' · checking · latest · available · downloading · progress · verifying · installing · restarting · error
  String updStatus = '';
  int updPct = 0;
  String? updError;
  bool updLater = false;
  bool _installing = false;

  Future<void> checkUpdates({bool manual = false}) async {
    if (_installing) return;
    updStatus = 'checking';
    if (manual) { updLater = false; notifyListeners(); }
    try {
      final r = await checkForUpdate();
      // στο κινητό η έκδοση χρησιμεύει μόνο αν έχει και APK
      noApk = Platform.isAndroid && r != null && r.apkUrl == null ? r.version : null;
      update = noApk != null ? null : r;
      updStatus = noApk != null ? 'noapk' : r == null ? 'latest' : 'available';
      if (update != null && r != null && storage.cfg('lastFound') != r.version) {
        storage.setCfg('lastFound', r.version);
        updLog('βρέθηκε νέα έκδοση ${r.version}${Platform.isWindows && !r.canAutoWindows ? ' (χωρίς αρχείο για Windows)' : ''}');
      }
    } catch (e) {
      if (update != null && !manual) {
        updStatus = 'available'; // η νέα έκδοση που βρέθηκε πριν ισχύει ακόμα
      } else {
        updStatus = 'error';
        updError = e is GitHubBusy || (e is HttpException && RegExp(r'HTTP (403|429)').hasMatch(e.message))
            ? 'Το GitHub δεν απάντησε τώρα. Ξαναδοκιμάστε σε λίγο.'
            : e is SocketException || e is HandshakeException
                ? 'Δεν έγινε έλεγχος: δεν υπάρχει σύνδεση στο ίντερνετ.'
                : 'Δεν έγινε έλεγχος. Ξαναδοκιμάστε σε λίγο.';
      }
    }
    notifyListeners();
  }

  /// «Ενημέρωση τώρα» (Windows). Αν πετύχει, η εφαρμογή κλείνει και ανοίγει η νέα έκδοση.
  Future<void> installUpdate() async {
    final r = update;
    if (r == null || _installing) return;
    if (dataInside(storage.dataDir, File(Platform.resolvedExecutable).parent.path)) {
      updError = 'Τα δεδομένα είναι μέσα στον φάκελο του προγράμματος. Αλλάξτε φάκελο δεδομένων από τις Ρυθμίσεις πριν από την ενημέρωση.';
      updStatus = 'error';
      notifyListeners();
      return;
    }
    _installing = true;
    await persist();
    storage.flushExtra();
    final err = await installUpdate0(r);
    if (err == null) {
      storage.setCfg('updatedFrom', appVersion);
      await Future<void>.delayed(const Duration(milliseconds: 600));
      exit(0);
    }
    _installing = false;
    updError = err;
    updStatus = 'error';
    notifyListeners();
  }

  Future<String?> installUpdate0(Release r) => downloadAndInstall(r, dataFile: storage.dataFile, backupDir: storage.backupDir, log: updLog, status: (st, [pct = 0]) {
        updStatus = st;
        updPct = pct;
        notifyListeners();
      });

  /// Μετά από ενημέρωση: μήνυμα, ημερολόγιο, συντομεύσεις, καθάρισμα
  void _afterUpdate() {
    if (storage.cfg('loggedVersion') != appVersion) {
      updLog('άνοιξε η έκδοση $appVersion από ${File(Platform.resolvedExecutable).parent.path}');
      storage.setCfg('loggedVersion', appVersion);
    }
    final from = storage.cfg('updatedFrom') as String?;
    if (from != null) {
      storage.setCfg('updatedFrom', null);
      Timer(const Duration(seconds: 2), () => toast(from != appVersion ? 'Το NIKOnomy ενημερώθηκε στην έκδοση $appVersion ✓' : 'Η ενημέρωση δεν ολοκληρώθηκε. Δείτε το ημερολόγιο ενημερώσεων στις Ρυθμίσεις.'));
    }
    if (Platform.isWindows) {
      Timer(const Duration(seconds: 15), () => cleanOldUpdates(updLog));
      if (storage.cfg('shortcutsVersion') != appVersion) {
        Timer(const Duration(seconds: 3), () async { await fixShortcuts(updLog); storage.setCfg('shortcutsVersion', appVersion); });
      }
    }
  }
  void refresh() => notifyListeners();

  // ---------- πρώτο άνοιγμα ----------
  /// Και τα καινούργια δεδομένα περνούν από το normalize: αλλιώς λείπουν κομμάτια (π.χ. χωράφι) μέχρι την επόμενη εκκίνηση.
  /// [hidden]: οι ενότητες που ο χρήστης είπε ότι δεν χρειάζεται (SectionsScreen). Ξαναφαίνονται από τις Ρυθμίσεις.
  Future<void> startFresh({Iterable<String> hidden = const []}) async {
    sync?.stop();
    if (db == null) storage.keepDamaged();
    final d = Db(normalize(defaultData()));
    if (hidden.isNotEmpty) d.settings['hiddenPages'] = [for (final k in optionalPages) if (hidden.contains(k)) k];
    db = d;
    await persist();
    page = 'home';
    notifyListeners();
  }

  /// Εκκαθάριση: η συσκευή αδειάζει και ξαναφαίνεται η πρώτη οθόνη. Πρώτα κρατιέται αντίγραφο, και χωρίς αυτό δεν σβήνεται τίποτα.
  /// Αφορά μόνο αυτή τη συσκευή: τα δεδομένα της ομάδας στη βάση δεν αλλάζουν. Επιστρέφει μήνυμα λάθους ή null.
  /// [everything]: χωρίς αντίγραφο, και σβήνονται οριστικά και τα παλιά αντίγραφα, τα συνημμένα και οι συνόψεις.
  Future<String?> resetAll({bool everything = false}) async {
    if (db == null) return null;
    if (!everything) {
      await persist();
      if (saveState != SaveState.ok) return 'Δεν άδειασε τίποτα, γιατί δεν μπόρεσε να κρατηθεί αντίγραφο.';
      try {
        storage.keepBeforeReset();
      } catch (e) {
        debugPrint('reset: $e');
        return 'Δεν άδειασε τίποτα, γιατί δεν μπόρεσε να κρατηθεί αντίγραφο.';
      }
    }
    sync?.stop(); // πριν αδειάσει κάτι, αλλιώς θα έμοιαζε με διαγραφή για όλη την ομάδα
    final old = db;
    db = null; // από εδώ και πέρα καμία αποθήκευση δεν ξαναγράφει τα παλιά
    try {
      await storage.removeData();
    } catch (e) {
      debugPrint('reset: $e');
      db = old;
      notifyListeners();
      return 'Δεν άδειασε, γιατί το αρχείο δεδομένων είναι ανοιχτό σε άλλο πρόγραμμα. Ξαναδοκιμάστε σε λίγο.';
    }
    final left = everything ? storage.removeKept() : 0;
    Notifier.instance.clear();
    _blank();
    backup = storage.backupStatus();
    notifyListeners();
    return left == 0 ? null : _notAll(left);
  }

  String _notAll(int n) => 'Τα στοιχεία σβήστηκαν, αλλά ${n == 1 ? '1 αρχείο έμεινε, γιατί είναι ανοιχτό' : '$n αρχεία έμειναν, γιατί είναι ανοιχτά'} σε άλλο πρόγραμμα: ${storage.dataDir}';

  /// Διαγραφή του λογαριασμού μου. Δεν αναιρείται. Επιστρέφει μήνυμα λάθους ή null.
  /// Όσα ανήκουν στη συσκευή μένουν, εκτός αν ζητηθεί [wipe]. Ο χωριστός φάκελος του λογαριασμού σβήνεται πάντα: δεν θα τον άνοιγε κανείς.
  Future<String?> deleteAccount(String password, {bool wipe = false}) async {
    final c = _cloud!, me = c.userId!, own = storage.profile;
    final err = await c.deleteAccount(password);
    if (err != null) return err;
    sync?.stop();
    if (own == null && storage.owner == me) storage.owner = null; // ο επόμενος λογαριασμός ερωτάται αν είναι δικά του
    await c.signOut();
    await follow(); // έκλεισαν τα στοιχεία και γράφτηκε ό,τι περίμενε
    try {
      if (own != null) {
        storage.removeProfile(own);
      } else if (wipe) {
        await storage.removeData();
        final left = storage.removeKept();
        if (left > 0) { toast(_notAll(left)); return null; }
      }
    } catch (e) {
      debugPrint('delete: $e');
      toast('Ο λογαριασμός διαγράφηκε, αλλά κάποια αρχεία έμειναν σε αυτή τη συσκευή: ${storage.dataDir}');
      return null;
    }
    toast('Ο λογαριασμός σας διαγράφηκε.');
    return null;
  }

  Future<void> loadDemo() async {
    final text = await rootBundle.loadString('assets/demo/demo-data.json');
    await replaceData(jsonDecode(text) as Map<String, dynamic>, 'δεδομένα δοκιμής');
  }

  /// Επιστρέφει μήνυμα λάθους ή null
  Future<String?> importBytes(List<int> bytes, String name) async {
    try {
      final d = jsonDecode(utf8.decode(bytes));
      if (!validData(d)) return 'Αυτό το αρχείο δεν είναι αρχείο NIKOnomy.';
      await replaceData((d as Map).cast<String, dynamic>(), name);
      return null;
    } catch (e) {
      return 'Το αρχείο δεν είναι έγκυρο: $e';
    }
  }

  /// Επαναφορά από ένα από τα αντίγραφα της ημέρας
  Future<String?> restoreFrom(File f) async {
    final open = pinCfg == null;
    final err = await importBytes(await f.readAsBytes(), f.uri.pathSegments.last);
    // Το αντίγραφο έχει PIN που δεν ζητήθηκε ακόμα
    if (err == null && open && pinCfg != null) lockNow();
    return err;
  }

  Future<void> replaceData(Map<String, dynamic> raw, String name) async {
    sync?.stop(note: true); // αλλιώς θα άλλαζαν τα δεδομένα όλης της ομάδας
    if (db != null) { storage.keepBeforeReplace(); } else { storage.keepDamaged(); }
    final d = Db(normalize(raw));
    d.generateRecurring();
    db = d;
    loadError = null;
    await persist();
    page = 'home';
    notifyListeners();
    toast('Φορτώθηκαν ${d.transactions.length} κινήσεις ($name).');
  }

  /// [other]: ο νέος φάκελος έχει άλλα δεδομένα
  void reloadFromDisk({bool other = false}) {
    if (other) sync?.stop(note: true);
    _load();
    db?.generateRecurring();
    backup = storage.backupStatus();
    notifyListeners();
  }

  // ---------- πλοήγηση ----------
  /// Σελίδες που μπορούν να κρυφτούν (Ρυθμίσεις → «Σελίδες που χρησιμοποιώ»), π.χ. Χωράφι, Ενοίκια.
  /// Κρύβεται μόνο η σελίδα· τα στοιχεία της μένουν και ξαναφαίνονται αν την ενεργοποιήσετε.
  static const optionalPages = ['rent', 'money', 'recurring', 'tax', 'people', 'cars', 'field', 'year', 'history'];
  List<String> get hiddenPages => [for (final x in (db?.settings['hiddenPages'] as List?) ?? const []) '$x'];
  bool pageOn(String k) => !hiddenPages.contains(k) || _opened(k);
  static const _pageOf = {'tenants': 'rent', 'people': 'people', 'taxes': 'tax', 'cars': 'cars', 'field': 'field', 'policies': 'recurring', 'recurring': 'recurring'};
  /// Μου άνοιξε ο admin κάτι από αυτή την ενότητα: φαίνεται και αν δεν την είχα διαλέξει
  bool _opened(String page) {
    final m = cloud?.me;
    return m != null && !m.full && (page == 'money' ? m.accounts.isNotEmpty : m.items.any((k) => _pageOf[k.split('/').first] == page));
  }
  /// Τι ζητάει η πρώτη οθόνη από έναν νέο χρήστη: ενότητα, σε ποιον χρειάζεται, αν είναι ανοιχτή από την αρχή.
  static const sections = [
    ('recurring', 'Λογαριασμοί που έρχονται κάθε μήνα, συνδρομές, ασφάλειες', true),
    ('money', 'Υπόλοιπα σε τράπεζες και μετρητά', true),
    ('year', 'Όλη η χρονιά σε έναν πίνακα, ανά κατηγορία', true),
    ('history', 'Σύγκριση με προηγούμενα χρόνια', true),
    ('tax', 'Φόροι και ΕΝΦΙΑ σε δόσεις', false),
    ('people', 'Ποιος σας χρωστάει και σε ποιον χρωστάτε', false),
    ('cars', 'Χιλιόμετρα, σέρβις και ΚΤΕΟ', false),
    ('rent', 'Για όσους νοικιάζουν ακίνητο σε άλλους', false),
    ('field', 'Ποτίσματα και πληρωμές', false),
  ];
  /// Όλες οι σελίδες με τη σειρά που διάλεξε ο χρήστης (Ρυθμίσεις → σύρσιμο)· οι Ρυθμίσεις πάντα τελευταίες.
  /// Στο κινητό οι 4 πρώτες μπαίνουν στην κάτω μπάρα.
  List<PageInfo> get orderedPages {
    final order = [for (final x in (db?.settings['pageOrder'] as List?) ?? const []) '$x'];
    final rest = [for (final p in pages) if (p.key != 'settings') p, if (sync?.on ?? false) activityPage];
    int pos(PageInfo p) { final i = order.indexOf(p.key); return i >= 0 ? i : p == activityPage ? 2000 : 1000 + pages.indexOf(p); }
    rest.sort((a, b) => pos(a).compareTo(pos(b)));
    return [...rest, pages.last];
  }
  List<PageInfo> get shownPages => [for (final p in orderedPages) if (pageOn(p.key)) p];
  void movePage(int from, int to) {
    final keys = [for (final p in orderedPages) if (p.key != 'settings') p.key];
    if (from < 0 || from >= keys.length) return;
    final k = keys.removeAt(from);
    keys.insert(to.clamp(0, keys.length), k);
    db!.settings['pageOrder'] = keys;
    changed();
  }
  void resetPageOrder() { db!.settings.remove('pageOrder'); changed(); }
  void setPageOn(String k, bool on) {
    final h = hiddenPages..remove(k);
    if (!on) h.add(k);
    db!.settings['hiddenPages'] = h;
    if (!on && page == k) page = 'home';
    changed();
  }

  void go(String p, {String? tab}) {
    if (p != page) { tenantId = null; personId = null; carId = null; }
    page = p;
    if (tab != null) tabs[p] = tab;
    notifyListeners();
  }
  void openTenant(String? id) { page = 'rent'; tenantId = id; notifyListeners(); }
  void openPerson(String? id) { page = 'people'; personId = id; notifyListeners(); }
  void openCar(String? id) { page = 'cars'; carId = id; notifyListeners(); }
  void setTab(String p, String k) { tabs[p] = k; notifyListeners(); }
  void setYearView(int y) { yearView = y; notifyListeners(); }
  void gotoYear(int y) { yearView = y; go('year'); }
  void monthPrev() { month--; if (month < 1) { month = 12; year--; } notifyListeners(); }
  void monthNext() { month++; if (month > 12) { month = 1; year++; } notifyListeners(); }
  void monthToday() { year = now.year; month = now.month; notifyListeners(); }

  // ---------- ομάδα ----------
  static const _familyKey = 'family';
  /// Αν έχει λογαριασμούς αυτή η συσκευή (σύνδεση στο άνοιγμα και «Μέλη»): με --dart-define=CLOUD=true,
  /// ή με 5 πατήματα στον αριθμό έκδοσης, που τους ανοίγουν και τους κλείνουν παντού.
  bool get familyOn => storage.cfg(_familyKey) as bool? ?? cloudEnabled;

  /// Ανοίγει ή κλείνει τους λογαριασμούς. Δεν ανεβάζει τίποτα: ο συγχρονισμός ξεκινάει μόνο από το κουμπί του.
  void switchFamily() {
    if (cloud == null) {
      storage.setCfg(_familyKey, true);
      final c = Cloud(storage);
      cloud = c;
      (sync = Sync(this, c)).start();
      toast('Οι λογαριασμοί άνοιξαν σε αυτή τη συσκευή.');
    } else if (storage.owner != null && storage.owner != cloud!.sessionUser) {
      // αλλιώς όποιος κρατάει τη συσκευή θα άνοιγε τα στοιχεία του χωρίς κωδικό
      toast('Για να κλείσουν, συνδεθείτε με τον λογαριασμό που έχει τα στοιχεία αυτής της συσκευής.');
    } else if ((sync?.on ?? false) && cloud!.hasSession) {
      toast('Διακόψτε πρώτα τον συγχρονισμό, από την καρτέλα «Μέλη».');
    } else {
      storage.setCfg(_familyKey, false);
      final c = cloud, s = sync;
      cloud = null;
      sync = null;
      // αφού φύγουν οι οθόνες που τα ακούνε
      WidgetsBinding.instance.addPostFrameCallback((_) { s?.dispose(); c?.dispose(); });
      toast('Οι λογαριασμοί έκλεισαν σε αυτή τη συσκευή.');
    }
    notifyListeners();
  }

  // ---------- πρόσωπα ----------
  /// Όσα έγραψε ο χρήστης στη λίστα (χωρίς τα μέλη με λογαριασμό)
  List<String> get savedPersons => [for (final p in (db?.settings['persons'] as List?) ?? const []) strOf(p)];
  /// Μέλος της ομάδας → το όνομά του στις κινήσεις
  Map<String, String> get memberPersons {
    final c = cloud;
    return c == null ? const {} : memberNames(c.people.names, savedPersons, {for (final e in ((db?.settings['memberPersons'] as Map?) ?? const {}).entries) '${e.key}': strOf(e.value)});
  }
  /// Μέλη που βλέπουν σε αυτόν τον λογαριασμό μόνο ό,τι τα αφορά, με το όνομα που έχουν στις κινήσεις
  List<String> limitedIn(String accountId) => !(cloud?.me?.admin ?? false) ? const [] : [for (final m in cloud!.members) if (!m.full && m.accounts.contains(accountId)) memberPersons[m.userId] ?? m.name];
  void savePersons(List<String> l) { db!.settings['persons'] = l; changed(); }
  /// Αλλαγή ονόματος μέλους. Οι παλιές του κινήσεις το ακολουθούν, εκτός αν στις κινήσεις λέγεται αλλιώς. Επιστρέφει μήνυμα λάθους ή null.
  Future<String?> renameMember(Member m, String name) async {
    final c = cloud!, s = sync;
    final mine = memberPersons[m.userId] ?? m.name;
    bool same(String a, String b) => normS(a) == normS(b);
    if ([for (final x in c.members) if (x.userId != m.userId) ...[x.name, memberPersons[x.userId] ?? '']].any((x) => same(x, name)) || savedPersons.any((p) => p != mine && same(p, name))) {
      return 'Το όνομα «$name» υπάρχει ήδη.';
    }
    if (s != null) {
      try {
        // οι κινήσεις αλλάζουν από αυτή τη συσκευή, άρα πρέπει να τις έχει όλες
        if (s.on) { await s.now(); } else if ((await s.look()).any((r) => !r.deleted)) { return 'Ξεκινήστε πρώτα τον συγχρονισμό σε αυτή τη συσκευή, για να αλλάξει το όνομα και στις κινήσεις.'; }
      } catch (e) { return cloudError(e); }
      if (s.on && s.status != SyncStatus.ok) return 'Δεν ολοκληρώθηκε ο συγχρονισμός. Ξαναδοκιμάστε σε λίγο.';
    }
    final names = memberPersons;
    final was = names[m.userId] ?? m.name;
    // αν το ίδιο όνομα το έχει και άλλο μέλος, δεν ξέρουμε ποιου είναι η κάθε παλιά κίνηση
    final follows = same(was, m.name), alone = names.values.where((x) => x == was).length == 1;
    final person = follows ? name : was;
    final err = await c.renameMember(m, name, person: person);
    if (err != null) return err;
    final d = db!;
    // γράφονται όλα, για να μη μαντέψει αλλιώς η εφαρμογή ποιος είναι ποιος μετά την αλλαγή
    d.settings['memberPersons'] = {...(d.settings['memberPersons'] as Map?) ?? const {}, ...names, m.userId: person};
    if (person != was && alone) {
      renamePerson(d.data, was, person);
      if (savedPersons.contains(was)) d.settings['persons'] = [for (final p in savedPersons) p == was ? person : p];
      d.settings['personWas'] = {...(d.settings['personWas'] as Map?) ?? const {}, was: person};
    }
    changed();
    return null;
  }
  /// Οι επιλογές στο «Ποιος» μιας κίνησης
  List<String> get persons => allPersons(memberPersons, savedPersons);
  /// Εγώ, όπως φαίνομαι στις κινήσεις ('' χωρίς λογαριασμό)
  String get myPerson => memberPersons[cloud?.people.me] ?? '';
  /// Στην ομάδα κάθε μέλος περνάει τα δικά του, και μόνο ο διαχειριστής διαλέγει «Ποιος». Χωρίς λογαριασμό διαλέγει όποιος την έχει.
  bool get picksPerson => myPerson.isEmpty || cloud!.people.admin;

  /// Το όνομα στον χαιρετισμό: ό,τι έγραψε ο χρήστης, αλλιώς το δικό μου, αλλιώς το πρώτο πρόσωπο
  String get callMe {
    if (db?.settings['callMe'] case final x?) return strOf(x);
    final who = myPerson.isNotEmpty ? myPerson.split(' ').first : savedPersons.firstOrNull ?? '';
    return who.replaceFirst(RegExp(r'ος$'), 'ο').replaceFirst(RegExp(r'ης$'), 'η').replaceFirst(RegExp(r'ας$'), 'α');
  }

  // ---------- μηνύματα ----------
  /// [wait]: να μη διώξει μήνυμα που φαίνεται τώρα (π.χ. μια «Αναίρεση»)
  /// [open]: κουμπί «Δείτε το». Στον υπολογιστή αυτά βγαίνουν στην κάτω δεξιά γωνία, για να μη διακόπτουν.
  void toast(String msg, {VoidCallback? undo, VoidCallback? open, bool wait = false}) {
    final m = messenger.currentState;
    if (m == null) return;
    if (!wait) m.hideCurrentSnackBar();
    final width = MediaQuery.sizeOf(m.context).width;
    m.showSnackBar(SnackBar(
      content: Text(msg),
      behavior: SnackBarBehavior.floating,
      margin: open != null && width >= 900 ? EdgeInsets.fromLTRB(width - 440, 0, 20, 20) : null,
      duration: Duration(seconds: open != null ? 8 : undo != null ? 6 : 3),
      persist: false, // αλλιώς όσα έχουν κουμπί δεν φεύγουν ποτέ μόνα τους
      action: undo != null ? SnackBarAction(label: 'Αναίρεση', onPressed: undo) : open != null ? SnackBarAction(label: 'Δείτε το', onPressed: open) : null,
    ));
  }

  void comingSoon(String what, int phase) => toast('$what: έρχεται στη Φάση $phase.');

  // ---------- εμφάνιση ----------
  String get themePref => strOf(db?.settings['theme']).isEmpty ? 'light' : strOf(db!.settings['theme']);
  void setTheme(String t) { db!.settings['theme'] = t; changed(); }
  /// Το μέγεθος γραμμάτων είναι ρύθμιση της συσκευής: στο κινητό ξεκινά «Κανονικά»,
  /// στον υπολογιστή μένει ό,τι ήταν στα δεδομένα (όπως στο παλιό, αρχικά «Μεγάλα»).
  static bool get _phone => Platform.isAndroid || Platform.isIOS;
  double get fontScale {
    if (_phone) {
      final v = numOf(storage.cfg('fontScale'));
      return v == 0 ? 1.0 : v.toDouble();
    }
    return numOf(db?.settings['fontScale']) == 0 ? 1.15 : numOf(db!.settings['fontScale']).toDouble();
  }

  void setFontScale(double v) {
    if (_phone) {
      storage.setCfg('fontScale', v);
      notifyListeners();
    } else {
      db!.settings['fontScale'] = v;
      changed();
    }
  }
  /// «Λιγότερη κίνηση» και «Λιγότερη διαφάνεια»: ρυθμίσεις της συσκευής, όχι των δεδομένων
  bool get reduceMotion => storage.cfg('reduceMotion') == true;
  bool get solidLook => storage.cfg('solidLook') == true;
  void setReduceMotion(bool v) { storage.setCfg('reduceMotion', v); notifyListeners(); }
  void setSolidLook(bool v) { storage.setCfg('solidLook', v); notifyListeners(); }
  bool get autoFit => db?.settings['autoFit'] != false;

  // ---------- PIN ----------
  bool locked = false;
  DateTime lastActivity = DateTime.now();
  Map<String, dynamic>? get pinCfg => (db?.settings['pin'] as Map?)?.cast<String, dynamic>();

  void activity() => lastActivity = DateTime.now();
  void lockNow() { if (pinCfg != null) { locked = true; notifyListeners(); } }
  void autoLockCheck() {
    final p = pinCfg;
    if (locked || p == null || p['autoLock'] != true) return;
    final mins = truthy(p['lockMin']) ? numOf(p['lockMin']) : 15;
    if (DateTime.now().difference(lastActivity).inSeconds > mins * 60) lockNow();
  }

  // Μετά από 8 λάθη, αναμονή 10 λεπτών. Μετράει ανά συσκευή και θυμάται και μετά το κλείσιμο της εφαρμογής.
  static const maxFails = 8;
  static const _failWait = Duration(minutes: 10);
  static const tooManyText = 'Πολλές λάθος προσπάθειες. Δοκιμάστε ξανά σε 10 λεπτά.';
  Map<String, dynamic>? _failOf(String kind) {
    final f = (storage.cfg('fails-$kind') as Map?)?.cast<String, dynamic>();
    final at = f == null ? null : DateTime.tryParse(strOf(f['t']));
    return at == null || now.difference(at).abs() >= _failWait ? null : f;
  }
  bool tooManyFails(String kind) => numOf(_failOf(kind)?['n']) >= maxFails;
  void _failed(String kind) => storage.setCfg('fails-$kind', {'n': numOf(_failOf(kind)?['n']).toInt() + 1, 't': now.toIso8601String()});
  void _passed(String kind) { if (storage.cfg('fails-$kind') != null) storage.setCfg('fails-$kind', null); }

  Future<bool> unlock(String code) async {
    if (tooManyFails('pin')) return false;
    if (await pin.checkPin(pinCfg, code)) { _passed('pin'); locked = false; activity(); notifyListeners(); hooks?.checkMonthClose(); return true; }
    _failed('pin');
    return false;
  }

  Future<bool> recover(String code) async {
    if (tooManyFails('code')) return false;
    if (!await pin.checkRecovery(pinCfg, code)) { _failed('code'); return false; }
    _passed('code');
    _passed('pin');
    db!.settings.remove('pin');
    locked = false;
    changed();
    toast('Ξεκλειδώθηκε. Το PIN αφαιρέθηκε. Ορίστε νέο από τις Ρυθμίσεις.');
    return true;
  }

  /// Νέο PIN. Επιστρέφει τον 8ψήφιο κωδικό επαναφοράς.
  Future<String> setPin(String newPin) async {
    final salt = pin.newSalt(), rsalt = pin.newSalt(), code = pin.newRecoveryCode();
    final old = pinCfg;
    db!.settings['pin'] = {
      'salt': salt, 'hash': await pin.pinHash(newPin, salt), 'rsalt': rsalt, 'rhash': await pin.pinHash(code, rsalt),
      'autoLock': old != null ? old['autoLock'] == true : true,
      if (old?['lockMin'] != null) 'lockMin': old!['lockMin'],
    };
    changed();
    return code;
  }

  void removePin() { db!.settings.remove('pin'); changed(); toast('Το PIN αφαιρέθηκε.'); }

  void setLockMin(int m) {
    final p = pinCfg!;
    p['autoLock'] = m > 0;
    if (m > 0) p['lockMin'] = m;
    db!.settings['pin'] = p;
    changed();
    toast(m > 0 ? 'Θα κλειδώνει μετά από ${m >= 60 ? '1 ώρα' : '$m λεπτά'} χωρίς χρήση.' : 'Δεν θα κλειδώνει μόνο του.');
  }

  // ---------- ενέργειες από υπενθυμίσεις και ημερολόγιο ----------
  void run(Act a) {
    final d = db!;
    switch (a.action) {
      case 'goto-page':
        go(a.args['page'] as String);
      case 'confirm-planned':
        confirmPlanned(a.args['id'] as String);
      case 'note-done':
        final n = d.notes.where((x) => x['id'] == a.args['id']).firstOrNull;
        if (n == null) return;
        n['done'] = true;
        changed();
        toast('Έγινε ✓', undo: () { n['done'] = false; changed(); });
      case 'bk-now':
        final err = storage.extraBackup(a.args['k'] as String);
        backup = storage.backupStatus();
        notifyListeners();
        toast(err ?? 'Το αντίγραφο γράφτηκε ✓');
      case 'bk-setup':
      case 'bk-choose':
        go('settings', tab: 'data');
      case 'tenant-open':
        openTenant(a.args['id'] as String?);
      case 'tax-pay' || 'tenant-pay' || 'tenant-edit' || 'car-service' || 'car-edit' || 'field-pay' || 'pol-pay' || 'acc-edit':
        hooks?.openP3(a.action, a.args);
      case 'note-edit':
        hooks?.openNote(a.args['id'] as String?);
      case 'tx-edit':
        hooks?.openTx('', id: a.args['id'] as String?);
      default:
        comingSoon('Αυτό', 2);
    }
  }

  /// «Έγινε» σε προγραμματισμένη κίνηση. Αν το πάγιο αλλάζει ποσό, ρωτάει πρώτα πόσο ήταν ([amount]).
  bool needsAmount(String id) {
    final t = db!.transactions.where((x) => x['id'] == id).firstOrNull;
    if (t == null) return false;
    final rec = db!.recurring.where((r) => truthy(t['recurringId']) && r['id'] == t['recurringId']).firstOrNull;
    return rec != null && rec['variable'] == true;
  }

  void confirmPlanned(String id, {double? amount}) {
    final d = db!;
    final t = d.transactions.where((x) => x['id'] == id).firstOrNull;
    if (t == null) return;
    final before = Map<String, dynamic>.of(t);
    if (amount != null) t['amount'] = amount;
    t['planned'] = false;
    final td = todayStr();
    if (td.substring(0, 7) == strOf(t['date']).substring(0, 7)) { t['date'] = td; t['dayKnown'] = true; }
    changed();
    toast('Καταχωρήθηκε: ${eur(numOf(t['amount']))} – ${d.catName(t['categoryId'])}', undo: () { t..clear()..addAll(before); changed(); });
  }
  // ---------- κινήσεις ----------
  /// Η σελίδα «Κινήσεις» με φίλτρα (π.χ. από την αρχική ή την αναζήτηση)
  void openList({int? year, int month = 0, String cat = '', String type = 'all', String q = ''}) {
    listFilter
      ..year = year ?? now.year
      ..month = month
      ..cat = cat
      ..type = type
      ..q = q
      ..limit = 200;
    go('list', tab: type);
  }

  /// Αποθήκευση από τη φόρμα. Επιστρέφει μήνυμα λάθους ή null.
  String? saveTx(TxDraft f, {bool next = false}) {
    final d = db!;
    final err = d.checkTx(f);
    if (err != null) return err;
    final amt = parseAmount(f.amountStr)!;
    final s = d.saveTx(f);
    changed();
    if (s.before != null) {
      toast('Ενημερώθηκε: ${eur(amt)} – ${d.catName(s.rec['categoryId'])}', undo: () { d.undoEditTx(s); changed(); });
      return null;
    }
    final batch = f.batchCount + 1;
    toast('${next || batch > 1 ? '$batchη κίνηση · ' : ''}Αποθηκεύτηκε: ${eur(amt)} – ${d.catName(s.rec['categoryId'])}${s.newRec != null ? ' (και έγινε πάγιο)' : ''}',
        undo: () { d.undoNewTx(s); changed(); });
    return null;
  }

  void deleteTx(String id) {
    final d = db!;
    final x = d.deleteTx(id);
    if (x == null) return;
    changed();
    toast('Η κίνηση διαγράφηκε.', undo: () { d.undoDelete(x); changed(); });
  }

  // ---------- πάγια ----------
  String? saveRec(RecDraft r) {
    final d = db!;
    final err = d.checkRec(r);
    if (err != null) return err;
    final rec = d.saveRec(r);
    changed();
    toast(r.id != null ? 'Το πάγιο ενημερώθηκε.' : 'Νέο πάγιο: ${eur(numOf(rec['amount']))} – ${d.catName(rec['categoryId'])}');
    return null;
  }

  void stopRec(J r) { db!.stopRec(r); changed(); toast('Το πάγιο διακόπηκε.'); }
  void resumeRec(J r) { db!.resumeRec(r); changed(); toast('Το πάγιο ενεργοποιήθηκε ξανά.'); }
  void deleteRec(J r) { db!.recurring.removeWhere((x) => x['id'] == r['id']); changed(); }

  // ---------- δικές μου υπενθυμίσεις ----------
  String? saveNote(String? id, String text, String date, String amountStr) {
    final d = db!;
    final err = d.checkNote(text, date, amountStr);
    if (err != null) return err;
    d.saveNote(id, text, date, amountStr);
    changed();
    toast('Η υπενθύμιση αποθηκεύτηκε.');
    return null;
  }

  void deleteNote(String id) { db!.notes.removeWhere((x) => x['id'] == id); changed(); }
}
