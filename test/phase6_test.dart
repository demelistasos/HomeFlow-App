// Φάση 6: αυτόματη ενημέρωση (Windows) — επιλογή έκδοσης, αποτυπώματα, αλλαγή φακέλου με επαναφορά
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:homeflow/app/updater.dart';
import 'package:homeflow/core/format.dart';
import 'package:homeflow/data/db.dart';
import 'package:homeflow/data/model.dart';
import 'package:homeflow/data/notify_plan.dart';
import 'package:homeflow/data/reminders.dart';
import 'package:path/path.dart' as p;

void main() {
  test('νεότερη έκδοση', () {
    expect(newerVersion('0.2.10', '0.2.9'), isTrue);
    expect(newerVersion('0.2.0', '0.1.99'), isTrue);
    expect(newerVersion('0.2', '0.2.0'), isFalse);
    expect(newerVersion('0.1.5', '0.2.0'), isFalse);
  });

  test('διαλέγει τη νεότερη έκδοση και τα αρχεία της', () {
    final rel = [
      {'tag_name': 'v0.2.3', 'html_url': 'u3', 'assets': []},
      {'tag_name': 'v0.2.12', 'html_url': 'u12', 'draft': true, 'assets': []},
      {
        'tag_name': 'v0.2.11', 'html_url': 'u11',
        'assets': [
          {'name': 'HomeFlow-Windows-0.2.11.zip', 'browser_download_url': 'zip', 'size': 123},
          {'name': 'HomeFlow-Android-0.2.11.apk', 'browser_download_url': 'apk'},
          {'name': 'SHA256SUMS.txt', 'browser_download_url': 'sums'},
        ],
      },
      {'tag_name': 'nightly', 'assets': []},
    ];
    final r = pickRelease(rel, '0.2.4')!;
    expect(r.version, '0.2.11');
    expect(r.url, 'u11');
    expect(r.zipUrl, 'zip');
    expect(r.zipSize, 123);
    expect(r.sumsUrl, 'sums');
    expect(r.apkUrl, 'apk');
    expect(r.canAutoWindows, isTrue);
    expect(pickRelease(rel, '0.2.11'), isNull);
    expect(pickRelease([{'tag_name': 'v0.3.0', 'html_url': 'x', 'assets': []}], '0.2.0')!.canAutoWindows, isFalse);
  });

  test('«τι άλλαξε»: μόνο οι γραμμές «- », και από τις ενδιάμεσες εκδόσεις, νεότερες πρώτες', () {
    final rel = [
      {'tag_name': 'v0.2.9', 'html_url': 'u', 'body': '- Δύο\n- Ένα\n\nWindows: κείμενο', 'assets': []},
      {'tag_name': 'v0.2.10', 'html_url': 'u', 'body': '- Τρία\r\n- Δύο\r\n', 'assets': []},
      {'tag_name': 'v0.2.8', 'html_url': 'u', 'body': '- Παλιό', 'assets': []},
      {'tag_name': 'v0.2.11', 'html_url': 'u', 'draft': true, 'body': '- Πρόχειρο', 'assets': []},
    ];
    expect(pickRelease(rel, '0.2.8')!.changes, ['Τρία', 'Δύο', 'Ένα']);
    expect(pickRelease(rel, '0.2.9')!.changes, ['Τρία', 'Δύο']);
    expect(changesOf(null), isEmpty);
    expect(changesOf('Νέα έκδοση του HomeFlow.'), isEmpty);
  });

  test('ώρες ειδοποιήσεων: 9 το πρωί αν δεν έχουν οριστεί, αλλιώς με σειρά και χωρίς λάθη', () {
    final db = Db(normalize(defaultData()));
    expect(db.noticeTimes, ['09:00']);
    db.noticeTimes = ['20:30', '08:15', '20:30'];
    expect(db.noticeTimes, ['08:15', '20:30']);
    db.settings['notifyTimes'] = ['25:00', 'x', null, '07:00'];
    expect(db.noticeTimes, ['07:00']);
    db.settings['notifyTimes'] = <String>[];
    expect(db.noticeTimes, ['09:00']);
  });

  test('όταν το GitHub δεν απαντά: η νεότερη έκδοση από τη σελίδα releases/latest', () {
    expect(tagFromLocation('https://github.com/x/y/releases/tag/v0.2.12'), '0.2.12');
    expect(tagFromLocation('https://github.com/x/y/releases'), isNull);
    final r = releaseFromTag('x/y', '0.2.12', '0.2.4')!;
    expect(r.zipUrl, 'https://github.com/x/y/releases/download/v0.2.12/HomeFlow-Windows-0.2.12.zip');
    expect(r.sumsUrl, 'https://github.com/x/y/releases/download/v0.2.12/SHA256SUMS.txt');
    expect(r.canAutoWindows, isTrue);
    expect(releaseFromTag('x/y', '0.2.4', '0.2.4'), isNull);
  });

  test('οι νέες εκδόσεις έρχονται από τον χώρο του Stilvon Apps', () => expect(updateRepo, 'stilvonapps/nikonomy'));

  test('αποτυπώματα SHA256SUMS.txt', () {
    final h = 'a' * 64, h2 = 'B' * 64;
    expect(parseSums('$h  HomeFlow-Windows-0.2.1.zip\r\n$h2 *HomeFlow-Android-0.2.1.apk\nσκουπίδια'), {
      'HomeFlow-Windows-0.2.1.zip': h,
      'HomeFlow-Android-0.2.1.apk': 'b' * 64,
    });
  });

  test('τα δεδομένα δεν πρέπει να είναι μέσα στο πρόγραμμα', () {
    expect(dataInside(r'C:\Apps\HomeFlow\data', r'C:\Apps\HomeFlow'), isTrue);
    expect(dataInside(r'C:\Apps\HomeFlow', r'C:\Apps\HomeFlow'), isTrue);
    expect(dataInside(r'C:\Users\x\Documents\HomeFlow', r'C:\Apps\HomeFlow'), isFalse);
  }, skip: !Platform.isWindows);

  group('ολοκλήρωση ενημέρωσης', () {
    late Directory tmp;
    setUp(() => tmp = Directory.systemTemp.createTempSync('hf-upd-'));
    tearDown(() => tmp.deleteSync(recursive: true));

    String arg(String app, String neu) => base64.encode(utf8.encode(jsonEncode({'pid': 999999, 'appPath': app, 'newPath': neu, 'exeName': 'HomeFlow.exe', 'logFile': p.join(tmp.path, 'log.txt')})));

    test('η νέα έκδοση μπαίνει στη θέση της παλιάς (ο φάκελος δεν μετονομάζεται)', () async {
      final app = Directory(p.join(tmp.path, 'HomeFlow'))..createSync();
      File(p.join(app.path, 'HomeFlow.exe')).writeAsStringSync('old');
      File(p.join(app.path, 'old-only.dll')).writeAsStringSync('x');
      final neu = Directory(p.join(tmp.path, 'x', 'HomeFlow'))..createSync(recursive: true);
      File(p.join(neu.path, 'HomeFlow.exe')).writeAsStringSync('new');
      Directory(p.join(neu.path, 'data')).createSync();
      File(p.join(neu.path, 'data', 'app.so')).writeAsStringSync('so');
      expect(findApp(p.join(tmp.path, 'x'), 'HomeFlow.exe'), neu.path);
      String? launched;
      final ok = await finishUpdate(arg(app.path, neu.path), isAlive: (_) => false, launch: (e) async => launched = e, wait: Duration.zero);
      expect(ok, isTrue);
      expect(File(p.join(app.path, 'HomeFlow.exe')).readAsStringSync(), 'new');
      expect(File(p.join(app.path, 'data', 'app.so')).existsSync(), isTrue);
      expect(File(p.join(app.path, 'old-only.dll')).existsSync(), isFalse);
      expect(Directory('${app.path}.παλιό').existsSync(), isFalse);
      expect(launched, p.join(app.path, 'HomeFlow.exe'));
      expect(File(p.join(tmp.path, 'log.txt')).readAsStringSync(), contains('η νέα έκδοση μπήκε'));
    });

    for (final broken in [false, true]) {
      test('δικά του αρχεία δίπλα στο πρόγραμμα μένουν${broken ? ', και όταν η ενημέρωση αποτύχει' : ''}', () async {
        final app = Directory(p.join(tmp.path, 'Λήψεις'))..createSync();
        final neu = Directory(p.join(tmp.path, 'x'))..createSync();
        for (final d in [app, neu]) {
          Directory(p.join(d.path, 'data', 'flutter_assets')).createSync(recursive: true);
          File(p.join(d.path, 'data', 'app.so')).writeAsStringSync(d == app ? 'old' : 'new');
          if (d == app || !broken) File(p.join(d.path, 'HomeFlow.exe')).writeAsStringSync(d == app ? 'old' : 'new');
        }
        File(p.join(app.path, 'data', 'flutter_assets', 'παλιό.png')).writeAsStringSync('old');
        final mine = ['φορολογική.pdf', p.join('Φωτογραφίες', 'α.jpg'), p.join('data', 'δικό μου.xlsx')];
        for (final f in mine) { File(p.join(app.path, f))..createSync(recursive: true)..writeAsStringSync('δικό μου'); }
        final ok = await finishUpdate(arg(app.path, neu.path), isAlive: (_) => false, launch: (e) async {}, wait: Duration.zero);
        expect(ok, !broken);
        for (final f in mine) { expect(File(p.join(app.path, f)).readAsStringSync(), 'δικό μου'); }
        expect(File(p.join(app.path, 'HomeFlow.exe')).readAsStringSync(), broken ? 'old' : 'new');
        expect(File(p.join(app.path, 'data', 'app.so')).readAsStringSync(), broken ? 'old' : 'new');
        expect(File(p.join(app.path, 'data', 'flutter_assets', 'παλιό.png')).existsSync(), broken);
        expect(Directory('${app.path}.παλιό').existsSync(), isFalse);
      });
    }

    test('αν η νέα έκδοση είναι χαλασμένη, επανέρχεται η παλιά', () async {
      final app = Directory(p.join(tmp.path, 'HomeFlow'))..createSync();
      File(p.join(app.path, 'HomeFlow.exe')).writeAsStringSync('old');
      final neu = Directory(p.join(tmp.path, 'x'))..createSync(); // χωρίς HomeFlow.exe
      File(p.join(neu.path, 'other.txt')).writeAsStringSync('?');
      String? launched;
      final ok = await finishUpdate(arg(app.path, neu.path), isAlive: (_) => false, launch: (e) async => launched = e, wait: Duration.zero);
      expect(ok, isFalse);
      expect(File(p.join(app.path, 'HomeFlow.exe')).readAsStringSync(), 'old');
      expect(File(p.join(app.path, 'other.txt')).existsSync(), isFalse);
      expect(launched, p.join(app.path, 'HomeFlow.exe'));
      expect(File(p.join(tmp.path, 'log.txt')).readAsStringSync(), contains('επαναφορά παλιάς έκδοσης'));
    });

    test('αν μένει ανοιχτό άλλο HomeFlow, δεν πειράζει τίποτα', () async {
      final app = Directory(p.join(tmp.path, 'HomeFlow'))..createSync();
      File(p.join(app.path, 'HomeFlow.exe')).writeAsStringSync('old');
      final neu = Directory(p.join(tmp.path, 'x'))..createSync();
      File(p.join(neu.path, 'HomeFlow.exe')).writeAsStringSync('new');
      String? launched;
      final ok = await finishUpdate(arg(app.path, neu.path), isAlive: (_) => false, othersRunning: () => true, launch: (e) async => launched = e, wait: Duration.zero);
      expect(ok, isFalse);
      expect(File(p.join(app.path, 'HomeFlow.exe')).readAsStringSync(), 'old');
      expect(Directory('${app.path}.παλιό').existsSync(), isFalse);
      expect(launched, isNull);
      expect(File('${app.path}.ενημέρωση').existsSync(), isFalse); // η κλειδαριά φεύγει
      expect(File(p.join(tmp.path, 'log.txt')).readAsStringSync(), contains('ακόμα ανοιχτό'));
    });

    test('δεύτερη ταυτόχρονη ενημέρωση σταματά', () async {
      final app = Directory(p.join(tmp.path, 'HomeFlow'))..createSync();
      File(p.join(app.path, 'HomeFlow.exe')).writeAsStringSync('old');
      File('${app.path}.ενημέρωση').writeAsStringSync('');
      final neu = Directory(p.join(tmp.path, 'x'))..createSync();
      File(p.join(neu.path, 'HomeFlow.exe')).writeAsStringSync('new');
      final ok = await finishUpdate(arg(app.path, neu.path), isAlive: (_) => false, othersRunning: () => false, launch: (e) async {}, wait: Duration.zero);
      expect(ok, isFalse);
      expect(File(p.join(app.path, 'HomeFlow.exe')).readAsStringSync(), 'old');
      expect(File(p.join(tmp.path, 'log.txt')).readAsStringSync(), contains('γίνεται ήδη ενημέρωση'));
    });
  });

  test('ειδοποιήσεις: μία τη μέρα, για σήμερα και σε 2 μέρες, μόνο από τα ανοιχτά', () {
    clock = () => DateTime(2026, 12, 12, 12);
    final db = Db(normalize(jsonDecode(File('test/parity/fixture.json').readAsStringSync()) as Map))..generateRecurring();
    final plan = db.notificationPlan();
    expect(plan, isNotEmpty);
    final days = plan.map((n) => n.day).toList();
    expect(days.toSet().length, days.length); // μία τη μέρα
    expect(days.first.compareTo('2026-12-12') >= 0, isTrue);
    expect(days.last.compareTo(shiftDay('2026-12-12', 45)) < 0, isTrue);
    for (final n in plan) {
      expect(n.title, matches(RegExp(r'^(Σήμερα|Σε 2 μέρες): ')));
      expect(n.body, isNotEmpty);
      // ό,τι λέει «σήμερα» υπάρχει πράγματι εκείνη τη μέρα στο ημερολόγιο και δεν έχει γίνει
      final d = parseDay(n.day);
      final ev = (db.calEvents(d.year, d.month)[d.day] ?? []).where((e) => e.cls != 'ok');
      expect(n.title.startsWith('Σήμερα'), ev.isNotEmpty, reason: n.day);
    }
  });
}
