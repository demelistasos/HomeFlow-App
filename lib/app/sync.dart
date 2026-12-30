// NIKOnomy · Συγχρονισμός: τα ίδια οικονομικά σε όλες τις συσκευές της ομάδας
//
// Η εφαρμογή γράφει πάντα πρώτα στο αρχείο της συσκευής. Εδώ κρατάμε χωριστά ένα «είδωλο»: τι είχε η βάση
// την τελευταία φορά που μιλήσαμε. Ό,τι διαφέρει το αρχείο από το είδωλο είναι δικές μας αλλαγές που περιμένουν,
// όσο καιρό κι αν ήμασταν χωρίς ίντερνετ. Αν άλλαξαν δύο την ίδια εγγραφή, μένει η τελευταία που έφτασε,
// και η προηγούμενη υπάρχει στο ιστορικό της βάσης.
//
// Σειρά εγγραφής: πρώτα τα δεδομένα, μετά το είδωλο. Αν κλείσει η εφαρμογή ανάμεσα, το πολύ να ξαναστείλει
// κάτι που υπάρχει ήδη. Ανάποδα θα φαινόταν σαν να σβήσαμε ό,τι μόλις ήρθε.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../data/activity.dart';
import '../data/changes.dart';
import '../data/db.dart';
import 'cloud.dart';
import 'state.dart';

enum SyncStatus {
  /// Δεν έχει ξεκινήσει σε αυτή τη συσκευή
  off,
  ok, working, offline, error,
  /// Χρειάζεται ξανά σύνδεση με τον ίδιο λογαριασμό
  signedOut,
  /// Θα σβήνονταν πολλά μαζί: περιμένει απάντηση
  manyDeletes,
}

class _Saved {
  _Saved({required this.family, required this.user, this.scope = 'all', this.importing = false, this.before});
  _Saved.of(Map<String, dynamic> j)
      : family = '${j['family']}', user = '${j['user']}', scope = j['scope'] as String? ?? (j['full'] == true ? 'all' : ''), importing = j['importing'] == true,
        before = j['before'] as String?, cursor = (j['cursor'] as num).toInt(), seen = (j['seen'] as num?)?.toInt(),
        mirror = (j['mirror'] as Map).cast<String, String>().map(MapEntry.new), dead = {for (final k in j['dead'] as List) '$k'};
  final String family, user;
  /// Τι μου επιτρεπόταν να βλέπω (Member.scope)
  String scope;
  /// Η πρώτη αποστολή δεν έχει τελειώσει
  bool importing;
  /// Αντίγραφο με όσα είχε η συσκευή πριν
  final String? before;
  int cursor = 0;
  /// Ως πού έχει δει ο admin τη «Δραστηριότητα» (null: δεν έχει ξεκινήσει)
  int? seen;
  /// Τι έχει η βάση
  Records mirror = {};
  /// Κινήσεις από πάγια που ξέρουμε ότι σβήστηκαν
  Set<String> dead = {};
  Map<String, dynamic> toJson() => {'family': family, 'user': user, 'scope': scope, 'importing': importing, 'before': before, 'cursor': cursor, 'seen': seen, 'mirror': mirror, 'dead': dead.toList()};
}

class Sync extends ChangeNotifier {
  Sync(this.app, this.cloud) { cloud.addListener(_cloudChanged); }
  final AppState app;
  final Cloud cloud;

  static const every = Duration(seconds: 45), _afterSave = Duration(seconds: 2), _chunk = 200;

  SyncStatus status = SyncStatus.off;
  DateTime? lastOk;
  /// Πόσες εγγραφές θα σβήνονταν (manyDeletes)
  int deletes = 0;
  bool get on => _st != null;
  /// Υπάρχει αντίγραφο με όσα είχε η συσκευή πριν από τον συγχρονισμό
  bool get hasBefore => _st?.before != null && File(_st!.before!).existsSync();
  /// Αλλαγές που δεν έχουν φύγει ακόμα
  int get waiting => _st == null || app.db == null ? 0 : _pending().length;

