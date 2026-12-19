// Γυαλί: σκιά στις κάρτες, σκούρα επιλεγμένη καρτέλα, σκούρα κάρτα μήνα
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:homeflow/ui/theme.dart';
import 'package:homeflow/ui/widgets.dart';

Widget _wrap(Hf c, Widget child) => MaterialApp(theme: buildTheme(c), home: Scaffold(body: child));

void main() {
  testWidgets('η κάρτα έχει σκιά από κάτω', (tester) async {
    await tester.pumpWidget(_wrap(Hf.light, const Panel(child: Text('α'))));
    final box = tester.widgetList<DecoratedBox>(find.descendant(of: find.byType(Panel), matching: find.byType(DecoratedBox))).first;
    final d = box.decoration as BoxDecoration;
    expect(d.boxShadow, isNotEmpty);
  });

  testWidgets('η επιλεγμένη καρτέλα είναι σκούρα με λευκά γράμματα (στη σκούρα εμφάνιση το αντίθετο)', (tester) async {
    for (final c in [Hf.light, Hf.darkTheme]) {
      await tester.pumpWidget(_wrap(c, HfTabs(items: const [TabItem('a', 'Πρώτη'), TabItem('b', 'Δεύτερη')], current: 'a', onSelect: (_) {})));
      await tester.pumpAndSettle(); // το θέμα αλλάζει με μικρή μετάβαση
      final sel = tester.widget<Text>(find.text('Πρώτη'));
      final other = tester.widget<Text>(find.text('Δεύτερη'));
      expect(sel.style!.color, selectedInk(c));
      expect(other.style!.color, c.ink2);
    }
    expect(selectedInk(Hf.light), Colors.white);
  });
}
