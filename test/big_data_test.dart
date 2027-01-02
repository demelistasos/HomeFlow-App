// Πολλές κινήσεις (5.000): η λίστα φτιάχνει μόνο όσες φαίνονται, και τα γρήγορα αθροίσματα βγαίνουν ίδια με τα αναλυτικά.
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:homeflow/app/state.dart';
import 'package:homeflow/core/format.dart';
import 'package:homeflow/data/db.dart';
import 'package:homeflow/data/phase4.dart';
import 'package:homeflow/data/storage.dart';
import 'package:homeflow/data/tx.dart';
import 'package:homeflow/main.dart';
import 'package:homeflow/ui/pages/home_page.dart' show TxRow;

J bigData(int n) {
  final r = Random(7), d = normalize(defaultData()), db = Db(d);
  for (var i = 0; i < 4; i++) {
    db.accounts.add({'id': 'a$i', 'bank': 'Τράπεζα $i', 'name': 'Λογαριασμός $i', 'owner': '', 'currency': 'EUR', 'kind': 'current', 'archived': i == 3, 'order': i,
      'history': [{'date': '2023-0${i + 1}-15', 'balance': 1000, 'at': ''}, {'date': '2026-0${i + 1}-15', 'balance': 2000, 'at': ''}], 'moves': <dynamic>[]});
  }
  final cats = db.activeCats('expense');
  for (var i = 0; i < n; i++) {
    db.transactions.add({'id': 'x$i', 'date': '${2022 + i % 5}-${pad(1 + r.nextInt(12))}-${pad(1 + r.nextInt(28))}', 'dayKnown': true, 'type': 'expense', 'amount': round2(1 + r.nextDouble() * 99),
      'categoryId': cats[i % cats.length]['id'], 'note': i == 17 ? 'Λαϊκή' : 'αγορά', 'person': '', 'method': '', 'planned': false, 'tenantId': '', 'recurringId': '', 'accountId': 'a${i % 4}', 'created': ''});
  }
  return d;
}

void main() {
  setUpAll(() async {
    clock = () => DateTime(2026, 12, 12, 10);
    await (FontLoader('Commissioner')..addFont(rootBundle.load('assets/fonts/Commissioner.ttf'))).load();
  });

  test('πορεία λογαριασμών: οι 12 τελευταίοι μήνες, ίδιοι με το σύνολο κάθε μήνα', () {
    final db = Db(bigData(5000));
    final pts = db.moneyChartPts();
    expect(pts.length, 12);
    expect((pts.first.s, pts.last.s), ('2026-01', '2026-12'));
    for (final p in pts) { expect(p.v, db.moneyTotals('${p.s}-${pad(lastDay(p.s))}').all); }
  });

  test('αναζήτηση: τόνοι, τελικό σίγμα, λατινικά και ποσά', () {
    expect(normS('ΆΈΉΊΌΎΏ ΐΰϊϋ Ενοικιαστής Café Über 12,5 🛒'), 'αεηιουω ιυιυ ενοικιαστησ cafe uber 12,5 🛒');
    final db = Db(bigData(50)), f = ListFilter()..year = 0;
    db.transactions[3]['amount'] = 1234.5;
    List<dynamic> ids(String q) => [for (final t in db.filteredList(f..q = q)) t['id']];
    expect(ids('λαικη'), ['x17']);
    expect(ids('1.234,50'), ['x3']);
    expect(ids('1234,5'), ['x3']);
    expect(ids('αγορά 1234,5'), ['x3']);
    expect(ids('αγορά').length, 49);
  });

  for (final w in [400.0, 1300.0]) {
    testWidgets('λίστα με 5.000 κινήσεις σε πλάτος ${w.toInt()}: λίγες γραμμές τη φορά, ως την τελευταία', (t) async {
      t.view.physicalSize = Size(w, 850);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final dir = Directory.systemTemp.createTempSync('hf-big-');
      addTearDown(() { try { dir.deleteSync(recursive: true); } catch (_) {} });
      final app = AppState(Storage.at(dir.path));
      await t.runAsync(() async { await app.init(timers: false); await app.replaceData(bigData(5000), 'δοκιμή'); });
      app.db!.transactions.add({...app.db!.transactions.first, 'id': 'old', 'date': '2021-01-01', 'note': 'η πιο παλιά'});
      app.openList(year: 0);
      await t.pumpWidget(HomeFlowApp(app: app));
      await t.pump(const Duration(seconds: 4));
      final rows = w > 820 ? find.textContaining('αγορά') : find.byType(TxRow);
      expect(rows.evaluate().length, lessThan(60));
      final s = t.state<ScrollableState>(find.descendant(of: find.byType(CustomScrollView), matching: find.byType(Scrollable)).first).position;
      for (var i = 0; i < 20 && find.textContaining('η πιο παλιά').evaluate().isEmpty; i++) { s.jumpTo(s.maxScrollExtent); await t.pump(); }
      expect(find.textContaining('η πιο παλιά'), findsOneWidget);
      expect(rows.evaluate().length, inInclusiveRange(2, 60));
      expect(t.takeException(), isNull);
      await t.pump(const Duration(seconds: 6));
    });
  }
}
