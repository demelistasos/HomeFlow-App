// HomeFlow · Αποθήκευση στο αρχείο, αντίγραφα ασφαλείας (αντίστοιχο του main.js)
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../core/format.dart';
import 'reminders.dart';
import 'secrets.dart';

const dataFileName = 'homeflow-data.json';
const backupDirName = 'Αντίγραφα ασφαλείας';
const keepBackups = 60;
const extraDirName = 'HomeFlow αντίγραφα';
const keepExtra = 30;
const attDirName = 'Συνημμένα';
const monthsDirName = 'Μηνιαίες συνόψεις';

/// Ο φάκελος των δεδομένων στα Έγγραφα (υπολογιστής).
const desktopDefaultFolder = 'NIKOnomy';

/// Έτσι λεγόταν ως την 0.2.32. Όπου υπάρχει ήδη, μένει αυτός: εκεί είναι τα δεδομένα και τα αντίγραφα.
const oldDesktopFolder = 'HomeFlow Flutter (δοκιμή)';

/// Ο φάκελος δεδομένων του υπολογιστή, αν ο χρήστης δεν έχει διαλέξει άλλον
String desktopDirIn(String documents) {
  final old = p.join(documents, oldDesktopFolder);
  return Directory(old).existsSync() ? old : p.join(documents, desktopDefaultFolder);
}

bool get isDesktop => Platform.isWindows || Platform.isMacOS || Platform.isLinux;

/// Η υπηρεσία που ανεβάζει τον φάκελο [dir] στο διαδίκτυο, από το όνομα των φακέλων («OneDrive», «OneDrive - Εταιρεία»), ή null
String? cloudFolderOf(String dir) {
  for (final x in dir.split(RegExp(r'[\\/]'))) {
    final n = x.toLowerCase();
    if (n == 'onedrive' || n.startsWith('onedrive ') || n.startsWith('onedrive-')) return 'OneDrive';
    if (n == 'dropbox' || n.startsWith('dropbox ')) return 'Dropbox';
    if (n == 'google drive' || n.startsWith('googledrive-')) return 'Google Drive';
    if (n == 'icloud drive' || n == 'iclouddrive' || n == 'com~apple~clouddocs') return 'iCloud';
  }
  return null;
}

class LoadResult {
  LoadResult(this.data, this.path, [this.error]);
  final Map<String, dynamic>? data;
  final String path;
  final String? error;
}

class Storage {
  Storage._(this._configFile, this._cfg, this._secrets);
  final Secrets _secrets;
  final File _configFile;
  final Map<String, dynamic> _cfg;

  static Future<Storage> open() async {
    final dir = await getApplicationSupportDirectory();
    final f = File(p.join(dir.path, 'config.json'));
    Map<String, dynamic> cfg = {};
    try { if (f.existsSync()) cfg = (jsonDecode(f.readAsStringSync()) as Map).cast<String, dynamic>(); } catch (_) {}
    final s = Storage._(f, cfg, const DeviceSecrets());
    s._defaultDir = isDesktop
        ? desktopDirIn((await getApplicationDocumentsDirectory()).path)
        : p.join((await getApplicationDocumentsDirectory()).path, 'HomeFlow');
    await s.openSession();
    return s;
  }

  /// Για τις δοκιμές: όλα μέσα σε έναν προσωρινό φάκελο
  static Storage at(String root, {Secrets? secrets}) {
    final f = File(p.join(root, 'config.json'));
    final s = Storage._(f, f.existsSync() ? (jsonDecode(f.readAsStringSync()) as Map).cast<String, dynamic>() : {}, secrets ?? MemorySecrets());
    s._defaultDir = p.join(root, 'data');
    s.extraEnabled = false;
    return s;
  }

  late final String _defaultDir;
  bool extraEnabled = true;

