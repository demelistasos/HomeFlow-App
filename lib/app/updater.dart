// HomeFlow · Αυτόματη ενημέρωση (αντίστοιχο του updater.js και του κομματιού «ενημερώσεις» του main.js)
//
// Η εφαρμογή κοιτάει στο GitHub αν υπάρχει νεότερη έκδοση και ΡΩΤΑΕΙ. Μόνο αν πατηθεί «Ενημέρωση τώρα»:
//   1. αντίγραφο των δεδομένων («homeflow-πριν-την-<έκδοση>.json»)
//   2. κατέβασμα του zip για Windows
//   3. έλεγχος «αποτυπώματος» (SHA-256) με το SHA256SUMS.txt της έκδοσης
//   4. αποσυμπίεση σε προσωρινό φάκελο
//   5. η εφαρμογή κλείνει· η ΝΕΑ έκδοση ξεκινάει με «--homeflow-finish-update», περιμένει να κλείσει η παλιά,
//      κρατάει αντίγραφο της παλιάς, βάζει τη νέα στη θέση της και την ανοίγει. Αν κάτι αποτύχει, επαναφέρει την παλιά.
// Τα δεδομένα δεν αγγίζονται. Ο φάκελος του προγράμματος δεν μετονομάζεται ποτέ (για να μη χαλάνε οι συντομεύσεις).
// Το «--homeflow-finish-update» είναι ίδιο με του παλιού HomeFlow, ώστε το παλιό να μπορεί να ενημερωθεί κατευθείαν σε αυτό.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

/// Η έκδοση (μπαίνει στο build: --dart-define=HF_VERSION=0.2.N)
const appVersion = String.fromEnvironment('HF_VERSION', defaultValue: '0.2.0');

/// Από πού έρχονται οι νέες εκδόσεις (GitHub). Μπαίνει στο build: --dart-define=HF_REPO=owner/name
const updateRepo = String.fromEnvironment('HF_REPO', defaultValue: 'demelistasos/HomeFlow-App');

/// Πώς έφτασε η εφαρμογή στον χρήστη: 'play' (Google Play), 'link' (APK με σύνδεσμο) ή κενό (GitHub). Μπαίνει στο build: --dart-define=CHANNEL=play
/// Στα δύο πρώτα η εφαρμογή δεν κοιτάει το GitHub για νέα έκδοση.
const channel = String.fromEnvironment('CHANNEL');

const finishArg = '--homeflow-finish-update';
final _tag = RegExp(r'^v(\d[\d.]*)$');

/// Είναι η a νεότερη από τη b; (π.χ. 0.2.10 > 0.2.9)
bool newerVersion(String a, String b) {
  final x = a.split('.').map((s) => int.tryParse(s) ?? 0).toList(), y = b.split('.').map((s) => int.tryParse(s) ?? 0).toList();
  for (var i = 0; i < (x.length > y.length ? x.length : y.length); i++) {
    final xi = i < x.length ? x[i] : 0, yi = i < y.length ? y[i] : 0;
    if (xi != yi) return xi > yi;
  }
  return false;
}

/// Μια νεότερη έκδοση στο GitHub
class Release {
  Release(this.version, this.url, {this.zipName, this.zipUrl, this.zipSize = 0, this.sumsUrl, this.apkName, this.apkUrl, this.changes = const []});
  final String version, url;
  /// «Τι άλλαξε» από την έκδοση που έχει ο χρήστης ως αυτήν (οι νεότερες αλλαγές πρώτες)
  final List<String> changes;
  final String? zipName, zipUrl, sumsUrl, apkName, apkUrl;
  final int zipSize;
  bool get canAutoWindows => zipUrl != null && sumsUrl != null;
}

/// Οι αλλαγές είναι οι γραμμές «- …» στο κείμενο της έκδοσης (τις γράφει το release.yml)
List<String> changesOf(Object? body) => [
      for (final l in const LineSplitter().convert(body is String ? body : ''))
        if (l.trimLeft().startsWith('- ') && l.trim().length > 2) l.trim().substring(2).trim(),
    ];