  _Saved? _st;
  Records? _base;
  bool _busy = false, _again = false, _allowDeletes = false, _disposed = false;
  Future<void> _current = Future.value();
  Timer? _tick, _soon;
  File get _file => app.storage.syncFile;

  @override
  void dispose() { _disposed = true; _tick?.cancel(); _soon?.cancel(); cloud.removeListener(_cloudChanged); super.dispose(); }

  // ---------- άνοιγμα ----------
  Future<void> start({bool timers = true}) async {
    _read();
    if (timers) _tick = Timer.periodic(every, (_) => run());
    await cloud.restore();
    await run();
  }

  /// Κλείνουν τα στοιχεία αυτού του λογαριασμού. Ο συγχρονισμός τους μένει γραμμένος για όταν ξανανοίξουν.
  void close() {
    _st = null;
    _base = null;
    _news = [];
    _last = null;
    lastOk = null;
    _allowDeletes = false;
    _soon?.cancel();
    _set(SyncStatus.off);
  }

  Future<void> reopen() async { close(); _read(); await _idle(); await run(); }

  void _read() {
    try {
      if (_file.existsSync()) _st = _Saved.of((jsonDecode(_file.readAsStringSync()) as Map).cast<String, dynamic>());
    } catch (e) { debugPrint('sync: $e'); /* χαλασμένο είδωλο: ξεκινάει ξανά ο χρήστης, δεν μαντεύουμε */ }
    if (on) _set(SyncStatus.working);
  }

  /// Μετά από κάθε αποθήκευση στη συσκευή
  void poke([Duration wait = _afterSave]) {
    if (!on || _disposed) return;
    if (_busy) { _again = true; return; }
    _soon?.cancel();
    _soon = Timer(wait, run);
  }

  void _cloudChanged() {
    if (!on) { _startAlone(); return; }
    if (status == SyncStatus.signedOut && cloud.signedIn) poke(Duration.zero);
  }

  void _set(SyncStatus s) { if (_disposed || status == s) return; status = s; notifyListeners(); }

  // ---------- έναρξη σε αυτή τη συσκευή ----------
  /// Τι έχει ήδη η ομάδα στη βάση. Πετάει λάθος χωρίς ίντερνετ.
  Future<List<CloudRecord>> look() => cloud.pull(cloud.familyId!, 0);

  String get _scope => cloud.me?.scope ?? '';

  static const _stoppedKey = 'syncStopped';
  String get _who => '${cloud.familyId}/${cloud.userId}';
  List<String> get _stopped => [for (final x in (app.storage.cfg(_stoppedKey) as List?) ?? const []) '$x'];
  void _setStopped(String who, bool v) {
    final l = [for (final x in _stopped) if (x != who) x, if (v) who];
    app.storage.setCfg(_stoppedKey, l.isEmpty ? null : l);
  }

  /// Μέλος σε συσκευή χωρίς δικά του στοιχεία: κατεβαίνουν μόνα τους όσα του επιτρέπονται.
  /// Ο admin ξεκινάει πάντα ο ίδιος. Όποιος έχει ήδη στοιχεία εδώ, ή τον σταμάτησε, ερωτάται από την «Έναρξη».
  bool get startsAlone {
    final me = cloud.me;
    return !on && identical(app.cloud, cloud) && app.opened && cloud.signedIn && cloud.familyId != null && me != null && !me.admin &&
        !_stopped.contains(_who) && (app.db == null ? app.loadError == null && app.storage.listResets().isEmpty : isUntouched(app.db!.data));
  }