  void _writeConfig() {
    _configFile.parent.createSync(recursive: true);
    // Πρώτα σε προσωρινό αρχείο: αν κοπεί το ρεύμα στη μέση, δεν χάνεται η θέση των δεδομένων
    final text = const JsonEncoder.withIndent('  ').convert(_cfg), tmp = File('${_configFile.path}.tmp');
    try {
      tmp.writeAsStringSync(text, flush: true);
      tmp.renameSync(_configFile.path);
    } on FileSystemException {
      _configFile.writeAsStringSync(text, flush: true); // το αρχείο είναι «πιασμένο» (π.χ. από antivirus)
    }
  }

  /// Ρυθμίσεις της ίδιας της εφαρμογής (όχι των δεδομένων): π.χ. από ποια έκδοση έγινε ενημέρωση
  Object? cfg(String k) => _cfg[k];
  void setCfg(String k, Object? v) {
    if (v == null) { _cfg.remove(k); } else { _cfg[k] = v; }
    _writeConfig();
  }

  // ---------- σύνδεση του λογαριασμού ----------
  /// Η σύνδεση που θυμάται η συσκευή. Γράφεται μόνο στον ασφαλή της χώρο, ποτέ σε αρχείο.
  String? get session => _session;
  String? _session;
  /// Με ποιο όνομα είναι γραμμένη εκεί. Δικό του σε κάθε εγκατάσταση, ώστε δύο αντίγραφα της εφαρμογής να μη μπλέκονται.
  static const _keyName = 'sessionKey', _oldSession = 'cloudSession';
  Future<void> _saving = Future.value();
  /// Πότε θα έχουν γραφτεί όλα
  Future<void> get sessionSaved => _saving;

  set session(String? v) {
    _session = v;
    final old = _cfg[_keyName] as String?;
    if (v == null && old == null) return;
    final key = old ?? 'session-${List.generate(16, (_) => Random.secure().nextInt(16).toRadixString(16)).join()}';
    if (v == null) { setCfg(_keyName, null); } else if (old == null) { setCfg(_keyName, key); }
    _saving = _saving.then((_) async {
      try {
        if (v == null) { await _secrets.delete(key); return; }
        if (old == null && (Platform.isIOS || Platform.isAndroid)) await _secrets.clear();
        await _secrets.write(key, v);
      } catch (e) { debugPrint('session: $e'); /* δεν γράφεται αλλού: στο επόμενο άνοιγμα θα ζητηθεί σύνδεση */ }
    });
  }

  /// Στο ξεκίνημα. Οι παλιότερες εκδόσεις έγραφαν τη σύνδεση στο config.json: μεταφέρεται και σβήνεται από εκεί.
  Future<void> openSession() async {
    if (_cfg[_oldSession] case final Object old) {
      if (old is String) { session = old; await _saving; }
      setCfg(_oldSession, null);
      return;
    }
    if (_cfg[_keyName] case final String key) {
      try { _session = await _secrets.read(key); } catch (e) { debugPrint('session: $e'); }
    }
  }

  /// Ο φάκελος με τις ρυθμίσεις της εφαρμογής (εκεί είναι και το ημερολόγιο ενημερώσεων)
  String get configDir => _configFile.parent.path;

  /// Ο λογαριασμός που έχει ανοιχτό τον δικό του, χωριστό φάκελο (null: όσα είχε η συσκευή)
  String? get profile => _profile;
  String? _profile;
  String get _deviceDir => (_cfg['dataDir'] as String?) ?? _defaultDir;
  String _profileDir(String user) => p.join(configDir, 'profiles', user.replaceAll(RegExp('[^A-Za-z0-9-]'), '_'));
  String get dataDir => _profile == null ? _deviceDir : _profileDir(_profile!);
  bool get hasDeviceData => File(p.join(_deviceDir, dataFileName)).existsSync();
  bool hasProfile(String user) => File(p.join(_profileDir(user), dataFileName)).existsSync();

