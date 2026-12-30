// Καινούργια αρχή (κινητό): όλες οι σελίδες ανοίγουν αμέσως, χωρίς επανεκκίνηση.
// Μετρητά: λογαριασμός και τρόπος πληρωμής πάνε μαζί. Φόρμα ενοικιαστή: «Περισσότερα στοιχεία».
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:homeflow/app/state.dart';
import 'package:homeflow/app/updater.dart';
import 'package:homeflow/core/format.dart';
import 'package:homeflow/data/phase3.dart';
import 'package:homeflow/data/notify_plan.dart';
import 'package:homeflow/data/storage.dart';
import 'package:homeflow/data/tx.dart';
import 'package:homeflow/main.dart';
import 'package:homeflow/ui/forms.dart';
import 'package:homeflow/ui/notice_panel.dart';
import 'package:homeflow/ui/theme.dart';
import 'package:homeflow/ui/update_ui.dart';

void main() {
  setUpAll(() async {
    clock = () => DateTime(2026, 12, 12, 10);
    await (FontLoader('Commissioner')..addFont(rootBundle.load('assets/fonts/Commissioner.ttf'))).load();
  });

  Future<AppState> fresh(WidgetTester t) async {
    t.view.physicalSize = const Size(400, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final dir = Directory.systemTemp.createTempSync('hf-fresh-');
    addTearDown(() { try { dir.deleteSync(recursive: true); } catch (_) {} });
    final app = AppState(Storage.at(dir.path));
    await t.runAsync(() async { await app.init(timers: false); await app.startFresh(); });
    await t.pumpWidget(HomeFlowApp(app: app));
    await t.pump(const Duration(seconds: 1));
    expect(t.takeException(), isNull);
    return app;
  }

  void addAcc(AppState app, String id, String kind, String name) => app.db!.accounts.add({
        'id': id, 'bank': '', 'name': name, 'owner': '', 'currency': 'EUR', 'kind': kind, 'archived': false, 'order': 0, 'history': <dynamic>[], 'moves': <dynamic>[]});
  bool accSel(WidgetTester t, String name) => t.widget<AccTile>(find.widgetWithText(AccTile, name)).sel;
  bool sel(WidgetTester t, String label, int i) => t.widgetList<HfChip>(find.widgetWithText(HfChip, label)).elementAt(i).sel;

  testWidgets('όλες οι σελίδες ανοίγουν αμέσως μετά το «από την αρχή»', (t) async {
    final app = await fresh(t);
    for (final p in pages) {
      app.go(p.key);
      await t.pump(const Duration(milliseconds: 400));
      expect(t.takeException(), isNull, reason: p.key);
    }
    app.go('home');
    for (final k in ['remind', 'planned', 'cal', 'recent', 'spent']) {
      app.setTab('home', k);
      await t.pump(const Duration(milliseconds: 400));
      expect(t.takeException(), isNull, reason: k);
    }
  });

  testWidgets('μετρητά: ο λογαριασμός συμπληρώνει τον τρόπο και αντίστροφα', (t) async {
    final app = await fresh(t);
    addAcc(app, 'a1', 'cash', 'Πορτοφόλι');
    addAcc(app, 'a2', 'current', 'Τρεχούμενος');
    app.db!.transactions.add({'id': 't1', 'date': '2026-12-01', 'type': 'expense', 'amount': 5, 'categoryId': app.db!.activeCats('expense').first['id'], 'accountId': 'a2'});
    app.hooks!.openTx('expense');
    await t.pump(const Duration(seconds: 1));

    Future<void> tap(String s) async {
      final w = find.byWidgetPredicate((x) => x is HfChip && x.label == s || x is AccTile && x.acc['name'] == s);
      await t.ensureVisible(w);
      await t.pump();
      await t.tap(w);
      await t.pump();
    }
    await tap('Πορτοφόλι');
    expect(sel(t, 'Μετρητά', 0), isTrue);
    await tap('Τρεχούμενος');
    expect(sel(t, 'Μετρητά', 0), isFalse);
    await tap('Μετρητά');
    expect(accSel(t, 'Πορτοφόλι'), isTrue);
    await tap('Κάρτα');
    expect(accSel(t, 'Πορτοφόλι'), isFalse);
    expect(sel(t, 'Χωρίς λογαριασμό', 0), isTrue);
    await tap('Τρεχούμενος');
    expect(sel(t, 'Κάρτα', 0), isTrue, reason: 'ο άλλος τρόπος πληρωμής δεν πειράζεται');
  });

  testWidgets('μετρητά χωρίς λογαριασμό μετρητών: μένει μόνο ο τρόπος', (t) async {
    final db = (await fresh(t)).db!;
    expect(db.accForMethod('', 'Μετρητά'), '');
    expect(db.methodForAcc('', '', 'Μετρητά'), 'Μετρητά');
    db.settings['methods'] = ['Κάρτα'];
    expect(db.cashMethod, '');
  });

  testWidgets('ειδοποιήσεις: προσθήκη, αλλαγή και αφαίρεση ώρας', (t) async {
    final app = await fresh(t);
    await t.pumpWidget(MaterialApp(theme: buildTheme(Hf.light), home: Scaffold(body: ListenableBuilder(listenable: app, builder: (_, _) => NoticePanelBody(app: app)))));
    expect(find.text('09:00'), findsOneWidget);
    expect(find.byIcon(Icons.clear), findsNothing, reason: 'η μόνη ώρα δεν αφαιρείται');
    await t.tap(find.text('+ Νέα ώρα'));
    await t.pumpAndSettle();
    await t.tap(find.text('OK'));
    await t.pumpAndSettle();
    expect(app.db!.noticeTimes, ['09:00', '20:00']);
    expect(find.text('20:00'), findsOneWidget);
    await t.tap(find.byTooltip('Αφαίρεση').first);
    await t.pumpAndSettle();
    expect(app.db!.noticeTimes, ['20:00']);
    await t.tap(find.byType(Switch));
    await t.pumpAndSettle();
    expect(find.text('Ώρες'), findsNothing);
  });

  testWidgets('μπάρα νέας έκδοσης: δείχνει ως 3 αλλαγές', (t) async {
    final app = await fresh(t);
    app..update = Release('0.2.20', 'u', changes: ['Α', 'Β', 'Γ', 'Δ'])..updStatus = 'available';
    await t.pumpWidget(MaterialApp(theme: buildTheme(Hf.light), home: Scaffold(body: UpdateBar(app: app))));
    expect(find.text('• Γ'), findsOneWidget);
    expect(find.text('• Δ'), findsNothing);
    expect(find.text('και 1 ακόμα'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('φόρμα ενοικιαστή: πρώτα τα βασικά', (t) async {
    final app = await fresh(t);
    app.hooks!.openP3('tenant-edit', {});
    await t.pump(const Duration(seconds: 1));
    expect(find.text('Μηνιαίο ενοίκιο'), findsOneWidget);
    expect(find.text('Μερίδιό μας στο ενοίκιο'), findsNothing);
    expect(find.textContaining('μερίδιο 100%'), findsOneWidget);
    await t.enterText(find.byType(TextField).at(0), 'Δοκιμή');
    await t.enterText(find.byType(TextField).at(2), '300');
    await t.tap(find.text('Περισσότερα στοιχεία'));
    await t.pump();
    expect(find.text('Μερίδιό μας στο ενοίκιο'), findsOneWidget);
    // λάθος σε κρυφό πεδίο: η ενότητα ανοίγει μόνη της
    await t.enterText(find.byType(TextField).at(4), '500');
    await t.tap(find.text('Λιγότερα στοιχεία'));
    await t.pump();
    await t.tap(find.text('✓ Αποθήκευση'));
    await t.pump();
    expect(find.text('Μερίδιό μας στο ενοίκιο'), findsOneWidget);
    await t.enterText(find.byType(TextField).at(4), '50');
    await t.tap(find.text('✓ Αποθήκευση'));
    await t.pump(const Duration(seconds: 1));
    expect(app.db!.tenants.single['share'], 50);
    expect(app.db!.tenantPayDraft(app.db!.tenants.single).method, '');
    await t.pump(const Duration(seconds: 5));
  });
}
