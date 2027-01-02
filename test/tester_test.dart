// Τι συναντάει ένας νέος δοκιμαστής: φάκελος δεδομένων, πρώτη οθόνη, καταχώρηση με το πληκτρολόγιο, βοήθεια.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:homeflow/app/state.dart';
import 'package:homeflow/core/format.dart';
import 'package:homeflow/data/reminders.dart';
import 'package:homeflow/data/storage.dart';
import 'package:homeflow/main.dart';
import 'package:homeflow/ui/feedback.dart';
import 'package:path/path.dart' as p;

void main() {
  setUpAll(() async {
    clock = () => DateTime(2026, 12, 12, 10);
    await (FontLoader('Commissioner')..addFont(rootBundle.load('assets/fonts/Commissioner.ttf'))).load();
  });

  Directory temp() {
    final d = Directory.systemTemp.createTempSync('hf-tester-');
    addTearDown(() { try { d.deleteSync(recursive: true); } catch (_) {} });
    return d;
  }

  Future<AppState> open(WidgetTester t, Size size, {bool fresh = true}) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final app = AppState(Storage.at(temp().path));
    await t.runAsync(() async { await app.init(timers: false); if (fresh) await app.startFresh(); });
    await t.pumpWidget(HomeFlowApp(app: app));
    await t.pump(const Duration(seconds: 1));
    expect(t.takeException(), isNull);
    return app;
  }

  test('φάκελος δεδομένων: NIKOnomy για νέους, ο παλιός όπου υπάρχει ήδη', () {
    final docs = temp().path;
    expect(desktopDirIn(docs), p.join(docs, 'NIKOnomy'));
    final old = Directory(p.join(docs, 'HomeFlow Flutter (δοκιμή)'))..createSync();
    expect(desktopDirIn(docs), old.path);
  });

  testWidgets('πρώτη οθόνη: το «Ξεκινάω από την αρχή» είναι το κύριο κουμπί', (t) async {
    await open(t, const Size(400, 860), fresh: false);
    expect(find.ancestor(of: find.textContaining('Ξεκινάω από την αρχή', findRichText: true), matching: find.byType(FilledButton)), findsOneWidget);
    expect(find.byType(FilledButton), findsOneWidget);
    expect(find.textContaining('HomeFlow', findRichText: true), findsNothing);
  });

  testWidgets('νέο έξοδο: το ποσό γράφεται αμέσως, και μετά το «Επόμενη»', (t) async {
    final app = await open(t, const Size(1440, 900));
    bool ready() => t.widget<EditableText>(find.byType(EditableText).first).focusNode.hasPrimaryFocus;
    app.hooks!.openTx('expense');
    await t.pump(const Duration(seconds: 1));
    expect(ready(), isTrue);
    t.testTextInput.enterText('12,50');
    await t.pump();
    await t.tap(find.textContaining('Σούπερ', findRichText: true).last);
    await t.pump();
    await t.runAsync(() async {
      await t.tap(find.textContaining('Επόμενη', findRichText: true));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await t.pump(const Duration(seconds: 1));
    expect(app.db!.transactions.single['amount'], 12.5);
    expect(ready(), isTrue);
    await t.pump(const Duration(seconds: 7));
  });

  testWidgets('η βοήθεια ανοίγει από το μενού, στον υπολογιστή', (t) async {
    await open(t, const Size(1440, 900));
    await t.tap(find.text('Βοήθεια'));
    await t.pump(const Duration(seconds: 1));
    expect(find.textContaining('Πώς καταχωρώ ένα έξοδο', findRichText: true), findsOneWidget);
  });

  testWidgets('η βοήθεια στο κινητό είναι στα «Περισσότερα»', (t) async {
    await open(t, const Size(360, 740));
    await t.tap(find.text('Περισσότερα'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    await t.tap(find.text('Βοήθεια'));
    await t.pump(const Duration(seconds: 1));
    expect(find.textContaining('Πώς καταχωρώ ένα έξοδο', findRichText: true), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('άδειο αρχείο: καμία υπενθύμιση για USB από την πρώτη μέρα', (t) async {
    final app = await open(t, const Size(400, 860));
    expect(app.db!.reminders(backup: BackupState()), isEmpty);
  });

  testWidgets('μικρό λάπτοπ: η κάρτα με το υπόλοιπο πιάνει όλο το πλάτος', (t) async {
    await open(t, const Size(1024, 720));
    final card = find.ancestor(of: find.text('Υπόλοιπο Δεκεμβρίου'), matching: find.byType(Container)).first;
    expect(t.getSize(card).width, greaterThan(700));
  });

  test('σχόλια: το έτοιμο email έχει μόνο έκδοση και σύστημα', () {
    expect(feedbackUri(system: 'x').path, 'stilvonapps@gmail.com');
    final email = feedbackEmail;
    feedbackEmail = 'sxolia@example.com';
    addTearDown(() => feedbackEmail = email);
    final u = feedbackUri(system: 'Android 14');
    expect(u.scheme, 'mailto');
    expect(u.path, 'sxolia@example.com');
    expect(u.toString().contains('+'), isFalse); // το «+» θα φαινόταν αντί για κενό
    final body = Uri.decodeComponent(u.query.split('&body=').last);
    expect(body.split('----').last.trim().split('\r\n'), ['Έκδοση: 0.2.0', 'Σύστημα: Android 14']);
  });

  testWidgets('σχόλια: χωρίς διεύθυνση δεν φαίνεται κουμπί, με διεύθυνση ανοίγει από τη Βοήθεια', (t) async {
    final email = feedbackEmail;
    addTearDown(() => feedbackEmail = email);
    await open(t, const Size(360, 740));
    Future<void> help() async {
      await t.tap(find.text('Περισσότερα'));
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      await t.tap(find.text('Βοήθεια'));
      await t.pump(const Duration(seconds: 1));
    }
    feedbackEmail = '';
    await help();
    expect(find.textContaining('Στείλτε μας σχόλια', findRichText: true), findsNothing);
    await t.tap(find.byTooltip('Κλείσιμο'));
    await t.pump(const Duration(seconds: 1));
    feedbackEmail = 'sxolia@example.com';
    await help();
    await t.tap(find.textContaining('Στείλτε μας σχόλια', findRichText: true));
    await t.pump(const Duration(seconds: 1));
    expect(find.text('sxolia@example.com'), findsOneWidget);
    expect(find.text('Άνοιγμα email'), findsOneWidget);
    await t.runAsync(() async { await t.tap(find.text('Άνοιγμα email')); await Future<void>.delayed(const Duration(milliseconds: 200)); });
    await t.pump(const Duration(seconds: 1));
    expect(find.textContaining('Δεν άνοιξε email;'), findsOneWidget);
    expect(find.text('sxolia@example.com'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