  /// Σε ποιον λογαριασμό ανήκουν όσα είχε η συσκευή. Ορίζεται μία φορά.
  String? get owner => _cfg['dataOwner'] as String?;
  set owner(String? v) => setCfg('dataOwner', v);
  /// Με ποιον λογαριασμό συγχρονίζονταν όσα είχε η συσκευή
  String? get deviceSyncUser {
    try { return (jsonDecode(File(p.join(configDir, 'sync.json')).readAsStringSync()) as Map)['user'] as String?; } catch (_) { return null; }
  }
  File get syncFile => File(p.join(_profile == null ? configDir : dataDir, 'sync.json'));

  /// Αλλάζει φάκελο, αφού γραφτούν όσα περιμένουν: αλλιώς θα έπεφταν στα στοιχεία του επόμενου
  Future<void> openProfile(String? user) async { flushExtra(); await _queue; _profile = user; }

  String get dataFile => p.join(dataDir, dataFileName);
  String get backupDir => p.join(dataDir, backupDirName);

  /// Αν ο φάκελος των δεδομένων ανεβαίνει και στο διαδίκτυο (στα Windows 11 τα «Έγγραφα» είναι συχνά μέσα στο OneDrive), σε ποια υπηρεσία
  String? get syncedBy => isDesktop ? cloudFolderOf(dataDir) : null;

  // ---------- φόρτωμα ----------
  LoadResult load() {
    final f = File(dataFile);
    if (!f.existsSync()) return LoadResult(null, f.path);
    try {
      return LoadResult((jsonDecode(f.readAsStringSync()) as Map).cast<String, dynamic>(), f.path);
    } catch (e) {
      return LoadResult(null, f.path, 'Το αρχείο δεδομένων δεν διαβάζεται: $e');
    }
  }

  // ---------- αποθήκευση: μία μία, με τη σειρά ----------
  Future<void>? _queue;
  Timer? _extraTimer;

  Future<void> save(String text) {
    final job = (_queue ?? Future<void>.value()).then((_) async {
      try { dailyBackup(); } catch (_) { /* το αντίγραφο της ημέρας θα γίνει την επόμενη φορά */ }
      await _atomicWrite(File(dataFile), text);
      if (isDesktop && extraEnabled) {
        _extraTimer?.cancel();
        _extraTimer = Timer(const Duration(seconds: 8), flushExtra);
      }
    });
    _queue = job.catchError((_) {});
    return job;
  }

  /// Τα δεύτερα αντίγραφα που περιμένουν (π.χ. πριν κλείσει η εφαρμογή)
  void flushExtra() {
    _extraTimer?.cancel();
    _extraTimer = null;
    for (final k in ['cloud', 'usb']) { if (_backups[k] != null) extraBackup(k); }
  }

  /// Ασφαλής εγγραφή: πρώτα σε προσωρινό αρχείο, μετά μετονομασία.
  /// Στο OneDrive το αρχείο μπορεί να είναι «πιασμένο» για λίγο: ξαναδοκιμάζουμε.
  Future<void> _atomicWrite(File file, String text) async {
    await file.parent.create(recursive: true);
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(text, flush: true);
    for (var i = 1; ; i++) {
      try {
        await tmp.rename(file.path);
        return;
      } on FileSystemException {
        if (i >= 20) { await tmp.copy(file.path); try { await tmp.delete(); } catch (_) {} return; }
        await Future<void>.delayed(const Duration(milliseconds: 150));
      }
    }
  }

  /// Ένα αντίγραφο την ημέρα, κρατάμε τα τελευταία 60
  void dailyBackup() {
    final src = File(dataFile);
    if (!src.existsSync()) return;
    final dir = Directory(backupDir)..createSync(recursive: true);
    final dst = File(p.join(dir.path, 'homeflow-${DateTime.now().toUtc().toIso8601String().substring(0, 10)}.json'));
    if (!dst.existsSync()) src.copySync(dst.path);
    _prune(dir, keepBackups);
  }

