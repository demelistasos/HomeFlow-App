import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:homeflow/core/emoji.dart';
import 'package:homeflow/ui/glyph.dart';

Widget _wrap(Widget w) => MaterialApp(home: Scaffold(body: w));

void main() {
  testWidgets('κουμπιά και τίτλοι: το αρχικό emoji γίνεται απλό εικονίδιο', (t) async {
    await t.pumpWidget(_wrap(const Column(children: [GText('📊 Excel'), GText('+ 💵 Μετρητά'), GText('🏛️ Εφορία')])));
    expect(find.byIcon(Icons.bar_chart_rounded), findsOneWidget);
    expect(find.byIcon(Icons.payments_rounded), findsOneWidget);
    expect(find.byIcon(Icons.account_balance_rounded), findsOneWidget);
    expect(find.text('￼ Excel'), findsOneWidget);
    expect(find.text('+ ￼ Μετρητά'), findsOneWidget);
  });

  testWidgets('οι κατηγορίες και τα άγνωστα emoji μένουν emoji', (t) async {
    await t.pumpWidget(_wrap(Column(children: [
      const GText('🛒 Σούπερ μάρκετ'),
      const Glyph('🥕'),
      Glyph('$keepEmoji🔑'),
      GText('$keepEmoji🔑 Ενοίκια'),
      const GText('Χωρίς emoji'),
    ])));
    expect(find.byType(Icon), findsNothing);
    expect(find.text('🛒 Σούπερ μάρκετ'), findsOneWidget);
  });

  test('ο πίνακας αναγνωρίζει και τη μορφή με το αόρατο σημάδι εμφάνισης', () {
    expect(glyphIcon('🛡️'), Icons.shield_rounded);
    expect(glyphIcon('🛡'), Icons.shield_rounded);
    expect(glyphIcon('🛒'), isNull);
  });
}