/// Από τη λίστα εκδόσεων του GitHub: η νεότερη, αν είναι νεότερη από την [current]
Release? pickRelease(List<dynamic> releases, String current) {
  Map<String, dynamic>? best;
  String? bestV;
  for (final r in releases.whereType<Map>()) {
    if (r['draft'] == true) continue;
    final m = _tag.firstMatch('${r['tag_name']}');
    if (m == null) continue;
    if (bestV == null || newerVersion(m[1]!, bestV)) {
      bestV = m[1];
      best = r.cast<String, dynamic>();
    }
  }
  if (best == null || bestV == null || !newerVersion(bestV, current)) return null;
  // αν ο χρήστης έχασε ενδιάμεσες εκδόσεις, φαίνονται και οι δικές τους αλλαγές
  final newer = [for (final r in releases.whereType<Map>()) if (r['draft'] != true) (v: _tag.firstMatch('${r['tag_name']}')?[1], body: r['body'])]
      .where((x) => x.v != null && newerVersion(x.v!, current)).toList()
    ..sort((a, b) => newerVersion(a.v!, b.v!) ? -1 : 1);
  final changes = {for (final x in newer) ...changesOf(x.body)}.toList();
  final assets = ((best['assets'] as List?) ?? const []).whereType<Map>().toList();
  Map? find(String name) => assets.where((a) => a['name'] == name).firstOrNull;
  final zipName = 'HomeFlow-Windows-$bestV.zip', apkName = 'HomeFlow-Android-$bestV.apk';
  final zip = find(zipName), sums = find('SHA256SUMS.txt'), apk = find(apkName);
  return Release(bestV, '${best['html_url']}',
      zipName: zip != null ? zipName : null,
      zipUrl: zip?['browser_download_url'] as String?,
      zipSize: (zip?['size'] as num?)?.toInt() ?? 0,
      sumsUrl: sums?['browser_download_url'] as String?,
      apkName: apk != null ? apkName : null,
      apkUrl: apk?['browser_download_url'] as String?,
      changes: changes);
}

/// SHA256SUMS.txt → όνομα αρχείου → αποτύπωμα
Map<String, String> parseSums(String text) {
  final out = <String, String>{};
  for (final line in const LineSplitter().convert(text)) {
    final m = RegExp(r'^([a-fA-F0-9]{64})\s+\*?(.+)$').firstMatch(line.trim());
    if (m != null) out[m[2]!.trim()] = m[1]!.toLowerCase();
  }
  return out;
}

Future<String> sha256File(File f) async => (await sha256.bind(f.openRead()).first).toString();

/// Πού είναι εγκατεστημένη η εφαρμογή και αν μπορούμε να γράψουμε εκεί
({bool ok, String reason, String dir, String exeName}) installTarget(String exePath) {
  final dir = p.dirname(exePath), exeName = p.basename(exePath);
  if (RegExp(r'\\Program Files( \(x86\))?\\', caseSensitive: false).hasMatch('$dir\\')) return (ok: false, reason: 'programfiles', dir: dir, exeName: exeName);
  bool canWrite(String d) {
    try {
      final f = File(p.join(d, '.homeflow-write-test-${DateTime.now().microsecondsSinceEpoch}'))..writeAsStringSync('x');
      f.deleteSync();
      return true;
    } catch (_) {
      return false;
    }
  }
  if (!canWrite(dir) || !canWrite(p.dirname(dir))) return (ok: false, reason: 'readonly', dir: dir, exeName: exeName);
  return (ok: true, reason: '', dir: dir, exeName: exeName);
}

/// Τα δεδομένα ΔΕΝ πρέπει να είναι μέσα στον φάκελο του προγράμματος, γιατί η ενημέρωση τον αντικαθιστά
bool dataInside(String dataDir, String appDir) {
  String norm(String x) => '${p.normalize(p.absolute(x)).toLowerCase()}${Platform.pathSeparator}';
  return norm(dataDir).startsWith(norm(appDir)) || norm(appDir) == norm(dataDir);
}

/// Ημερολόγιο ενημερώσεων: μία γραμμή για κάθε βήμα, για να βρίσκουμε τι έγινε αν κάτι δεν πάει καλά
class UpdateLog {
  UpdateLog(this.file);
  final String file;
  void call(String msg) {
    try {
      File(file).writeAsStringSync('${DateTime.now().toUtc().toIso8601String().substring(0, 19)} [$appVersion] $msg\n', mode: FileMode.append, flush: true);
    } catch (_) {}
  }
}

final _http = HttpClient()..userAgent = 'HomeFlow';