  static final _dayFile = RegExp(r'^homeflow-\d{4}-\d{2}-\d{2}\.json$');
  void _prune(Directory dir, int keep) {
    final files = dir.listSync().whereType<File>().where((f) => _dayFile.hasMatch(p.basename(f.path))).toList()
      ..sort((a, b) => p.basename(a.path).compareTo(p.basename(b.path)));
    while (files.length > keep) { files.removeAt(0).deleteSync(); }
  }

  /// Τα αντίγραφα της κάθε μέρας, το νεότερο πρώτο
  List<File> listBackups() {
    final dir = Directory(backupDir);
    if (!dir.existsSync()) return [];
    return dir.listSync().whereType<File>().where((f) => _dayFile.hasMatch(p.basename(f.path))).toList()
      ..sort((a, b) => p.basename(b.path).compareTo(p.basename(a.path)));
  }

  // ---------- δεύτερο αντίγραφο: cloud και USB (μόνο στον υπολογιστή) ----------
  /// Αφορούν όσα είχε η συσκευή: ο χωριστός φάκελος ενός μέλους δεν γράφει ποτέ πάνω στα αντίγραφά τους.
  Map<String, dynamic> get _backups => _profile != null ? {} : (_cfg['backups'] as Map?)?.cast<String, dynamic>() ?? {};
  void _setBackup(String kind, Map<String, dynamic>? val) {
    final b = _backups;
    if (val == null) { b.remove(kind); } else { b[kind] = val; }
    _cfg['backups'] = b;
    _writeConfig();
  }

  BackupState? backupStatus() {
    if (!isDesktop || _profile != null) return null;
    ExtraBackup? st(String k) {
      final c = (_backups[k] as Map?)?.cast<String, dynamic>();
      if (c == null) return null;
      return ExtraBackup(c['dir'] as String, c['last'] as String?, Directory(c['dir'] as String).existsSync());
    }
    return BackupState(cloud: st('cloud'), usb: st('usb'));
  }

  /// Επιστρέφει null αν πέτυχε, αλλιώς το μήνυμα λάθους.
  String? extraBackup(String kind) {
    final b = (_backups[kind] as Map?)?.cast<String, dynamic>();
    if (b == null || b['dir'] == null) return 'Δεν έχει διαλεχτεί θέση.';
    if (!Directory(b['dir'] as String).existsSync()) {
      return kind == 'usb' ? 'Δεν βρέθηκε το USB. Βάλτε το στον υπολογιστή και ξαναδοκιμάστε.' : 'Δεν βρέθηκε ο φάκελος. Είναι ανοιχτό το OneDrive / Google Drive;';
    }
    final src = File(dataFile);
    if (!src.existsSync()) return 'Δεν υπάρχουν ακόμα δεδομένα.';
    try {
      final dir = Directory(p.join(b['dir'] as String, extraDirName))..createSync(recursive: true);
      src.copySync(p.join(dir.path, 'homeflow-${DateTime.now().toUtc().toIso8601String().substring(0, 10)}.json'));
      src.copySync(p.join(dir.path, 'homeflow-τελευταίο.json'));
      _prune(dir, keepExtra);
      _mirror(p.join(dataDir, attDirName), p.join(dir.path, attDirName));
      _mirror(p.join(dataDir, monthsDirName), p.join(dir.path, monthsDirName));
      _setBackup(kind, {...b, 'last': DateTime.now().toUtc().toIso8601String()});
      return null;
    } catch (e) {
      return 'Δεν έγινε το αντίγραφο: $e';
    }
  }

  void setBackupDir(String kind, String dir) => _setBackup(kind, {'dir': dir});
  void removeBackup(String kind) => _setBackup(kind, null);
  String? backupDirOf(String kind) => (_backups[kind] as Map?)?['dir'] as String?;