  bool _starting = false;
  Future<void> _startAlone() async {
    if (_disposed || _starting || on || !identical(app.cloud, cloud)) return;
    _starting = true;
    try {
      if (!cloud.signedIn && cloud.hasSession) await cloud.restore();
      if (_disposed || !startsAlone) return;
      final who = _who, rows = await look();
      // ο διαχειριστής δεν έχει ανεβάσει ακόμα, ή άλλαξε κάτι όσο περιμέναμε: ξαναδοκιμάζει σε λίγο
      if (_disposed || !startsAlone || _who != who || !rows.any((r) => !r.deleted) || (app.navKey.currentState?.canPop() ?? false)) return;
      if (app.db == null) await app.startFresh();
      if (_disposed || !startsAlone || _who != who) return;
      await startFrom(rows, keep: false);
      if (on) app.toast('Κατέβηκαν τα οικονομικά της ομάδας που μπορείτε να βλέπετε.');
    } catch (e) {
      debugPrint('sync: $e');
    } finally {
      _starting = false;
    }
  }

  /// Ο admin ανεβάζει για πρώτη φορά όσα έχει αυτή η συσκευή
  Future<void> startUpload() async {
    _use(_Saved(family: cloud.familyId!, user: cloud.userId!, importing: true));
    _saveState();
    await run();
  }

  /// Η συσκευή δείχνει πια τα οικονομικά της ομάδας. Όσα είχε μένουν σε αντίγραφο.
  /// [keep]: false όταν δεν είχε τίποτα
  Future<void> startFrom(List<CloudRecord> rows, {bool keep = true}) async {
    if (on) return;
    final open = app.db, who = _who;
    await app.persist();
    if (on || open == null || !identical(app.db, open) || _who != who) return; // στο μεταξύ άνοιξε άλλος λογαριασμός
    final st = _Saved(family: cloud.familyId!, user: cloud.userId!, scope: _scope, before: keep ? app.storage.keepBeforeSync() : null);
    _take(rows, st.mirror, st.dead);
    st.cursor = rows.last.rev;
    // Οι κατηγορίες έρχονται από την ομάδα: να μη φτιαχτεί εδώ δεύτερη για το χωράφι
    final d = _build(st.mirror, {...app.db!.settings, 'basicCats': true});
    app.db = Db({'app': 'HomeFlow', 'version': 1, ...d});
    _use(st);
    await _saveAll();
    await run();
  }

  void _use(_Saved st) { _st = st; _setStopped('${st.family}/${st.user}', false); _news = []; _last = null; _base = null; _allowDeletes = false; _set(SyncStatus.working); app.refresh(); }

  /// Σταματάει μόνο σε αυτή τη συσκευή. Όσα φαίνονται μένουν εδώ.
  void stop({bool note = false}) {
    if (!on) return;
    _setStopped('${_st!.family}/${_st!.user}', true); // να μην ξαναρχίσει μόνος του
    _st = null;
    _base = null;
    _news = [];
    _last = null;
    _soon?.cancel();
    try { if (_file.existsSync()) _file.deleteSync(); } catch (e) { debugPrint('sync: $e'); }
    _set(SyncStatus.off);
    app.refresh();
    if (note) app.toast('Ο συγχρονισμός με την ομάδα σταμάτησε σε αυτή τη συσκευή.');
  }

  /// Σταματάει και ξαναφέρνει όσα είχε η συσκευή πριν
  Future<String?> stopAndRestore() async {
    final f = File(_st!.before!);
    stop();
    return app.importBytes(await f.readAsBytes(), 'όσα είχε η συσκευή πριν');
  }

  // ---------- πολλές διαγραφές μαζί ----------
  Future<void> confirmDeletes() { _allowDeletes = true; return now(); }
  Future<void> undoDeletes() async {
    await _idle();
    if (_st == null) return;
    if (!_absorb(const [], refused: {for (final c in _pending()) if (c.after == null) c.key: null})) return;
    await _saveAll();
    await now();
  }

  // ---------- τα νέα για τον admin ----------
  static const _maxNews = 200, _offKey = 'newsOff';
  List<Activity> _news = [];
  int? _last;

  /// Όσα έκαναν οι άλλοι και δεν τα έχει δει ο admin, από το πιο πρόσφατο
  List<Activity> get news => app.db == null ? const [] : [for (final a in _news.reversed) if (newsOn(newsSection(a.section)) && describe(a, app.db!) != null) a];