Future<String> _getText(String url) async {
  final req = await _http.getUrl(Uri.parse(url));
  req.headers.set('Accept', 'application/vnd.github+json');
  final res = await req.close();
  if (res.statusCode != 200) throw HttpException('HTTP ${res.statusCode}');
  return utf8.decode(await res.fold<List<int>>([], (a, b) => a..addAll(b)));
}

/// Ο έλεγχος απέτυχε επειδή το GitHub δεν απάντησε (όριο ελέγχων) και όχι επειδή λείπει το ίντερνετ
class GitHubBusy implements Exception {
  const GitHubBusy();
}

/// Οι εκδόσεις του GitHub. Αν το GitHub αρνηθεί (60 έλεγχοι την ώρα ανά σύνδεση),
/// η νεότερη έκδοση βρίσκεται από τη σελίδα «releases/latest», που δεν έχει τέτοιο όριο.
Future<Release?> checkForUpdate({String current = appVersion, String repo = updateRepo}) async {
  try {
    final text = await _getText('https://api.github.com/repos/$repo/releases?per_page=30');
    return pickRelease(jsonDecode(text) as List, current);
  } on HttpException catch (e) {
    if (!RegExp(r'HTTP (403|429)').hasMatch(e.message)) rethrow;
    return _latestFromPage(repo, current);
  }
}

Future<Release?> _latestFromPage(String repo, String current) async {
  final req = await _http.getUrl(Uri.parse('https://github.com/$repo/releases/latest'));
  req.followRedirects = false;
  final res = await req.close();
  await res.drain<void>();
  final tag = tagFromLocation(res.headers.value(HttpHeaders.locationHeader) ?? '');
  if (tag == null) throw const GitHubBusy();
  return releaseFromTag(repo, tag, current);
}

/// «…/releases/tag/v0.2.2» → «0.2.2»
String? tagFromLocation(String loc) => RegExp(r'/releases/tag/v(\d+(?:\.\d+)*)$').firstMatch(loc)?.group(1);

/// Η έκδοση με τα συνηθισμένα ονόματα αρχείων (όπως τα βγάζει το .github/workflows/release.yml)
Release? releaseFromTag(String repo, String v, String current) {
  if (!newerVersion(v, current)) return null;
  final dl = 'https://github.com/$repo/releases/download/v$v';
  return Release(v, 'https://github.com/$repo/releases/tag/v$v',
      zipName: 'HomeFlow-Windows-$v.zip', zipUrl: '$dl/HomeFlow-Windows-$v.zip', sumsUrl: '$dl/SHA256SUMS.txt');
}

Future<void> _download(String url, File to, void Function(int pct) onProgress) async {
  final req = await _http.getUrl(Uri.parse(url));
  final res = await req.close();
  if (res.statusCode != 200) throw HttpException('Το κατέβασμα απέτυχε (HTTP ${res.statusCode}).');
  final total = res.contentLength;
  var got = 0, last = -1;
  final sink = to.openWrite();
  await for (final ch in res) {
    sink.add(ch);
    got += ch.length;
    if (total > 0) {
      final pct = got * 100 ~/ total;
      if (pct != last) { last = pct; onProgress(pct); }
    }
  }
  await sink.close();
}

/// Βρίσκει μέσα στον φάκελο τη νέα εφαρμογή (το zip μπορεί να έχει ή να μην έχει υποφάκελο)
String? findApp(String dir, String exeName, [int depth = 2]) {
  if (File(p.join(dir, exeName)).existsSync()) return dir;
  if (depth <= 0) return null;
  for (final d in Directory(dir).listSync().whereType<Directory>()) {
    final r = findApp(d.path, exeName, depth - 1);
    if (r != null) return r;
  }
  return null;
}