  void _mirror(String src, String dst) {
    final s = Directory(src);
    if (!s.existsSync()) return;
    Directory(dst).createSync(recursive: true);
    for (final f in s.listSync().whereType<File>()) {
      final b = File(p.join(dst, p.basename(f.path)));
      if (!b.existsSync()) f.copySync(b.path);
    }
  }

  // ---------- αλλαγή φακέλου δεδομένων (υπολογιστής) ----------
  /// [useExisting]: αν στον νέο φάκελο υπάρχει ήδη αρχείο, να χρησιμοποιηθεί αυτό.
  void changeFolder(String newDir, {required bool useExisting}) {
    final oldFile = File(dataFile);
    final newFile = File(p.join(newDir, dataFileName));
    Directory(newDir).createSync(recursive: true);
    if (newFile.existsSync()) {
      if (!useExisting && oldFile.existsSync()) oldFile.copySync(newFile.path);
    } else if (oldFile.existsSync()) {
      oldFile.copySync(newFile.path);
    }
    try { _mirror(p.join(oldFile.parent.path, attDirName), p.join(newDir, attDirName)); } catch (_) {}
    _cfg['dataDir'] = newDir;
    _writeConfig();
  }

  bool hasFileIn(String dir) => File(p.join(dir, dataFileName)).existsSync();

  /// Πριν αντικατασταθούν τα δεδομένα, κρατάμε αντίγραφο με όνομα που φαίνεται
  void keepBeforeReplace() {
    final src = File(dataFile);
    if (!src.existsSync()) return;
    final dir = Directory(backupDir)..createSync(recursive: true);
    // και δεύτερη επαναφορά την ίδια μέρα: το προηγούμενο αντίγραφο δεν σβήνεται
    src.copySync(_freeName(dir.path, 'HomeFlow-πριν-την-επαναφορά-${todayStr()}'));
  }

  static String _freeName(String dir, String base) {
    var path = p.join(dir, '$base.json');
    for (var i = 2; File(path).existsSync(); i++) { path = p.join(dir, '$base-$i.json'); }
    return path;
  }

  /// Αρχείο που υπάρχει αλλά δεν διαβάζεται: κρατιέται στην άκρη πριν γραφτεί άλλο στη θέση του
  void keepDamaged() {
    final src = File(dataFile);
    if (!src.existsSync()) return;
    final dir = Directory(backupDir)..createSync(recursive: true);
    src.copySync(_freeName(dir.path, 'HomeFlow-δεν-διαβαζόταν-${todayStr()}'));
  }

  /// Πριν δείξει η συσκευή τα οικονομικά της οικογένειας. Κάθε φορά άλλο όνομα, ώστε να μη χαθεί προηγούμενο αντίγραφο.
  String? keepBeforeSync() {
    final src = File(dataFile);
    if (!src.existsSync()) return null;
    final dir = Directory(backupDir)..createSync(recursive: true);
    final t = DateTime.now().toIso8601String().replaceAll(RegExp('[:.]'), '-');
    return src.copySync(p.join(dir.path, 'NIKOnomy-πριν-τον-συγχρονισμό-$t.json')).path;
  }

  // ---------- ξεκίνημα από την αρχή ----------
  static final _resetFile = RegExp(r'^NIKOnomy-πριν-το-reset-(\d{4}-\d{2}-\d{2})-(\d{2})(\d{2})(-\d+)?\.json$');

  /// Αντίγραφο με όσα είχε η συσκευή πριν αδειάσει. Δεν σβήνεται ποτέ μόνο του. Πετάει λάθος αν δεν γράφτηκε ολόκληρο.
  void keepBeforeReset() {
    final src = File(dataFile), t = now;
    final dir = Directory(backupDir)..createSync(recursive: true);
    final copy = src.copySync(_freeName(dir.path, 'NIKOnomy-πριν-το-reset-${todayStr()}-${pad(t.hour)}${pad(t.minute)}'));
    if (copy.readAsStringSync() != src.readAsStringSync()) throw FileSystemException('Το αντίγραφο δεν είναι ίδιο', copy.path);
    if (!isDesktop || !extraEnabled) return;
    // και στο cloud / USB: εκεί το αντίγραφο της ημέρας θα γραφτεί πάνω με τα νέα δεδομένα
    flushExtra();
    for (final k in ['cloud', 'usb']) {
      final to = backupDirOf(k);
      if (to == null || !Directory(to).existsSync()) continue;
      try { copy.copySync(p.join((Directory(p.join(to, extraDirName))..createSync(recursive: true)).path, p.basename(copy.path))); } catch (_) {/* υπάρχει ήδη στη συσκευή */}
    }
  }