  List<String> get _off => [for (final x in (app.storage.cfg(_offKey) as List?) ?? const []) '$x'];
  bool newsOn(String section) => !_off.contains(section);
  void setNewsOn(String section, bool on) {
    app.storage.setCfg(_offKey, [for (final x in _off) if (x != section) x, if (!on) section]);
    notifyListeners();
    app.refresh();
  }

  void newsSeen() {
    if (_st == null || _news.isEmpty) return;
    _st!.seen = _news.last.id;
    _news = [];
    _saveState();
    notifyListeners();
    app.refresh();
  }

  Future<void> _getNews(_Saved st) async {
    if (!(cloud.me?.admin ?? false)) return;
    if (st.seen == null) {
      final last = await cloud.activity(st.family, limit: 1);
      if (_st != st) return;
      st.seen = _last = last.firstOrNull?.id ?? 0;
      _saveState();
      return;
    }
    if (_news.length >= _maxNews) return; // έχει ήδη πολλά αδιάβαστα
    final first = _last == null, rows = await cloud.activity(st.family, after: _last ?? st.seen, limit: _maxNews);
    if (_disposed || _st != st || rows.isEmpty) return;
    _last = rows.last.id;
    final fresh = [for (final a in rows) if (!a.auto && a.userId != cloud.userId) a];
    if (fresh.isEmpty) { if (_news.isEmpty) st.seen = _last; return; } // μόνο δικά μου ή αυτόματα: δεν τα ξαναζητάει
    _news = [..._news, ...fresh];
    notifyListeners();
    app.refresh();
    if (first || app.locked || app.page == activityPage.key) return; // όσα έγιναν όσο ήταν κλειστή φαίνονται στην Αρχική
    final ids = {for (final a in fresh) a.id}, shown = [for (final a in news) if (ids.contains(a.id)) a];
    if (shown.isEmpty) return;
    final t = describe(shown.first, app.db!)!, who = {for (final a in shown) cloud.nameNow(a.userId, a.user)};
    app.toast(shown.length == 1 ? '${who.first}: ${t.what}. ${t.detail}' : '${who.join(', ')}: ${shown.length} νέα στα οικονομικά της ομάδας', wait: true, open: () => app.go(activityPage.key));
  }

  // ---------- δεδομένα ↔ είδωλο ----------
  /// Τα δεδομένα όπως θα ήταν αν είχαμε μόνο όσα έχει η βάση
  J _build(Records mirror, J settings) {
    final d = <String, dynamic>{'settings': (jsonDecode(jsonEncode({for (final e in settings.entries) if (!sharedSettings.contains(e.key)) e.key: e.value})) as Map).cast<String, dynamic>()};
    applyChanges(d, [for (final e in mirror.entries) Change(e.key, null, e.value)]);
    return normalize(d); // όπως και στο άνοιγμα, αλλιώς τα πεδία που συμπληρώνει θα φαίνονταν σαν αλλαγές
  }

  Records get _baseNow => _base ??= recordsOf(_build(_st!.mirror, app.db!.settings));
  /// Και τα δικά μας περνούν από το normalize: μια εγγραφή που μόλις γράφτηκε δεν έχει ακόμα όλα τα πεδία
  Records get _local => recordsOf(normalize(jsonDecode(jsonEncode(app.db!.data)) as Map));
  List<Change> _pending() => changesBetween(_st!.importing ? _st!.mirror : _baseNow, _local);

  static bool _isAuto(Change c) {
    if (!c.key.startsWith('transactions/g_') || c.after == null) return false;
    final t = jsonDecode(c.after!) as Map;
    return t['planned'] == true && t['source'] == 'recurring';
  }

  static bool _wanted(Change c, Records all) {
    final r = all['recurring/${Uri.encodeComponent(strOf((jsonDecode(c.after!) as Map)['recurringId']))}'];
    if (r == null) return false;
    final rec = jsonDecode(r) as Map;
    return truthy(rec['active']) && !((rec['skip'] as List?) ?? const []).contains(c.key.substring(c.key.length - 7));
  }