/// Η ενημέρωση στα Windows. [status] δέχεται: downloading/progress/verifying/installing/restarting.
/// Επιστρέφει μήνυμα λάθους ή null (τότε η εφαρμογή κλείνει για να μπει η νέα έκδοση).
Future<String?> downloadAndInstall(Release rel, {required String dataFile, required String backupDir, required UpdateLog log, required void Function(String status, [int pct]) status}) async {
  final target = installTarget(Platform.resolvedExecutable);
  if (!target.ok) return 'Δεν γίνεται αυτόματη ενημέρωση εδώ (${target.reason}). Κατεβάστε τη νέα έκδοση από τη σελίδα.';
  if (!rel.canAutoWindows) return 'Η νέα έκδοση δεν έχει αρχείο για Windows.';
  final work = Directory(p.join(Directory.systemTemp.path, 'homeflow-update-${rel.version}-${DateTime.now().millisecondsSinceEpoch}'));
  log('ξεκινάει η ενημέρωση στην ${rel.version} (${target.dir})');
  Future<T> retry<T>(String what, Future<T> Function() fn, [int times = 3]) async {
    for (var i = 1;; i++) {
      try {
        return await fn();
      } catch (e) {
        if (i >= times) rethrow;
        log('$what: απέτυχε ($e), ξαναδοκιμή ${i + 1}/$times');
        await Future<void>.delayed(Duration(milliseconds: 1500 * i));
      }
    }
  }

  try {
    // 1. αντίγραφο των δεδομένων πριν από οτιδήποτε
    if (File(dataFile).existsSync()) {
      Directory(backupDir).createSync(recursive: true);
      File(dataFile).copySync(p.join(backupDir, 'homeflow-πριν-την-${rel.version}.json'));
    }
    // 2–3. κατέβασμα και έλεγχος αποτυπώματος (αν κοπεί ή χαλάσει, ξανακατεβαίνει)
    work.createSync(recursive: true);
    final zip = File(p.join(work.path, rel.zipName!));
    final sums = parseSums(await retry('αποτυπώματα', () => _getText(rel.sumsUrl!)));
    final want = sums[rel.zipName];
    if (want == null) throw Exception('Η νέα έκδοση δεν έχει αποτύπωμα για τα Windows.');
    await retry('κατέβασμα', () async {
      status('downloading', 0);
      await _download(rel.zipUrl!, zip, (pct) => status('progress', pct));
      status('verifying');
      final got = await sha256File(zip);
      log('κατέβηκε (${zip.lengthSync()} bytes, αποτύπωμα ${got.substring(0, 12)}…, αναμενόμενο ${want.substring(0, 12)}…)');
      if (got != want) throw Exception('Το αρχείο δεν κατέβηκε σωστά (δεν ταιριάζει το αποτύπωμα).');
    });
    // 4. αποσυμπίεση
    status('installing');
    final x = Directory(p.join(work.path, 'x'));
    await retry('αποσυμπίεση', () async {
      if (x.existsSync()) x.deleteSync(recursive: true);
      x.createSync();
      var r = await Process.run('tar', ['-xf', zip.path, '-C', x.path]);
      if (r.exitCode != 0) {
        r = await Process.run('powershell.exe', ['-NoProfile', '-NonInteractive', '-Command', 'Expand-Archive -LiteralPath \$env:HF_ZIP -DestinationPath \$env:HF_DEST -Force'],
            environment: {'HF_ZIP': zip.path, 'HF_DEST': x.path});
      }
      if (r.exitCode != 0) throw Exception('Η αποσυμπίεση απέτυχε. ${r.stderr}');
    });
    try { zip.deleteSync(); } catch (_) {}
    final newPath = findApp(x.path, target.exeName);
    if (newPath == null) throw Exception('Δεν βρέθηκε η νέα εφαρμογή μέσα στο zip.');
    // 5. η νέα έκδοση ολοκληρώνει την αλλαγή αφού κλείσει αυτή
    final arg = base64.encode(utf8.encode(jsonEncode({'pid': pid, 'appPath': target.dir, 'newPath': newPath, 'exeName': target.exeName, 'logFile': log.file})));
    log('η νέα έκδοση είναι έτοιμη, η εφαρμογή κλείνει');
    await Process.start(p.join(newPath, target.exeName), [finishArg, arg], workingDirectory: newPath, mode: ProcessStartMode.detached);
    status('restarting');
    return null;
  } catch (e) {
    log('ΣΦΑΛΜΑ: $e');
    try { work.deleteSync(recursive: true); } catch (_) {}
    return '$e'.replaceFirst('Exception: ', '');
  }
}

bool _alive(int pid) {
  try {
    final r = Process.runSync('tasklist', ['/FI', 'PID eq $pid', '/NH', '/FO', 'CSV']);
    return '${r.stdout}'.contains('"$pid"');
  } catch (_) {
    return false;
  }
}

