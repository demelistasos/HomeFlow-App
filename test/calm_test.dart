// «Λιγότερη κίνηση» και «Λιγότερη διαφάνεια» (Ρυθμίσεις → Εμφάνιση). Μόνο ψεύτικα δεδομένα.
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

  Future<AppState> open(WidgetTester t) async {
    t.view.physicalSize = const Size(400, 1400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final dir = Directory.systemTemp.createTempSync('hf-calm-');
    addTearDown(() { try { dir.deleteSync(recursive: true); } catch (_) {} });
    final app = AppState(Storage.at(dir.path));
    await t.runAsync(() async {
      await app.init(timers: false);
      await app.replaceData(jsonDecode(File('test/parity/fixture.json').readAsStringSync()) as Map<String, dynamic>, 'δοκιμή');
    });
    app.go('settings', tab: 'general');
    await t.pumpWidget(HomeFlowApp(app: app));
    await t.pump(const Duration(seconds: 4));
    return app;
  }

  Hf hf(WidgetTester t) => Theme.of(t.element(find.byType(Scaffold).first)).extension<Hf>()!;

  test('η συμπαγής εκδοχή δεν έχει διαφάνεια στις κάρτες και κρατά τα ίδια χρώματα κειμένου', () {
    for (final c in [Hf.light, Hf.darkTheme]) {
      final s = c.solidify();
      expect(s.solid, isTrue);
      for (final x in [s.paper, s.paper2, s.btn, s.soft]) { expect(x.a, 1.0); }
      expect(s.ink, c.ink);
      expect(s.brand, c.brand);
      expect(s.bg, c.bg);
    }
  });

  testWidgets('οι διακόπτες αλλάζουν την εμφάνιση αμέσως και κρατιούνται στη συσκευή', (t) async {
    final app = await open(t);
    expect(hf(t).solid, isFalse);
    expect(find.text('Λιγότερη κίνηση'), findsOneWidget);
    await t.tap(find.text('Λιγότερη διαφάνεια'));
    expect(app.storage.cfg('solidLook'), isTrue);
    await t.pump();
    await t.pump(const Duration(milliseconds: 400)); // το θέμα αλλάζει με μικρή μετάβαση
    expect(hf(t).solid, isTrue);
    expect(t.widget<BackdropFilter>(find.byType(BackdropFilter).first).enabled, isFalse);
    app.go('home');
    await t.pump(const Duration(milliseconds: 400));
    for (final p in t.widgetList<Panel>(find.byType(Panel))) {
      final box = t.widget<Container>(find.descendant(of: find.byWidget(p), matching: find.byType(Container)).first);
      final d = box.decoration! as BoxDecoration;
      // η κάρτα του μήνα έχει διαβάθμιση αντί για χρώμα
      for (final col in d.color != null ? [d.color!] : (d.gradient! as LinearGradient).colors) {
        expect(col.a, 1.0);
      }
    }
    app.go('settings', tab: 'general');
    await t.pump(const Duration(milliseconds: 400));
    expect(app.storage.cfg('solidLook'), isTrue);
    expect(app.db!.settings.containsKey('solidLook'), isFalse);
    await t.tap(find.text('Λιγότερη κίνηση'));
    await t.pump(const Duration(milliseconds: 300));
    expect(app.reduceMotion, isTrue);
    expect(MediaQuery.disableAnimationsOf(t.element(find.byType(Scaffold).first)), isTrue);
    expect(t.takeException(), isNull);
  });

  testWidgets('με λιγότερη κίνηση τα παράθυρα ανοίγουν αμέσως', (t) async {
    final app = await open(t);
    app.setReduceMotion(true);
    await t.pump();
    final ctx = t.element(find.byType(Scaffold).first);
    expect(motionStyle(ctx), AnimationStyle.noAnimation);
    app.hooks!.openTx('expense');
    await t.pump();
    await t.pump(const Duration(milliseconds: 16));
    expect(find.text('✓ Αποθήκευση'), findsOneWidget);
    expect(t.getTopLeft(find.text('✓ Αποθήκευση')).dy, greaterThan(0));
    // χωρίς τη ρύθμιση η κίνηση μένει
    app.setReduceMotion(false);
    await t.pump();
    expect(motionStyle(t.element(find.byType(Scaffold).first)), isNull);
    expect(t.takeException(), isNull);
  });
}