  static void _take(List<CloudRecord> rows, Records mirror, Set<String> dead) {
    for (final r in rows) {
      if (r.deleted) {
        mirror.remove(r.key);
        if (r.key.startsWith('transactions/g_')) dead.add(r.key);
      } else {
        mirror[r.key] = canon(r.data);
        dead.remove(r.key);
      }
    }
  }

  /// Περνάει στα δεδομένα όσα ήρθαν, κρατώντας τις δικές μας αλλαγές που περιμένουν.
  /// [refused]: όσα στείλαμε και δεν πέρασαν (με το περιεχόμενο που στείλαμε): ισχύει ό,τι έχει η βάση.
  /// [fresh]: ήρθαν όλα από την αρχή, επειδή άλλαξε το τι επιτρέπεται να βλέπω.
  /// Επιστρέφει false αν είναι ανοιχτό κάποιο παράθυρο: τα δεδομένα δεν αλλάζουν κάτω από μια φόρμα, ξαναδοκιμάζει σε λίγο.
  bool _absorb(List<CloudRecord> rows, {bool fresh = false, Map<String, String?> refused = const {}}) {
    final st = _st!, data = app.db!.data;
    final pending = _pending();
    final mirror = fresh ? <String, String>{} : Records.of(st.mirror), dead = fresh ? <String>{} : {...st.dead};
    _take(rows, mirror, dead);
    final base = recordsOf(_build(mirror, app.db!.settings)), target = Records.of(base);
    for (final c in pending) {
      if (refused.containsKey(c.key) && refused[c.key] == c.after) continue;
      if (c.kind == ChangeKind.add && _isAuto(c) && base.containsKey(c.key)) continue; // το ίδιο πάγιο το έβγαλε άλλη συσκευή
      if (fresh && c.before != null && !base.containsKey(c.key)) continue; // δεν το βλέπω πια
      if (c.after == null) { target.remove(c.key); } else { target[c.key] = c.after!; }
    }
    // Κινήσεις που έβγαλε εδώ ένα πάγιο, ενώ αλλού το σταμάτησαν, το έσβησαν ή παρέλειψαν τον μήνα
    for (final c in pending) {
      if (c.kind == ChangeKind.add && _isAuto(c) && !_wanted(c, target)) target.remove(c.key);
    }
    final changes = changesBetween(_local, target);
    if (changes.isNotEmpty) {
      if (app.navKey.currentState?.canPop() ?? false) return false;
      applyChanges(data, changes);
      app.refresh();
    }
    st.mirror = mirror;
    st.dead = dead;
    if (rows.isNotEmpty && rows.last.rev > st.cursor) st.cursor = rows.last.rev;
    _base = base;
    return true;
  }

  void _saveState() {
    if (_st == null) return;
    final tmp = File('${_file.path}.tmp')..parent.createSync(recursive: true);
    tmp.writeAsStringSync(jsonEncode(_st!.toJson()), flush: true);
    tmp.renameSync(_file.path);
  }

  /// Πρώτα τα δεδομένα, μετά το είδωλο
  Future<void> _saveAll() async {
    await app.persist();
    if (app.saveState == SaveState.ok) _saveState();
  }

  // ---------- ο κύκλος: παίρνω, στέλνω, ξαναπαίρνω ----------
  /// Συγχρονισμός που ζήτησε ο χρήστης: αν τρέχει ήδη ένας, τον περιμένει και ξεκινάει καινούργιο.
  Future<void> now() async { await _idle(); await run(); }

  Future<void> _idle() async { while (_busy) { await _current; } }

  Future<void> run() async {
    if (!on) return _startAlone();
    if (_disposed || app.db == null) return;
    if (_busy) { _again = true; return; }
    _busy = true;
    await (_current = _run());
  }

