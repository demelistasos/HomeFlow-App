// Κινητό: μία κάρτα συνόλων, «+» που κρύβεται στην κύλιση, κουμπιά φόρμας σε μία γραμμή, σύγκριση σε δύο γραμμές.
// Στον υπολογιστή όλα μένουν όπως ήταν. Μόνο ψεύτικα δεδομένα (fixture.json).
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:homeflow/app/state.dart';
import 'package:homeflow/core/format.dart';
import 'package:homeflow/data/storage.dart';
import 'package:homeflow/main.dart';
import 'package:homeflow/ui/theme.dart';
import 'package:homeflow/ui/widgets.dart';

void main() {
  setUpAll(() async {
    clock = () => DateTime(2026, 12, 12, 10);
    await (FontLoader('Commissioner')..addFont(rootBundle.load('assets/fonts/Commissioner.ttf'))).load();
  });

  Future<AppState> open(WidgetTester t, String page, {Size size = const Size(400, 860), double scale = 1}) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final dir = Directory.systemTemp.createTempSync('hf-mobile-');
    addTearDown(() { try { dir.deleteSync(recursive: true); } catch (_) {} });
    final app = AppState(Storage.at(dir.path));
    await t.runAsync(() async {
      await app.init(timers: false);
      await app.replaceData(jsonDecode(File('test/parity/fixture.json').readAsStringSync()) as Map<String, dynamic>, 'δοκιμή');
    });
    app.db!.settings['fontScale'] = scale;
    app.go(page);
    await t.pumpWidget(HomeFlowApp(app: app));
    await t.pump(const Duration(milliseconds: 100));
    await t.pump(const Duration(seconds: 4));
    expect(t.takeException(), isNull);
    return app;
  }

  const desktop = Size(1440, 900);
  bool fabHidden(WidgetTester t) =>
      t.widget<AnimatedScale>(find.ancestor(of: find.byType(FloatingActionButton), matching: find.byType(AnimatedScale)).first).scale == 0;

  testWidgets('Ενοίκια: μία κάρτα στο κινητό, τρεις στον υπολογιστή', (t) async {
    await open(t, 'rent');
    expect(find.byType(TotalsCard), findsOneWidget);
    expect(find.byType(StatCard), findsNothing);
    for (final s in ['Εισπράχθηκαν', 'Συνολικές οφειλές', 'αναμενόμενα']) { expect(find.text(s), findsOneWidget); }
    expect(find.text(eur(1100)), findsOneWidget);
    expect(find.text(eur(2800)), findsOneWidget);
  });

  testWidgets('υπολογιστής: κάρτες, οδηγία και σύγκριση όπως ήταν', (t) async {
    final app = await open(t, 'rent', size: desktop);
    expect(find.byType(TotalsCard), findsNothing);
    expect(find.byType(StatCard), findsNWidgets(3));
    app.go('money');
    await t.pump(const Duration(milliseconds: 400));
    expect(find.byType(StatCard), findsNWidgets(3));
    expect(find.textContaining('Πατήστε έναν λογαριασμό'), findsOneWidget);
    app.go('home');
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('Έξοδα σε σχέση με πέρσι'), findsNothing);
    expect(find.textContaining('Έξοδα Δεκεμβρίου 2025'), findsOneWidget);
    app.hooks!.openTx('expense');
    await t.pump(const Duration(milliseconds: 500));
    expect(find.text('Ακύρωση'), findsOneWidget);
  });

  testWidgets('Λογαριασμοί: η οδηγία ανοίγει από το «;» και η ισοτιμία από το ποσό σε δολάρια', (t) async {
    await open(t, 'money');
    expect(find.byType(TotalsCard), findsOneWidget);
    expect(find.textContaining('Πατήστε έναν λογαριασμό'), findsNothing);
    await t.tap(find.byTooltip('Πώς λειτουργεί'));
    await t.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('Πατήστε έναν λογαριασμό'), findsOneWidget);
    await t.tap(find.text('Εντάξει'));
    await t.pump(const Duration(milliseconds: 400));
    await t.tap(find.textContaining('Σε δολάρια'));
    await t.pump(const Duration(milliseconds: 500));
    expect(find.byType(TextField), findsWidgets);
    expect(t.takeException(), isNull);
  });

  testWidgets('«+»: κρύβεται κατεβαίνοντας, βγαίνει ανεβαίνοντας και σε άλλη σελίδα', (t) async {
    final app = await open(t, 'home');
    expect(fabHidden(t), isFalse);
    await t.drag(find.byType(ListView).first, const Offset(0, -300));
    await t.pump(const Duration(milliseconds: 400));
    expect(fabHidden(t), isTrue);
    await t.drag(find.byType(ListView).first, const Offset(0, 60));
    await t.pump(const Duration(milliseconds: 400));
    expect(fabHidden(t), isFalse);
    await t.drag(find.byType(ListView).first, const Offset(0, -200));
    await t.pump(const Duration(milliseconds: 400));
    expect(fabHidden(t), isTrue);
    app.go('rent');
    await t.pump(const Duration(milliseconds: 400));
    expect(fabHidden(t), isFalse);
    await t.pump(const Duration(milliseconds: 400)); // να τελειώσει η κίνηση
    await t.tap(find.byType(FloatingActionButton));
    await t.pump(const Duration(milliseconds: 500));
    expect(find.text('−  Νέο έξοδο'), findsOneWidget);
  });

  testWidgets('«+»: η οριζόντια κύλιση στις καρτέλες δεν το κρύβει', (t) async {
    await open(t, 'rent');
    await t.drag(find.byType(HfTabs), const Offset(-200, 0));
    await t.pump(const Duration(milliseconds: 400));
    expect(fabHidden(t), isFalse);
  });

  testWidgets('Νέο έξοδο: μία γραμμή χωρίς «Ακύρωση», το ✕ κλείνει', (t) async {
    final app = await open(t, 'home');
    app.hooks!.openTx('expense');
    await t.pump(const Duration(milliseconds: 500));
    expect(find.text('Ακύρωση'), findsNothing);
    expect((t.getCenter(find.text('✓ Αποθήκευση')).dy - t.getCenter(find.text('＋ Επόμενη')).dy).abs(), lessThan(3));
    await t.tap(find.byTooltip('Κλείσιμο (Esc)'));
    await t.pump(const Duration(milliseconds: 500));
    expect(find.text('✓ Αποθήκευση'), findsNothing);
  });

  testWidgets('σύγκριση με πέρσι: ολόκληρο έτος μόνο τον Δεκέμβριο', (t) async {
    final app = await open(t, 'home');
    expect(find.text('Όλο το έτος'), findsOneWidget);
    expect(find.text('πέρσι ${eur0(19320)}'), findsOneWidget);
    app.monthPrev();
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('Όλο το έτος'), findsNothing);
    expect(find.text('Ιαν–Νοέ'), findsOneWidget);
    for (var i = 0; i < 10; i++) { app.monthPrev(); }
    await t.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('Ιαν–'), findsNothing);
  });

  testWidgets('χωράνε όλα σε στενό κινητό με πολύ μεγάλα γράμματα', (t) async {
    final app = await open(t, 'home', size: const Size(340, 700), scale: 1.3);
    for (final p in ['rent', 'money', 'home']) {
      app.go(p);
      await t.pump(const Duration(milliseconds: 400));
      expect(t.takeException(), isNull, reason: p);
    }
    app.hooks!.openTx('expense');
    await t.pump(const Duration(milliseconds: 500));
    expect(t.takeException(), isNull);
  });

  testWidgets('κάρτα: το γυαλί πιάνει όλο το πλάτος της, χωρίς σκιά που περισσεύει', (t) async {
    await t.pumpWidget(MaterialApp(theme: buildTheme(Hf.light), home: const Scaffold(body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Panel(child: Text('μικρό'))]))));
    final glass = find.descendant(of: find.byType(Panel), matching: find.byType(BackdropFilter));
    final inner = find.descendant(of: find.byType(Panel), matching: find.byType(Container)).first;
    expect(t.getSize(inner), t.getSize(glass));
  });

  testWidgets('επιλεγμένη καρτέλα: το «−» έχει το χρώμα του κειμένου της', (t) async {
    await open(t, 'recurring');
    await t.tap(find.text('Πάγια έξοδα'));
    await t.pump(const Duration(milliseconds: 400));
    expect(t.widget<Text>(find.text('−')).style!.color, t.widget<Text>(find.text('Πάγια έξοδα')).style!.color);
  });

  testWidgets('Κινήσεις στο κινητό: τα βέλη του μήνα στην ίδια γραμμή', (t) async {
    for (final size in const [Size(402, 874), Size(360, 740)]) {
      for (final scale in [1.0, 1.15, 1.3]) {
        await open(t, 'list', size: size, scale: scale);
        final a = t.getCenter(find.byTooltip('Προηγούμενος μήνας')), b = t.getCenter(find.byTooltip('Επόμενος μήνας'));
        expect(b.dy, a.dy, reason: '$size ×$scale');
        expect(b.dx, greaterThan(a.dx));
      }
    }
  });

  testWidgets('φόρμες στο κινητό: το μήνυμα λάθους φαίνεται αμέσως, χωρίς κύλιση', (t) async {
    final app = await open(t, 'recurring', size: const Size(402, 874), scale: 1.15);
    Future<void> check(String save, String part) async {
      await t.tap(find.text(save).hitTestable().last);
      await t.pumpAndSettle();
      final msg = find.textContaining(part);
      expect(msg, findsOneWidget, reason: save);
      expect(msg.hitTestable(), findsOneWidget, reason: save);
    }
    await t.tap(find.text('+ Πάγιο έξοδο'));
    await t.pumpAndSettle();
    await check('✓ Αποθήκευση', 'Γράψτε ένα ποσό');
    await t.tap(find.byTooltip('Κλείσιμο (Esc)'));
    await t.pumpAndSettle();
    app.hooks!.openTx('expense');
    await t.pumpAndSettle();
    await check('✓ Αποθήκευση', 'Γράψτε ένα ποσό');
    await t.enterText(find.byType(TextField).first, '10');
    await check('✓ Αποθήκευση', 'Διαλέξτε κατηγορία');
  });
}