/// Τρέχει η ΝΕΑ έκδοση από τον προσωρινό φάκελο, χωρίς παράθυρο: βάζει τον εαυτό της στη θέση της παλιάς.
Future<bool> finishUpdate(String arg, {bool Function(int pid)? isAlive, bool Function()? othersRunning, Future<void> Function(String exe)? launch, Duration wait = const Duration(milliseconds: 500)}) async {
  final o = (jsonDecode(utf8.decode(base64.decode(arg))) as Map).cast<String, dynamic>();
  final log = UpdateLog(o['logFile'] as String);
  final appPath = o['appPath'] as String, newPath = o['newPath'] as String, exeName = o['exeName'] as String, oldPid = (o['pid'] as num).toInt();
  final alive = isAlive ?? _alive;
  // Περιμένουμε να ξεκινήσει πράγματι η νέα έκδοση πριν κλείσει αυτό το βοηθητικό πρόγραμμα
  // (αλλιώς το exit(0) στο main μπορεί να την προλάβει και να μην ανοίξει ποτέ).
  final run = launch ?? (String exe) async {
    try {
      await Process.start(exe, [], workingDirectory: p.dirname(exe), mode: ProcessStartMode.detached);
    } catch (e) {
      log('η άμεση εκκίνηση απέτυχε ($e), δοκιμή μέσω Windows');
      await Process.start('cmd', ['/c', 'start', '', exe], workingDirectory: p.dirname(exe), mode: ProcessStartMode.detached);
    }
    log('άνοιξε: $exe');
  };
  final old = '$appPath.παλιό';
  Future<void> tryMany(String what, void Function() fn, [int n = 40]) async {
    for (var i = 1;; i++) {
      try {
        fn();
        return;
      } catch (e) {
        if (i >= n) throw Exception('$what: $e');
        await Future<void>.delayed(wait);
      }
    }
  }

  void copyDir(String from, String to) {
    Directory(to).createSync(recursive: true);
    for (final e in Directory(from).listSync()) {
      final dest = p.join(to, p.basename(e.path));
      if (e is Directory) {
        copyDir(e.path, dest);
      } else if (e is File) {
        e.copySync(dest);
      }
    }
  }

  // Μόνο τα αρχεία του προγράμματος: ό,τι άλλο έχει ο χρήστης στον ίδιο φάκελο (π.χ. αν το αποσυμπίεσε στις Λήψεις) δεν αγγίζεται
  List<FileSystemEntity> ours(String dir) => programFiles(dir, newPath, exeName);
  void copyOurs(String from, String to) {
    Directory(to).createSync(recursive: true);
    for (final e in ours(from)) {
      final dest = p.join(to, p.relative(e.path, from: from));
      if (e is Directory) { copyDir(e.path, dest); } else if (e is File) { File(dest).parent.createSync(recursive: true); e.copySync(dest); }
    }
  }

  void empty(String dir) { for (final e in ours(dir)) { e.deleteSync(recursive: true); } }

  // Μία ενημέρωση τη φορά (αν πατηθεί δύο φορές, η δεύτερη σταματά εδώ)
  final lock = File('$appPath.ενημέρωση');
  try {
    if (lock.existsSync() && DateTime.now().difference(lock.lastModifiedSync()) > const Duration(minutes: 10)) lock.deleteSync();
    lock.createSync(exclusive: true);
  } catch (_) {
    log('γίνεται ήδη ενημέρωση· αυτή η δεύτερη προσπάθεια σταματά');
    return false;
  }
  try {
    log('ολοκλήρωση: αναμονή να κλείσει η παλιά έκδοση');
    for (var i = 0; i < 120 && alive(oldPid); i++) { await Future<void>.delayed(wait); }
    // και κάθε άλλο HomeFlow που τρέχει από τον ίδιο φάκελο (κρατά κλειδωμένα τα αρχεία του)
    final others = othersRunning ?? () => _runningFrom(appPath, exeName);
    var open = others();
    for (var i = 0; i < 60 && open; i++) { await Future<void>.delayed(wait); open = others(); }
    if (open) {
      log('ΔΕΝ έγινε η ενημέρωση: το NIKOnomy είναι ακόμα ανοιχτό σε άλλο παράθυρο. Κλείστε το και πατήστε ξανά «Ενημέρωση τώρα». Δεν άλλαξε τίποτα.');
      return false;
    }
    await Future<void>.delayed(wait * 2);
    return await _replace(log, appPath, newPath, exeName, old, run, tryMany, copyDir, copyOurs, empty);
  } finally {
    try { lock.deleteSync(); } catch (_) {}
  }
}