  Future<void> _run() async {
    _again = false;
    _soon?.cancel();
    final st = _st!;
    try {
      final r = await _cycle(st);
      if (_st == st && r != null) {
        if (r == SyncStatus.ok) lastOk = DateTime.now();
        _set(r);
        if (r == SyncStatus.ok) await _getNews(st);
      }
    } catch (e) {
      debugPrint('sync: $e');
      if (_st == st) _set(isOffline(e) ? SyncStatus.offline : SyncStatus.error);
    } finally {
      _busy = false;
      if (!_disposed && _again && status == SyncStatus.ok) poke();
    }
  }

  /// null: περιμένει να κλείσει ένα παράθυρο, ή σταμάτησε στο μεταξύ
  Future<SyncStatus?> _cycle(_Saved st) async {
    bool gone() => _disposed || _st != st || app.db == null;
    if (!cloud.signedIn && cloud.hasSession) await cloud.restore();
    if (gone()) return null;
    if (!cloud.signedIn) return cloud.hasSession ? SyncStatus.offline : SyncStatus.signedOut;
    if (cloud.userId != st.user) return SyncStatus.signedOut;
    await cloud.load();
    if (gone()) return null;
    if (cloud.familyId != st.family) { stop(note: true); return null; }

    final scope = _scope, fresh = scope != st.scope;
    var rows = await cloud.pull(st.family, fresh ? 0 : st.cursor);
    if (gone()) return null;
    if (scope != 'all' && !fresh) {
      // όσα δεν επιτρέπονται πια δεν έρχονται σαν αλλαγή: ρωτάμε για όσα έχει ήδη η συσκευή
      final mine = [for (final k in st.mirror.keys) if (k.startsWith('transactions/') || k.startsWith('accounts/')) k];
      final hidden = mine.isEmpty ? const <String>[] : await cloud.hidden(st.family, mine);
      if (gone()) return null;
      rows = [for (final k in hidden) (key: k, data: null, deleted: true, rev: 0), ...rows];
    }
    if (rows.isNotEmpty || fresh) {
      if (!_absorb(rows, fresh: fresh)) { _later(); return null; }
      st.scope = scope;
      await _saveAll();
      if (gone()) return null;
    }

    for (var round = 0; round < 5; round++) {
      final pending = _pending()..sort((a, b) => a.key.compareTo(b.key));
      if (pending.isEmpty) {
        if (st.importing) { st.importing = false; _saveState(); }
        _allowDeletes = false;
        return SyncStatus.ok;
      }
      final gonners = pending.where((c) => c.after == null).length;
      if (!_allowDeletes && gonners > 20 && gonners > st.mirror.length * 0.3) { deletes = gonners; return SyncStatus.manyDeletes; }
      final refused = <String, String?>{};
      var forbidden = false, invalid = false;
      for (var i = 0; i < pending.length; i += _chunk) {
        final part = pending.skip(i).take(_chunk).toList(), sent = {for (final c in part) c.key: c.after};
        final res = await cloud.push(st.family, [
          for (final c in part) {'key': c.key, 'data': c.after == null ? null : jsonDecode(c.after!), 'new': !st.mirror.containsKey(c.key) && !st.dead.contains(c.key)},
        ], import: st.importing);
        if (gone()) return null;
        for (final x in res) {
          if (x.why == 'invalid') { invalid = true; continue; } // μένει στη συσκευή, δεν το χάνουμε
          if (x.why == 'forbidden') forbidden = true;
          refused[x.key] = sent[x.key];
        }
      }
      rows = await cloud.pull(st.family, st.cursor);
      if (gone()) return null;
      if (!_absorb(rows, refused: refused)) { _later(); return null; }
      await _saveAll();
      if (gone()) return null;
      if (forbidden) app.toast('Κάποια αλλαγή δεν πέρασε, γιατί αφορά κάτι που έχει περάσει άλλο μέλος. Μπορεί να την κάνει εκείνο ή ο διαχειριστής.');
      if (invalid) return SyncStatus.error;
    }
    return SyncStatus.ok;
  }

  void _later() { _soon?.cancel(); if (!_disposed) _soon = Timer(const Duration(seconds: 5), run); }
}