  /// Τα αντίγραφα πριν από κάθε ξεκίνημα από την αρχή, το νεότερο πρώτο
  List<({File file, String label})> listResets() {
    final dir = Directory(backupDir);
    if (!dir.existsSync()) return [];
    final files = dir.listSync().whereType<File>().where((f) => _resetFile.hasMatch(p.basename(f.path))).toList()
      ..sort((a, b) => p.basenameWithoutExtension(b.path).compareTo(p.basenameWithoutExtension(a.path)));
    return [
      for (final f in files)
        if (_resetFile.firstMatch(p.basename(f.path)) case final m?) (file: f, label: '${shortDate(m[1]!)}, ${m[2]}:${m[3]}'),
    ];
  }

  /// Αφαιρεί το αρχείο δεδομένων, αφού τελειώσουν όσες αποθηκεύσεις περιμένουν. Αντίγραφα και συνημμένα μένουν.
  Future<void> removeData() {
    final job = (_queue ?? Future<void>.value()).then((_) async {
      _extraTimer?.cancel();
      _extraTimer = null;
      final f = File(dataFile);
      for (var i = 1; f.existsSync(); i++) {
        try {
          await f.delete();
        } on FileSystemException {
          if (i >= 20) rethrow;
          await Future<void>.delayed(const Duration(milliseconds: 150));
        }
      }
    });
    _queue = job.catchError((_) {});
    return job;
  }

  static final _copyFile = RegExp(r'^(homeflow|NIKOnomy)-.*\.json$', caseSensitive: false);

  /// Σβήνει οριστικά αντίγραφα, συνημμένα και μηνιαίες συνόψεις αυτής της συσκευής. Μόνο δικά μας αρχεία: ό,τι άλλο έχει βάλει κάποιος
  /// στους φακέλους μένει, και τα δεύτερα αντίγραφα (cloud / USB) επίσης. Επιστρέφει πόσα δεν σβήστηκαν, π.χ. ανοιχτά σε άλλο πρόγραμμα.
  int removeKept() {
    var failed = 0;
    for (final (path, ours) in [
      (backupDir, _copyFile),
      (attDir, RegExp(r'^\d{4}-\d{2}-\d{2}_')),
      (monthsDir, RegExp(r'\.pdf$', caseSensitive: false)),
    ]) {
      final dir = Directory(path);
      if (!dir.existsSync()) continue;
      for (final f in dir.listSync(followLinks: false).whereType<File>()) {
        if (!ours.hasMatch(p.basename(f.path))) continue;
        try { f.deleteSync(); } catch (_) { failed++; }
      }
      try { if (dir.listSync().isEmpty) dir.deleteSync(); } catch (_) {/* άδειος φάκελος, δεν πειράζει */}
    }
    return failed;
  }

  /// Ο χωριστός φάκελος ενός λογαριασμού που διαγράφηκε: κανείς δεν μπορεί να τον ξανανοίξει
  void removeProfile(String user) {
    final dir = Directory(_profileDir(user));
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  }

  Future<void> openFolder(String dir) async {
    if (Platform.isWindows) await Process.run('explorer', [dir]);
    if (Platform.isMacOS) await Process.run('open', [dir]);
  }

  // ---------- συνημμένα (φάκελος «Συνημμένα» δίπλα στα δεδομένα, όπως στο παλιό) ----------
  String get attDir => p.join(dataDir, attDirName);
  String attPath(String file) => p.join(attDir, p.basename(file));