/// Όσα μέσα στον [dir] ανήκουν στο πρόγραμμα: το exe, τα dll και ό,τι έχει και η νέα έκδοση ([newPath]) στην ίδια θέση.
/// Ο φάκελος «data» ελέγχεται κομμάτι κομμάτι, γιατί με αυτό το όνομα μπορεί να έχει και ο χρήστης δικό του.
List<FileSystemEntity> programFiles(String dir, String newPath, String exeName) {
  bool inNew(String rel) => FileSystemEntity.typeSync(p.join(newPath, rel)) != FileSystemEntityType.notFound;
  final out = <FileSystemEntity>[];
  for (final e in Directory(dir).listSync()) {
    final name = p.basename(e.path);
    if (e is Directory && name == 'data') {
      out.addAll(e.listSync().where((x) => const {'app.so', 'icudtl.dat', 'flutter_assets'}.contains(p.basename(x.path)) || inNew(p.join('data', p.basename(x.path)))));
    } else if (name == exeName || inNew(name) || (e is File && p.extension(name).toLowerCase() == '.dll')) {
      out.add(e);
    }
  }
  return out;
}

/// Τρέχει HomeFlow από αυτόν τον φάκελο; (εκτός από αυτό το βοηθητικό πρόγραμμα)
bool _runningFrom(String appPath, String exeName) {
  if (!Platform.isWindows) return false;
  try {
    final name = p.basenameWithoutExtension(exeName).replaceAll("'", "''");
    final dir = appPath.replaceAll("'", "''");
    final r = Process.runSync('powershell', ['-NoProfile', '-Command',
        "@(Get-Process -Name '$name' -ErrorAction SilentlyContinue | Where-Object { \$_.Id -ne $pid -and \$_.Path -and \$_.Path.StartsWith('$dir\\', [StringComparison]::OrdinalIgnoreCase) }).Count"]);
    return (int.tryParse('${r.stdout}'.trim()) ?? 0) > 0;
  } catch (_) {
    return false;
  }
}

Future<bool> _replace(UpdateLog log, String appPath, String newPath, String exeName, String old, Future<void> Function(String) run,
    Future<void> Function(String, void Function(), [int]) tryMany, void Function(String, String) copyDir, void Function(String, String) copyOurs, void Function(String) empty) async {
  var touched = false;
  try {
    await tryMany('αντίγραφο παλιάς έκδοσης', () { if (Directory(old).existsSync()) Directory(old).deleteSync(recursive: true); copyOurs(appPath, old); }, 10);
    touched = true;
    await tryMany('άδειασμα φακέλου', () => empty(appPath));
    await tryMany('αντιγραφή νέας έκδοσης', () => copyDir(newPath, appPath), 10);
    if (!File(p.join(appPath, exeName)).existsSync()) throw Exception('η νέα έκδοση δεν αντιγράφηκε σωστά');
    log('η νέα έκδοση μπήκε');
    await run(p.join(appPath, exeName));
    try { Directory(old).deleteSync(recursive: true); } catch (e) { log('δεν σβήστηκε η παλιά: $e'); }
    return true;
  } catch (e) {
    log('ΣΦΑΛΜΑ στην ολοκλήρωση: $e');
    if (touched) {
      try {
        await tryMany('επαναφορά', () { empty(appPath); copyDir(old, appPath); }, 20);
        log('επαναφορά παλιάς έκδοσης');
        try { Directory(old).deleteSync(recursive: true); } catch (_) {}
      } catch (e2) {
        log('ΔΕΝ έγινε επαναφορά: $e2 — η παλιά έκδοση είναι στο $old');
        await run(p.join(old, exeName));
        return false;
      }
    }
    await run(p.join(appPath, exeName));
    return false;
  }
}

/// Σβήνει ό,τι έμεινε από παλιές ενημερώσεις που δεν ολοκληρώθηκαν
void cleanOldUpdates(UpdateLog log) {
  try {
    for (final e in Directory.systemTemp.listSync().whereType<Directory>()) {
      if (!p.basename(e.path).startsWith('homeflow-update-')) continue;
      if (DateTime.now().difference(e.statSync().modified).inHours < 1) continue;
      try {
        e.deleteSync(recursive: true);
        log('σβήστηκε παλιός φάκελος ενημέρωσης: ${p.basename(e.path)}');
      } catch (_) {}
    }
  } catch (_) {}
}

