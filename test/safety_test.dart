// Ασφάλεια δεδομένων και κλείδωμα: τι γίνεται όταν κάτι πάει στραβά. Μόνο ψεύτικα δεδομένα.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:homeflow/app/state.dart';
import 'package:homeflow/core/format.dart';
import 'package:homeflow/data/storage.dart';
import 'package:homeflow/main.dart';
import 'package:homeflow/ui/forms.dart';
import 'package:homeflow/ui/pages/start_screens.dart';

void main() {
  setUpAll(() async {
    clock = () => DateTime(2026, 12, 12, 10);
    await (FontLoader('Commissioner')..addFont(rootBundle.load('assets/fonts/Commissioner.ttf'))).load();
  });

  Directory tmp() {
    final dir = Directory.systemTemp.createTempSync('hf-safe-');
    addTearDown(() { try { dir.deleteSync(recursive: true); } catch (_) {} });
    return dir;
  }

  testWidgets('το κλείδωμα σκεπάζει και τη φόρμα που είναι ανοιχτή, και μετά η φόρμα είναι όπως ήταν', (t) async {
    t.view.physicalSize = const Size(400, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final app = AppState(Storage.at(tmp().path));
    await t.runAsync(() async { await app.init(timers: false); await app.startFresh(); await app.setPin('2580'); });
    await t.pumpWidget(HomeFlowApp(app: app));
    await t.pump(const Duration(seconds: 1));
    app.hooks!.openTx('expense');
    await t.pump(const Duration(seconds: 1));
    await t.enterText(find.byType(TextField).first, '45');
    app.lockNow();
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(LockScreen), findsOneWidget);
    expect(find.byType(TxForm), findsNothing, reason: 'η φόρμα δεν πρέπει να φαίνεται όσο είναι κλειδωμένο');
    await t.runAsync(() => app.unlock('2580'));
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(LockScreen), findsNothing);
    expect(find.text('45'), findsOneWidget);
    await t.pump(const Duration(seconds: 6));
  });

  test('δύο επαναφορές την ίδια μέρα: κρατιούνται και τα δύο προηγούμενα', () async {
    final app = AppState(Storage.at(tmp().path));
    await app.init(timers: false);
    await app.startFresh();
    final a = jsonDecode(jsonEncode(app.db!.data)) as Map<String, dynamic>;
    app.db!.settings['callMe'] = 'πρώτα';
    await app.persist();
    await app.replaceData(jsonDecode(jsonEncode(a)) as Map<String, dynamic>, 'α');
    await app.replaceData(jsonDecode(jsonEncode(a)) as Map<String, dynamic>, 'β');
    final kept = Directory(app.storage.backupDir).listSync().whereType<File>().where((f) => f.path.contains('πριν-την-επαναφορά')).toList();
    expect(kept.length, 2);
    expect(kept.any((f) => f.readAsStringSync().contains('πρώτα')), isTrue);
  });

  for (final bad in ['{"app": "HomeF', '{"app":"HomeFlow"}']) {
    test('χαλασμένο αρχείο δεν χάνεται με το «Νέο αρχείο»: $bad', () async {
      final s = Storage.at(tmp().path);
      File(s.dataFile)..createSync(recursive: true)..writeAsStringSync(bad);
      // υπάρχει ήδη αντίγραφο της ημέρας, άρα το χαλασμένο δεν θα κρατιόταν από εκεί
      File('${s.backupDir}/homeflow-${DateTime.now().toUtc().toIso8601String().substring(0, 10)}.json')..createSync(recursive: true)..writeAsStringSync('{}');
      final app = AppState(s);
      await app.init(timers: false);
      expect(app.db, isNull);
      expect(app.loadError, isNotNull);
      await app.startFresh();
      expect(Directory(s.dataDir).listSync(recursive: true).whereType<File>().any((f) => f.readAsStringSync() == bad), isTrue);
    });
  }

  test('χαλασμένο αρχείο: η επαναφορά από αντίγραφο φέρνει τα στοιχεία και κρατάει το χαλασμένο', () async {
    final s = Storage.at(tmp().path);
    final first = AppState(s);
    await first.init(timers: false);
    await first.startFresh();
    first.db!.settings['callMe'] = 'Δοκιμή';
    await first.persist();
    await first.persist(); // το αντίγραφο της ημέρας κρατάει ό,τι ήταν ήδη γραμμένο
    File('${s.backupDir}/homeflow-2026-12-11.json').writeAsStringSync(File(s.dataFile).readAsStringSync());
    File(s.dataFile).writeAsStringSync('{"app": "Home');
    final app = AppState(s);
    await app.init(timers: false);
    expect(app.loadError, isNotNull);
    expect(await app.restoreFrom(s.listBackups().firstWhere((f) => f.path.contains('2026-12-11'))), isNull);
    expect(app.db!.settings['callMe'], 'Δοκιμή');
    expect(app.loadError, isNull);
    expect(Directory(s.backupDir).listSync().any((f) => f.path.contains('δεν-διαβαζόταν')), isTrue);
  });

  test('PIN: μετά από 8 λάθη περιμένει, ακόμα κι αν ξανανοίξει η εφαρμογή', () async {
    final app = AppState(Storage.at(tmp().path));
    await app.init(timers: false);
    await app.startFresh();
    await app.setPin('2580');
    app.lockNow();
    for (var i = 0; i < 8; i++) { expect(await app.unlock('9999'), isFalse); }
    expect(await app.unlock('2580'), isFalse, reason: 'πολλές λάθος προσπάθειες');
    final again = AppState(app.storage);
    await again.init(timers: false);
    expect(await again.unlock('2580'), isFalse);
    clock = () => DateTime(2026, 12, 12, 10, 11);
    expect(await again.unlock('2580'), isTrue);
    clock = () => DateTime(2026, 12, 12, 10);
  });
}