  /// Αντιγράφει τα αρχεία στον φάκελο «Συνημμένα». Επιστρέφει τις εγγραφές για τα δεδομένα και, αν χρειαστεί, λάθος.
  ({List<Map<String, dynamic>> files, String? error}) addAttachments(List<({String name, List<int> bytes})> picked) {
    final files = <Map<String, dynamic>>[];
    final rnd = Random();
    try {
      Directory(attDir).createSync(recursive: true);
    } catch (e) {
      return (files: files, error: 'Δεν αντιγράφηκε: $e');
    }
    for (final x in picked) {
      try {
        final size = x.bytes.length, name = p.basename(x.name);
        if (size > 50 * 1024 * 1024) return (files: files, error: 'Το «$name» είναι πολύ μεγάλο (πάνω από 50 MB).');
        final rand = List.generate(5, (_) => '0123456789abcdefghijklmnopqrstuvwxyz'[rnd.nextInt(36)]).join();
        final safe = name.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
        final file = '${DateTime.now().toIso8601String().substring(0, 10)}_${rand}_$safe';
        File(p.join(attDir, file)).writeAsBytesSync(x.bytes);
        files.add({'id': file, 'name': name, 'file': file, 'size': size, 'added': DateTime.now().toUtc().toIso8601String()});
      } catch (e) {
        return (files: files, error: 'Δεν αντιγράφηκε: $e');
      }
    }
    return (files: files, error: null);
  }

  /// Αφαιρεί ένα συνημμένο. Στα Windows πάει στον Κάδο ανακύκλωσης, αλλού σβήνεται.
  Future<void> removeAttachment(String file) async {
    final path = attPath(file);
    if (!File(path).existsSync()) return;
    if (Platform.isWindows) {
      try {
        final r = await Process.run('powershell', [
          '-NoProfile', '-NonInteractive', '-Command',
          r"Add-Type -AssemblyName Microsoft.VisualBasic; [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteFile($env:HF_FILE, 'OnlyErrorDialogs', 'SendToRecycleBin')",
        ], environment: {'HF_FILE': path});
        if (r.exitCode == 0 && !File(path).existsSync()) return;
      } catch (_) {/* σβήνεται παρακάτω */}
    }
    try { File(path).deleteSync(); } catch (_) {}
  }

  // ---------- μηνιαίες συνόψεις ----------
  String get monthsDir => p.join(dataDir, monthsDirName);

  /// Γράφει το PDF του μήνα στον φάκελο «Μηνιαίες συνόψεις» και το αντιγράφει στα δεύτερα αντίγραφα (cloud / USB) όσα είναι διαθέσιμα.
  ({String? path, String? error, List<String> copies}) archiveMonth(List<int> bytes, String name) {
    try {
      Directory(monthsDir).createSync(recursive: true);
      final file = p.join(monthsDir, name.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_'));
      File(file).writeAsBytesSync(bytes);
      final copies = <String>[];
      for (final k in ['cloud', 'usb']) {
        final dir = backupDirOf(k);
        if (dir == null || !Directory(dir).existsSync()) continue;
        try {
          final d = Directory(p.join(dir, extraDirName, monthsDirName))..createSync(recursive: true);
          File(file).copySync(p.join(d.path, p.basename(file)));
          copies.add(k);
        } catch (_) {/* θα γίνει στο επόμενο αντίγραφο */}
      }
      return (path: file, error: null, copies: copies);
    } on FileSystemException {
      return (path: null, error: 'Το αρχείο είναι ανοιχτό σε άλλο πρόγραμμα ή ο φάκελος δεν επιτρέπει αποθήκευση.', copies: const <String>[]);
    } catch (e) {
      return (path: null, error: 'Δεν αποθηκεύτηκε: $e', copies: const <String>[]);
    }
  }
}