/// Windows: το NIKOnomy στο μενού Έναρξη (αντί για το παλιό «HomeFlow») και ανανέωση των συντομεύσεων που δείχνουν σε αυτό
/// (επιφάνεια εργασίας, Έναρξη, γραμμή εργασιών), ώστε να ανοίγουν σωστά και να έχουν το σωστό εικονίδιο.
Future<int> fixShortcuts(UpdateLog log) async {
  if (!Platform.isWindows) return 0;
  const script = r'''
$ErrorActionPreference = 'SilentlyContinue'
$exe = $env:HF_EXE; $ws = New-Object -ComObject WScript.Shell; $n = 0
$start = Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs'
$dirs = @([Environment]::GetFolderPath('Desktop'), $start, (Join-Path $env:APPDATA 'Microsoft\Internet Explorer\Quick Launch\User Pinned\TaskBar'), (Join-Path $env:APPDATA 'Microsoft\Internet Explorer\Quick Launch\User Pinned\StartMenu'))
function Fix($lnk) { $s = $ws.CreateShortcut($lnk); $s.TargetPath = $exe; $s.WorkingDirectory = (Split-Path $exe); $s.IconLocation = "$exe,0"; $s.Description = 'NIKOnomy – όλα τα οικονομικά σας σε τάξη'; $s.Save(); $script:n++ }
# Δική μας είναι μόνο όποια συντόμευση ανοίγει ΑΥΤΗ την εφαρμογή ή ένα HomeFlow που δεν υπάρχει πια.
# Αν στον υπολογιστή υπάρχει και άλλο HomeFlow (π.χ. το παλιό), οι συντομεύσεις του δεν αλλάζουν.
function Ours($t) { if (-not $t) { return $false }
  if ($t -eq $exe -or $t.StartsWith((Split-Path $exe) + '.παλιό\', [StringComparison]::OrdinalIgnoreCase)) { return $true }
  return ((Split-Path $t -Leaf) -match '^homeflow[^\\/]*\.exe$' -and -not (Test-Path -LiteralPath $t)) }
Fix (Join-Path $start 'NIKOnomy.lnk')
$oldLnk = Join-Path $start 'HomeFlow.lnk'
if ((Test-Path -LiteralPath $oldLnk) -and (Ours $ws.CreateShortcut($oldLnk).TargetPath)) { Remove-Item -LiteralPath $oldLnk }
foreach ($d in $dirs) { if (-not (Test-Path -LiteralPath $d)) { continue }
  foreach ($f in Get-ChildItem -LiteralPath $d -Filter *.lnk) { if ($f.FullName -eq (Join-Path $start 'NIKOnomy.lnk')) { continue }
    if (Ours $ws.CreateShortcut($f.FullName).TargetPath) { Fix $f.FullName } } }
# στην επιφάνεια εργασίας αλλάζει και το όνομα της συντόμευσης (όχι στις καρφιτσωμένες, γιατί ξεκαρφιτσώνονται)
$desk = [Environment]::GetFolderPath('Desktop'); $new = Join-Path $desk 'NIKOnomy.lnk'
foreach ($f in @(Get-ChildItem -LiteralPath $desk -Filter '*.lnk')) {
  if ($f.BaseName -match '^homeflow' -and $ws.CreateShortcut($f.FullName).TargetPath -eq $exe -and -not (Test-Path -LiteralPath $new)) { Rename-Item -LiteralPath $f.FullName -NewName 'NIKOnomy.lnk' } }
Start-Process ie4uinit.exe -ArgumentList '-show' -WindowStyle Hidden
Write-Output $n
''';
  try {
    final r = await Process.run('powershell.exe', ['-NoProfile', '-NonInteractive', '-Command', script], environment: {'HF_EXE': Platform.resolvedExecutable});
    final n = int.tryParse('${r.stdout}'.trim()) ?? 0;
    log('συντομεύσεις: ανανεώθηκαν $n');
    return n;
  } catch (e) {
    log('συντομεύσεις: $e');
    return 0;
  }
}
