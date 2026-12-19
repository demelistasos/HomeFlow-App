// Εικόνες των οθονών με τα ψεύτικα δεδομένα, σε μέγεθος υπολογιστή και κινητού.
// Ελέγχει ότι οι οθόνες σχεδιάζονται χωρίς λάθη (π.χ. κείμενο που δεν χωράει).
//   flutter test test/screens_test.dart --update-goldens   (γράφει τις εικόνες στο test/screens/)
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:homeflow/app/state.dart';
import 'package:homeflow/core/format.dart';
import 'package:homeflow/data/storage.dart';
import 'package:homeflow/data/phase4.dart';
import 'package:homeflow/main.dart';
import 'package:homeflow/ui/forms3.dart';
import 'package:homeflow/ui/help_dialog.dart';

Future<void> _fonts() async {
  final loader = FontLoader('Commissioner')..addFont(rootBundle.load('assets/fonts/Commissioner.ttf'));
  await loader.load();
  // τα απλά εικονίδια (Material), για να φαίνονται στις εικόνες αντί για κουτάκια
  try {
    await (FontLoader('MaterialIcons')..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  } catch (_) {}
  // emoji από τα Windows, αν υπάρχουν (μόνο για να φαίνονται οι εικόνες)
  final emoji = File(r'C:\Windows\Fonts\seguiemj.ttf');
  if (emoji.existsSync()) {
    final l = FontLoader('Segoe UI Emoji')..addFont(Future.value(ByteData.sublistView(emoji.readAsBytesSync())));
    await l.load();
  }
}

Future<AppState> _app(WidgetTester tester, {String? page, String? tab, bool dark = false}) async {
  // σταθερό όνομα φακέλου, για να είναι ίδια η εικόνα των Ρυθμίσεων κάθε φορά
  final dir = Directory('${Directory.systemTemp.path}/homeflow-golden');
  if (dir.existsSync()) dir.deleteSync(recursive: true);
  dir.createSync();
  final app = AppState(Storage.at(dir.path));
  await tester.runAsync(() async {
    await app.init(timers: false);
    final text = File('test/parity/fixture.json').readAsStringSync();
    await app.replaceData(jsonDecode(text) as Map<String, dynamic>, 'δοκιμή');
  });
  if (dark) app.db!.settings['theme'] = 'dark';
  if (page != null) app.go(page, tab: tab);
  return app;
}

void main() {
  setUpAll(() async {
    clock = () => DateTime(2026, 12, 12, 10);
    await _fonts();
  });

  final sizes = {'desktop': const Size(1440, 900), 'mobile': const Size(400, 860)};
  final shots = <(String, String?, String?, bool)>[
    ('home', 'home', null, false),
    ('home-remind', 'home', 'remind', false),
    ('home-cal', 'home', 'cal', false),
    ('home-dark', 'home', 'planned', true),
    ('settings', 'settings', 'data', false),
    ('list', 'list', null, false),
    ('recurring', 'recurring', null, false),
    ('rent', 'rent', null, false),
    ('rent-decl', 'rent', 'decl', false),
    ('rent-power', 'rent', 'power', false),
    ('tax', 'tax', null, false),
    ('tax-ob', 'tax', 'tx1', false),
    ('people', 'people', null, false),
    ('cars', 'cars', null, false),
    ('field', 'field', null, false),
    ('money', 'money', null, false),
    ('money-current', 'money', 'current', false),
    ('year', 'year', null, false),
    ('year-chart', 'year', 'chart', false),
    ('year-people', 'year', 'people', false),
    ('history', 'history', null, false),
    ('history-chart', 'history', 'chart', false),
    ('recurring-pol', 'recurring', 'pol', false),
    ('settings-exp', 'settings', 'exp', false),
    ('settings-general', 'settings', 'general', false),
  ];

  for (final s in sizes.entries) {
    for (final (name, page, tab, dark) in shots) {
      testWidgets('${s.key} $name', (tester) async {
        tester.view.physicalSize = s.value;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final app = await _app(tester, page: page, tab: tab, dark: dark);
        await tester.pumpWidget(HomeFlowApp(app: app));
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pump(const Duration(seconds: 4)); // να φύγει το μήνυμα «Φορτώθηκαν…»
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200))); // να φορτωθεί το λογότυπο
        await tester.pump();
        await expectLater(find.byType(HomeFlowApp), matchesGoldenFile('screens/${s.key}-$name.png'));
        expect(tester.takeException(), isNull);
      });
    }
    // παράθυρα: φόρμα κίνησης (με «Αλλαγή»), πάγιο, αναζήτηση
    for (final (name, open) in <(String, Future<void> Function(WidgetTester, AppState))>[
      ('form-expense', (t, app) async { app.hooks!.openTx('expense'); }),
      ('form-income', (t, app) async { app.hooks!.openTx('income'); }),
      ('rec-form', (t, app) async { app.go('recurring'); await t.pump(); await t.tap(find.text('+ Πάγιο έξοδο')); }),
      ('note-form', (t, app) async { app.hooks!.openNote(); }),
      ('tenant', (t, app) async { app.openTenant('ten_b'); }),
      ('person', (t, app) async { app.openPerson('p1'); }),
      ('car', (t, app) async { app.openCar('c1'); }),
      ('tenant-form', (t, app) async { app.hooks!.openP3('tenant-edit', {'id': 'ten_b'}); }),
      ('tax-pay', (t, app) async { app.hooks!.openP3('tax-pay', {'id': 'tx1', 'k': 4}); }),
      ('car-form', (t, app) async { app.hooks!.openP3('car-edit', {'id': 'c1'}); }),
      ('service-form', (t, app) async { app.hooks!.openP3('car-service', {'id': 'c1'}); }),
      ('field-pay', (t, app) async { app.hooks!.openP3('field-pay', {}); }),
      ('pbill-form', (t, app) async { app.go('rent', tab: 'power'); await t.pump(); await t.tap(find.text('+ Νέος λογαριασμός ΔΕΗ')); }),
      ('acc-view', (t, app) async { app.hooks!.openP3('acc-open', {'id': 'a1'}); }),
      ('acc-move', (t, app) async { app.hooks!.openP3('acc-open', {'id': 'a1'}); await t.pump(const Duration(milliseconds: 300)); await t.tap(find.text('⇄ Μεταφορά')); }),
      ('acc-bal', (t, app) async { app.hooks!.openP3('acc-bal', {'id': 'a1'}); }),
      ('acc-form', (t, app) async { app.hooks!.openP3('acc-edit', {'id': 'a1'}); }),
      ('pol-form', (t, app) async { app.go('recurring', tab: 'pol'); await t.pump(); await t.tap(find.text('+ Νέα ασφάλεια / τέλος')); }),
      ('pol-pay', (t, app) async { app.hooks!.openP3('pol-pay', {'id': 'pl1'}); }),
      ('year-review', (t, app) async { app.go('year'); await t.pump(); await t.tap(find.text('\uFFFC Απολογισμός έτους')); }),
      ('month-close', (t, app) async { app.db!.settings['closedMonth'] = '2026-10'; final r = app.db!.monthClose(); showMonthClose(app.navKey.currentContext!, app, r.sum!, r.more); }),
      ('help', (t, app) async { openHelp(app.navKey.currentContext!); }),
      ('help-topic', (t, app) async { openHelp(app.navKey.currentContext!, 14); }),
      ('search', (t, app) async { app.hooks!.openSearch(); await t.pump(const Duration(milliseconds: 300)); await t.enterText(find.byType(TextField).last, 'ενοίκια'); }),
    ]) {
      testWidgets('${s.key} $name', (tester) async {
        tester.view.physicalSize = s.value;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final app = await _app(tester);
        await tester.pumpWidget(HomeFlowApp(app: app));
        await tester.pump(const Duration(seconds: 4));
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
        await open(tester, app);
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pump(const Duration(seconds: 1));
        await expectLater(find.byType(HomeFlowApp), matchesGoldenFile('screens/${s.key}-$name.png'));
        expect(tester.takeException(), isNull);
      });
    }
  }
}
