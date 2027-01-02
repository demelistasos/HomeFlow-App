// Ξεκίνημα από την αρχή: αδειάζει μόνο αυτή η συσκευή, αφού κρατηθεί αντίγραφο. Μόνο ψεύτικα δεδομένα.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:homeflow/app/state.dart';
import 'package:homeflow/core/format.dart';
import 'package:homeflow/data/storage.dart';
import 'package:homeflow/main.dart';
import 'package:homeflow/ui/pages/settings_page.dart';
import 'package:homeflow/ui/pages/start_screens.dart';
import 'package:path/path.dart' as p;

void main() {
  setUpAll(() async {
    clock = () => DateTime(2026, 12, 12, 10);
    await (FontLoader('Commissioner')..addFont(rootBundle.load('assets/fonts/Commissioner.ttf'))).load();
    if (Platform.environment['SHOTS'] != null) await (FontLoader('MaterialIcons')..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });

  Directory tmp() {
    final dir = Directory.systemTemp.createTempSync('hf-reset-');
    addTearDown(() { try { dir.deleteSync(recursive: true); } catch (_) {} });
    return dir;
  }

  Future<AppState> filled(Storage s) async {
    File(s.dataFile)..createSync(recursive: true)..writeAsStringSync(File('test/parity/fixture.json').readAsStringSync());
    final app = AppState(s);
    await app.init(timers: false);
    return app;
  }

  Map<String, dynamic> stuff(AppState app) => (jsonDecode(jsonEncode(app.db!.data)) as Map<String, dynamic>)..remove('savedAt');

  test('αδειάζει, και η επαναφορά τα φέρνει όλα πίσω ίδια', () async {
    final s = Storage.at(tmp().path), app = await filled(s);
    File(s.attPath('α.pdf'))..createSync(recursive: true)..writeAsStringSync('x');
    final before = stuff(app);
    expect(await app.resetAll(), isNull);
    expect(app.db, isNull);
    expect(File(s.dataFile).existsSync(), isFalse);
    expect(File(s.attPath('α.pdf')).existsSync(), isTrue);

    // και μετά από κλείσιμο της εφαρμογής: πρώτη οθόνη, και μετά καθαρό αρχείο
    final again = AppState(s);
    await again.init(timers: false);
    expect(again.db, isNull);
    expect(again.loadError, isNull);
    await again.startFresh();
    expect(again.db!.transactions, isEmpty);
    expect(again.db!.tenants, isEmpty);

    expect(await again.restoreFrom(s.listResets().single.file), isNull);
    expect(stuff(again), equals(before));
  });

  test('οριστικά: φεύγουν και αντίγραφα, συνημμένα, συνόψεις, αλλά όχι ξένα αρχεία', () async {
    final s = Storage.at(tmp().path), app = await filled(s);
    await app.persist();
    s.keepBeforeReplace();
    expect(s.addAttachments([(name: 'α.pdf', bytes: [1])]).error, isNull);
    s.archiveMonth([1], '2026-11.pdf');
    final mine = File('${s.attDir}/δικό μου.txt')..writeAsStringSync('x'), other = File('${s.dataDir}/άλλο.txt')..writeAsStringSync('x');
    expect(s.listBackups(), isNotEmpty);
    expect(await app.resetAll(everything: true), isNull);
    expect(app.db, isNull);
    expect(File(s.dataFile).existsSync(), isFalse);
    expect(s.listResets(), isEmpty);
    expect([for (final f in Directory(s.dataDir).listSync(recursive: true).whereType<File>()) p.basename(f.path)]..sort(), ['άλλο.txt', 'δικό μου.txt']..sort());
    expect((mine.existsSync(), other.existsSync()), (true, true));
    await app.startFresh();
    expect(app.db!.transactions, isEmpty);
  });

  test('δύο φορές στο ίδιο λεπτό: κρατιούνται και τα δύο αντίγραφα', () async {
    final s = Storage.at(tmp().path), app = await filled(s);
    await app.resetAll();
    await app.startFresh();
    await app.resetAll();
    expect(s.listResets().length, 2);
    expect(jsonDecode(s.listResets().first.file.readAsStringSync())['transactions'], isEmpty, reason: 'το νεότερο πρώτο');
  });

  test('αποθήκευση που περίμενε δεν ξαναφέρνει τα παλιά', () async {
    final s = Storage.at(tmp().path), app = await filled(s);
    final r = app.resetAll();
    app.changed();
    await r;
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(File(s.dataFile).existsSync(), isFalse);
  });

  test('αν δεν γίνεται αντίγραφο, δεν σβήνεται τίποτα', () async {
    final s = Storage.at(tmp().path), app = await filled(s);
    if (Directory(s.backupDir).existsSync()) Directory(s.backupDir).deleteSync(recursive: true);
    File(s.backupDir).writeAsStringSync('αρχείο στη θέση του φακέλου');
    expect(await app.resetAll(), contains('Δεν άδειασε'));
    expect(app.db, isNotNull);
    expect(File(s.dataFile).existsSync(), isTrue);
  });

  test('η επαναφορά αντιγράφου με PIN ζητάει το PIN', () async {
    final s = Storage.at(tmp().path), app = await filled(s);
    await app.setPin('2580');
    await app.resetAll();
    expect(app.locked, isFalse);
    await app.restoreFrom(s.listResets().single.file);
    expect(app.locked, isTrue);
  });

  final shots = Platform.environment['SHOTS'];
  for (final (size, withPin) in const [(Size(320, 640), true), (Size(400, 860), false), (Size(1440, 900), false)]) {
    testWidgets('από τις Ρυθμίσεις ${size.width.toInt()}', (t) async {
      t.view.physicalSize = size * 2;
      t.view.devicePixelRatio = 2;
      addTearDown(t.view.reset);
      Future<void> shot(String n) async {
        if (shots != null) await expectLater(find.byType(HomeFlowApp), matchesGoldenFile('$shots/$n-${size.width.toInt()}.png'));
      }
      late AppState app;
      await t.runAsync(() async { app = await filled(Storage.at(tmp().path)); if (withPin) { await app.setPin('2580'); await app.persist(); } });
      await t.pumpWidget(HomeFlowApp(app: app));
      app.go('settings', tab: 'data');
      await t.pump(const Duration(seconds: 1));
      final open = find.text('Εκκαθάριση δεδομένων…');
      await t.scrollUntilVisible(open, 300, scrollable: find.descendant(of: find.byType(SettingsPage), matching: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down)).first);
      await t.ensureVisible(open);
      await t.pump(const Duration(milliseconds: 400));
      await shot('panel');
      await t.tap(open);
      await t.pump(const Duration(seconds: 1));
      expect(t.takeException(), isNull);
      final yes = find.widgetWithText(FilledButton, 'Εκκαθάριση');
      if (withPin) {
        await t.enterText(find.byType(TextField).last, '1111');
        await t.runAsync(() async { await t.tap(yes); await Future<void>.delayed(const Duration(seconds: 2)); });
        await t.pump(const Duration(milliseconds: 400));
        expect(find.text('Λάθος PIN.'), findsOneWidget);
        expect(app.db, isNotNull);
        await t.enterText(find.byType(TextField).last, '2580');
      } else {
        expect(t.widget<FilledButton>(yes).onPressed, isNull, reason: 'χωρίς το τικ δεν προχωράει');
        final everything = find.textContaining('Να σβηστούν και τα αντίγραφα');
        await t.ensureVisible(everything);
        await t.tap(everything);
        await t.pump(const Duration(milliseconds: 400));
        expect(find.textContaining('Σβήνονται οριστικά', findRichText: true), findsOneWidget);
        expect(t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Οριστική διαγραφή')).onPressed, isNull);
        await shot('dialog-all');
        await t.tap(everything);
        await t.pump(const Duration(milliseconds: 400));
        await t.tap(find.byType(CheckboxListTile).last);
        await t.pump(const Duration(milliseconds: 400));
      }
      await shot('dialog');
      await t.runAsync(() async { await t.tap(yes); await Future<void>.delayed(const Duration(seconds: 2)); });
      for (var i = 0; i < 20 && app.db != null; i++) {
        await t.pump(const Duration(milliseconds: 100));
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      }
      await t.pump(const Duration(seconds: 1));
      expect(t.takeException(), isNull);
      expect(find.byType(WelcomeScreen), findsOneWidget);
      expect(find.textContaining('Επιστροφή σε όσα είχατε', findRichText: true), findsOneWidget);
      await shot('welcome');
      await t.pump(const Duration(seconds: 5));
    });
  }
}
