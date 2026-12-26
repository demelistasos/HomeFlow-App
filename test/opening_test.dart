// Το άνοιγμα της εφαρμογής: παίζει μία φορά, προσπερνιέται με πάτημα και δεν εμφανίζεται με «Λιγότερη κίνηση».
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:homeflow/ui/opening.dart';
import 'package:homeflow/ui/theme.dart';
import 'package:homeflow/ui/widgets.dart';

class _Count extends StatefulWidget {
  const _Count();
  @override
  State<_Count> createState() => _CountState();
}

class _CountState extends State<_Count> {
  int n = 0;
  @override
  Widget build(BuildContext context) => TextButton(onPressed: () => setState(() => n++), child: Text('πατήματα $n'));
}

Future<void> _pump(WidgetTester t, {bool still = false}) => t.pumpWidget(MaterialApp(
      theme: buildTheme(Hf.light),
      home: MediaQuery(data: MediaQueryData(disableAnimations: still), child: const Opening(child: _Count())),
    ));

void main() {
  testWidgets('παίζει και μετά αφήνει την εφαρμογή', (t) async {
    await _pump(t);
    await t.pump(const Duration(milliseconds: 1500));
    expect(find.byType(Wordmark), findsOneWidget);
    await t.pumpAndSettle();
    expect(find.byType(Wordmark), findsNothing);
    await t.tap(find.text('πατήματα 0'));
    await t.pump();
    expect(find.text('πατήματα 1'), findsOneWidget);
  });

  testWidgets('ένα πάτημα το προσπερνάει, χωρίς να πατηθεί κάτι από κάτω', (t) async {
    await _pump(t);
    await t.pump(const Duration(milliseconds: 200));
    await t.tapAt(t.getCenter(find.byType(Opening)));
    await t.pump();
    await t.pump(const Duration(milliseconds: 1500));
    await t.pump();
    expect(find.byType(Wordmark), findsNothing);
    expect(find.text('πατήματα 0'), findsOneWidget);
  });

  testWidgets('με «Λιγότερη κίνηση» δεν εμφανίζεται', (t) async {
    await _pump(t, still: true);
    expect(find.byType(Wordmark), findsNothing);
  });
}
