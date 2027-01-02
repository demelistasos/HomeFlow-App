// HomeFlow · Κοινά κομμάτια της οθόνης
import 'dart:ui';

import 'package:flutter/material.dart';
import 'glyph.dart';
export 'glyph.dart';

import 'theme.dart';

/// Χρωματιστό φόντο με απαλές κηλίδες (όπως η εμφάνιση «Γυαλί»)
class GlassBackground extends StatelessWidget {
  const GlassBackground({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final c = context.hf;
    Widget blob(Alignment a, Color col, double size) => Align(
          alignment: a,
          child: Container(width: size, height: size, decoration: BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [col, col.withValues(alpha: 0)]))),
        );
    return Container(
      color: c.bg,
      child: Stack(children: [
        Positioned.fill(
          child: LayoutBuilder(builder: (ctx, bc) {
            final s = bc.biggest.longestSide;
            return Stack(children: [
              blob(const Alignment(-1.1, -1.2), c.blobs[0], s * .7),
              blob(const Alignment(1.1, -1.1), c.blobs[1], s * .6),
              blob(const Alignment(1, 1.2), c.blobs[2], s * .7),
              blob(const Alignment(-1.2, 1.2), c.blobs[3], s * .65),
            ]);
          }),
        ),
        Positioned.fill(child: child),
      ]),
    );
  }
}

/// Κάρτα από «παγωμένο γυαλί»
class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.padding = const EdgeInsets.all(20), this.color, this.gradient, this.title});
  final Widget child;
  final EdgeInsets padding;
  final Color? color;
  /// σκούρο γυαλί (κάρτα του μήνα)· αντί για [color]
  final Gradient? gradient;
  final String? title;
  @override
  Widget build(BuildContext context) {
    final c = context.hf;
    final r = BorderRadius.circular(26);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: DecoratedBox(
        // απαλή σκιά κάτω από την κάρτα, όπως στο παλιό «Γυαλί»
        decoration: BoxDecoration(borderRadius: r, boxShadow: glassShadow(c)),
        child: ClipRRect(
          borderRadius: r,
          child: BackdropFilter(
            enabled: !c.solid,
            filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
            // passthrough: το γυαλί πιάνει όλο το πλάτος της κάρτας (αλλιώς περισσεύει η σκιά)
            child: Stack(fit: StackFit.passthrough, children: [
              Container(
                padding: padding,
                decoration: BoxDecoration(
                  // συμπαγής εμφάνιση: και οι χρωματιστές κάρτες χωρίς διαφάνεια
                  color: gradient != null ? null : color == null ? c.paper : c.solid ? Color.alphaBlend(color!, c.paper) : color,
                  gradient: gradient,
                  borderRadius: r,
                  border: Border.all(color: _edge(c.dark || gradient != null)),
                ),
                child: title == null
                    ? child
                    : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        GText(title!, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: c.ink)),
                        const SizedBox(height: 10),
                        child,
                      ]),
              ),
              // φωτεινή πάνω άκρη (σαν φως πάνω στο γυαλί)
              Positioned(left: 0, right: 0, top: 0, height: 22, child: IgnorePointer(child: DecoratedBox(decoration: BoxDecoration(borderRadius: BorderRadius.vertical(top: r.topLeft), gradient: _shine(c.dark || gradient != null))))),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Η ίδια κάρτα για μεγάλες λίστες, που φτιάχνουν μόνο τις γραμμές που φαίνονται.
/// Χωρίς θόλωμα: πίσω της είναι μόνο το απαλό φόντο, και δεν ξεχωρίζει.
class PanelSliver extends StatelessWidget {
  const PanelSliver({super.key, required this.sliver, required this.padding});
  final Widget sliver;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) {
    return DecoratedSliver(
      decoration: _GlassDecoration(context.hf),
      sliver: SliverPadding(padding: padding + const EdgeInsets.all(1), sliver: sliver), // 1: το πλάτος της γραμμής γύρω γύρω
    );
  }
}

/// Η όψη της Panel ζωγραφισμένη μονομιάς: σκιά (μόνο έξω από την κάρτα), χαρτί, γραμμή γύρω και φως στην πάνω άκρη
class _GlassDecoration extends Decoration {
  const _GlassDecoration(this.c);
  final Hf c;
  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) => _GlassPainter(c);
  @override
  bool operator ==(Object other) => other is _GlassDecoration && other.c == c;
  @override
  int get hashCode => c.hashCode;
}

class _GlassPainter extends BoxPainter {
  _GlassPainter(this.c);
  final Hf c;
  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration configuration) {
    final rect = offset & configuration.size!;
    final box = RRect.fromRectAndRadius(rect, const Radius.circular(26));
    final shadows = glassShadow(c);
    canvas.save();
    canvas.clipPath(Path()..fillType = PathFillType.evenOdd..addRect(rect.inflate(80))..addRRect(box));
    for (final s in shadows) { canvas.drawRRect(box.shift(s.offset).inflate(s.spreadRadius), s.toPaint()); }
    canvas.restore();
    // μέσα από το γυαλί η σκιά φαίνεται σαν απαλός τόνος
    canvas.drawRRect(box, Paint()..color = Color.alphaBlend(c.paper, shadows.last.color));
    final top = Rect.fromLTWH(rect.left, rect.top, rect.width, 22);
    canvas.save();
    canvas.clipRRect(box);
    canvas.drawRect(top, Paint()..shader = _shine(c.dark).createShader(top));
    canvas.restore();
    canvas.drawRRect(box.deflate(.5), Paint()..style = PaintingStyle.stroke..color = _edge(c.dark));
  }
}

/// Η γραμμή γύρω από την κάρτα, και το φως στην πάνω άκρη της
Color _edge(bool dark) => dark ? const Color(0x29FFFFFF) : const Color(0xD9FFFFFF);
LinearGradient _shine(bool dark) => LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, stops: const [0, .08, 1],
    colors: dark ? const [Color(0x47FFFFFF), Color(0x14FFFFFF), Color(0x00FFFFFF)] : const [Color(0xF2FFFFFF), Color(0x52FFFFFF), Color(0x00FFFFFF)]);

/// Η σκιά των καρτών του «Γυαλιού»
List<BoxShadow> glassShadow(Hf c) => c.dark
    ? const [BoxShadow(color: Color(0x4D000000), offset: Offset(0, 1), blurRadius: 2), BoxShadow(color: Color(0x99000000), offset: Offset(0, 22), blurRadius: 44, spreadRadius: -22)]
    : const [BoxShadow(color: Color(0x0F28286E), offset: Offset(0, 1), blurRadius: 2), BoxShadow(color: Color(0x4D28286E), offset: Offset(0, 22), blurRadius: 44, spreadRadius: -22)];

/// Γυαλάδα πάνω σε μπάρα (λωρίδα φωτός στο πάνω μισό)
class Sheen extends StatelessWidget {
  const Sheen({super.key, required this.child, this.radius = 6});
  final Widget child;
  final double radius;
  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Stack(children: [
          child,
          const Positioned.fill(child: IgnorePointer(child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, stops: [0, .5, .51], colors: [Color(0x66FFFFFF), Color(0x1FFFFFFF), Color(0x00FFFFFF)]))))),
        ]),
      );
}

/// Εικονίδιο σε γυαλιστερό πλακίδιο
class IconTile extends StatelessWidget {
  const IconTile(this.icon, {super.key, this.size = 34});
  final String icon;
  final double size;
  @override
  Widget build(BuildContext context) {
    final c = context.hf;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * .32),
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: c.dark ? const [Color(0x33FFFFFF), Color(0x0FFFFFFF)] : const [Color(0xFFFFFFFF), Color(0xB3FFFFFF)]),
        border: Border.all(color: c.dark ? const Color(0x24FFFFFF) : const Color(0xFFFFFFFF)),
        boxShadow: c.dark ? const [BoxShadow(color: Color(0x40000000), offset: Offset(0, 2), blurRadius: 4)] : const [BoxShadow(color: Color(0x2428286E), offset: Offset(0, 2), blurRadius: 5)],
      ),
      child: Glyph(icon, size: size * .58, color: c.ink2),
    );
  }
}

/// Το όνομα όπως γράφεται στο λογότυπο: N.I.K.O.nomy, με μικρές πράσινες τελείες.
/// Μέσα σε κείμενα γράφουμε NIKOnomy.
class Wordmark extends StatelessWidget {
  const Wordmark({super.key, required this.size});
  final double size;

  @override
  Widget build(BuildContext context) {
    final dot = TextSpan(text: '.', style: TextStyle(fontSize: size * .55, color: context.hf.inc));
    return Text.rich(
      TextSpan(children: [
        for (final l in const ['N', 'I', 'K', 'O']) ...[TextSpan(text: l), dot],
        const TextSpan(text: 'nomy', style: TextStyle(fontWeight: FontWeight.w400)),
      ]),
      style: TextStyle(fontSize: size, fontWeight: FontWeight.w900),
      maxLines: 1,
      softWrap: false,
      semanticsLabel: 'NIKOnomy',
    );
  }
}

/// Κείμενο με <b>…</b> για τα έντονα (όπως οι υπενθυμίσεις του παλιού HomeFlow)
class BoldText extends StatelessWidget {
  const BoldText(this.text, {super.key, this.style});
  final String text;
  final TextStyle? style;
  @override
  Widget build(BuildContext context) {
    final spans = <TextSpan>[];
    final re = RegExp(r'<b>(.*?)</b>');
    var i = 0;
    for (final m in re.allMatches(text)) {
      if (m.start > i) spans.add(TextSpan(text: text.substring(i, m.start)));
      spans.add(TextSpan(text: m.group(1), style: const TextStyle(fontWeight: FontWeight.w800)));
      i = m.end;
    }
    if (i < text.length) spans.add(TextSpan(text: text.substring(i)));
    return Text.rich(TextSpan(children: spans), style: style ?? DefaultTextStyle.of(context).style);
  }
}

class TabItem {
  const TabItem(this.k, this.label, {this.icon, this.count = 0, this.alert = false});
  final String k, label;
  final String? icon;
  final int count;
  final bool alert;
}

/// Καρτέλες (tabs) σε μία γραμμή που κυλάει
class HfTabs extends StatelessWidget {
  const HfTabs({super.key, required this.items, required this.current, required this.onSelect});
  final List<TabItem> items;
  final String current;
  final ValueChanged<String> onSelect;
  @override
  Widget build(BuildContext context) {
    final c = context.hf;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          for (final i in items)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Material(
                color: i.k == current ? Colors.transparent : c.soft,
                shape: StadiumBorder(side: BorderSide(color: i.k == current ? Colors.transparent : c.line)),
                clipBehavior: Clip.antiAlias,
                child: Ink(
                  decoration: i.k == current ? selectedDecoration(c) : null,
                  child: InkWell(
                  customBorder: const StadiumBorder(),
                  onTap: () => onSelect(i.k),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      if (i.icon != null) Padding(padding: const EdgeInsets.only(right: 6), child: Glyph(i.icon!, size: 16, color: i.k == current ? selectedInk(c) : c.ink2)),
                      Text(i.label, style: TextStyle(fontWeight: i.k == current ? FontWeight.w800 : FontWeight.w600, color: i.k == current ? selectedInk(c) : c.ink2)),
                      if (i.count > 0)
                        Container(
                          margin: const EdgeInsets.only(left: 6),
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                          decoration: BoxDecoration(color: i.alert ? c.exp : c.brandSoft, borderRadius: BorderRadius.circular(20)),
                          child: Text('${i.count}', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: i.alert ? Colors.white : c.brand)),
                        ),
                    ]),
                  ),
                  ),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}

/// Γραμμή με εικονίδιο, τίτλο, υπότιτλο, ποσό και κουμπιά (όπως το .planned-row)
class RowItem extends StatelessWidget {
  const RowItem({super.key, required this.icon, required this.title, this.sub, this.subColor, this.amount, this.amountColor, this.actions = const [], this.onTap});
  final String icon;
  final Widget title;
  final String? sub;
  final Color? subColor;
  final String? amount;
  final Color? amountColor;
  final List<Widget> actions;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final c = context.hf;
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
        child: LayoutBuilder(builder: (ctx, bc) {
          final narrow = bc.maxWidth < 520;
          final main = Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 44, child: Align(alignment: Alignment.topLeft, child: IconTile(icon))),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                DefaultTextStyle.merge(style: TextStyle(fontSize: 16, color: c.ink), child: title),
                if (sub != null && sub!.isNotEmpty) Text(sub!, style: TextStyle(fontSize: 14, color: subColor ?? c.ink3)),
              ]),
            ),
            if (amount != null) Padding(padding: const EdgeInsets.only(left: 8), child: Text(amount!, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: amountColor ?? c.ink, fontFeatures: const [FontFeature.tabularFigures()]))),
            if (!narrow && actions.isNotEmpty) ...[const SizedBox(width: 10), Wrap(spacing: 6, children: actions)],
          ]);
          if (!narrow || actions.isEmpty) return main;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            main,
            Padding(padding: const EdgeInsets.only(left: 44, top: 6), child: Wrap(spacing: 6, runSpacing: 6, children: actions)),
          ]);
        }),
      ),
    );
  }
}

class EmptyNote extends StatelessWidget {
  const EmptyNote(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 18),
        child: GText(text, textAlign: TextAlign.center, style: TextStyle(color: context.hf.ink3, fontSize: 16)),
      );
}

/// Μικρό κουμπί (κύριο ή απλό)
Widget smallBtn(BuildContext context, String label, VoidCallback onPressed, {bool primary = false, Color? color}) {
  final c = context.hf;
  const pad = EdgeInsets.symmetric(horizontal: 12, vertical: 8);
  return primary
      ? FilledButton(onPressed: onPressed, style: FilledButton.styleFrom(backgroundColor: color ?? c.brand, padding: pad, minimumSize: const Size(0, 36)), child: GText(label))
      : OutlinedButton(onPressed: onPressed, style: OutlinedButton.styleFrom(padding: pad, minimumSize: const Size(0, 36)), child: GText(label));
}

/// Επικεφαλίδα σελίδας: τίτλος αριστερά, κουμπιά δεξιά (στο κινητό από κάτω)
Widget pageHead(BuildContext context, Widget title, List<Widget> actions) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, alignment: WrapAlignment.spaceBetween, children: [
        DefaultTextStyle.merge(style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800), child: title),
        Wrap(spacing: 8, runSpacing: 8, children: actions),
      ]),
    );

/// Κάρτα με ετικέτα, μεγάλη τιμή και υπότιτλο (.card)
class StatCard extends StatelessWidget {
  const StatCard({super.key, required this.label, this.value, this.valueWidget, this.sub, this.subWidget, this.color, this.width = 300});
  final String label;
  final String? value, sub;
  final Widget? valueWidget, subWidget;
  final Color? color;
  final double width;
  @override
  Widget build(BuildContext context) {
    final c = context.hf;
    return SizedBox(
      width: width,
      child: Panel(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: TextStyle(color: c.ink2, fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          valueWidget ?? Text(value ?? '', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: color ?? c.ink, fontFeatures: const [FontFeature.tabularFigures()])),
          if (subWidget != null) Padding(padding: const EdgeInsets.only(top: 4), child: subWidget!),
          if (sub != null && sub!.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(sub!, style: TextStyle(color: c.ink3, fontSize: 14))),
        ]),
      ),
    );
  }
}

/// Χωρίς κίνηση στα παράθυρα όταν το ζητά ο χρήστης (Ρυθμίσεις ή ρύθμιση της συσκευής)
AnimationStyle? motionStyle(BuildContext context) => MediaQuery.disableAnimationsOf(context) ? AnimationStyle.noAnimation : null;

/// Στενή οθόνη (κινητό): πιο μαζεμένη διάταξη
bool isPhone(BuildContext context) => MediaQuery.sizeOf(context).width < 600;

/// Ένα από τα δύο μικρότερα ποσά της [TotalsCard]
class TotalsPart {
  const TotalsPart({required this.label, required this.value, this.color, this.sub, this.onTap, this.tooltip});
  final String label, value;
  final Color? color;
  final String? sub, tooltip;
  final VoidCallback? onTap;
}

/// Στο κινητό: μία κάρτα με το βασικό ποσό και τα μικρότερα ανά δύο, στη θέση των [StatCard]
class TotalsCard extends StatelessWidget {
  const TotalsCard({super.key, required this.label, required this.value, this.color, this.note, this.noteColor, this.parts = const []});
  final String label, value;
  final Color? color, noteColor;
  final String? note;
  final List<TotalsPart> parts;

  @override
  Widget build(BuildContext context) {
    final c = context.hf;
    const tab = [FontFeature.tabularFigures()];
    Widget part(TotalsPart p) {
      final body = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text(p.label, style: TextStyle(color: c.ink3, fontSize: 13)),
        FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
            child: Text(p.value, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: p.color ?? c.ink, fontFeatures: tab))),
        if (p.sub != null) Text(p.sub!, style: TextStyle(color: c.ink3, fontSize: 13)),
      ]);
      if (p.onTap == null) return body;
      return Tooltip(
        message: p.tooltip ?? '',
        child: InkWell(borderRadius: BorderRadius.circular(10), onTap: p.onTap, child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 48), child: body)),
      );
    }

    return Panel(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(label, style: TextStyle(color: c.ink2, fontWeight: FontWeight.w600)),
        Wrap(spacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
          FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
              child: Text(value, style: TextStyle(fontSize: 32, fontWeight: FontWeight.w800, letterSpacing: -.5, color: color ?? c.ink, fontFeatures: tab))),
          if (note != null) Text(note!, style: TextStyle(color: noteColor ?? c.ink3, fontSize: 14, fontWeight: noteColor != null ? FontWeight.w700 : null)),
        ]),
        for (var i = 0; i < parts.length; i += 2) ...[
          i == 0 ? Divider(height: 22, thickness: 1, color: c.line) : const SizedBox(height: 12),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: part(parts[i])),
            const SizedBox(width: 16),
            Expanded(child: i + 1 < parts.length ? part(parts[i + 1]) : const SizedBox.shrink()),
          ]),
        ],
      ]),
    );
  }
}

/// Πίνακας (.data): επικεφαλίδες και γραμμές· στα στενά κυλάει οριζόντια
class HfTable extends StatelessWidget {
  const HfTable({super.key, required this.headers, required this.rows, this.right = const {}, this.minWidth = 0, this.onTap});
  final List<String> headers;
  final List<List<Widget>> rows;
  final Set<int> right;
  final double minWidth;
  final void Function(int row)? onTap;
  @override
  Widget build(BuildContext context) {
    final c = context.hf;
    Widget cell(Widget w, int i, {bool head = false}) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
          child: Align(alignment: right.contains(i) ? Alignment.centerRight : Alignment.centerLeft, child: head ? DefaultTextStyle.merge(style: TextStyle(fontWeight: FontWeight.w800, color: c.ink2, fontSize: 14), child: w) : w),
        );
    return LayoutBuilder(builder: (ctx, bc) {
      final w = bc.maxWidth < minWidth ? minWidth : bc.maxWidth;
      final table = SizedBox(
        width: w,
        child: Table(
          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
          children: [
            TableRow(decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.line2, width: 2))), children: [for (var i = 0; i < headers.length; i++) cell(Text(headers[i]), i, head: true)]),
            for (var r = 0; r < rows.length; r++)
              TableRow(
                decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.line))),
                children: [
                  for (var i = 0; i < rows[r].length; i++)
                    onTap == null ? cell(rows[r][i], i) : TableRowInkWell(onTap: () => onTap!(r), child: cell(rows[r][i], i)),
                ],
              ),
          ],
        ),
      );
      return bc.maxWidth < minWidth ? SingleChildScrollView(scrollDirection: Axis.horizontal, child: table) : table;
    });
  }
}

/// Πλέγμα από κάρτες (.tenant-grid)
Widget cardGrid(List<Widget> cards, {double min = 340}) => LayoutBuilder(builder: (ctx, bc) {
      final cols = (bc.maxWidth / min).floor().clamp(1, 4);
      final w = (bc.maxWidth - (cols - 1) * 14) / cols;
      return Wrap(spacing: 14, runSpacing: 0, children: [for (final c in cards) SizedBox(width: w, child: c)]);
    });

/// Κουμπιά ◀ τίτλος ▶
Widget yearNav(BuildContext context, String title, VoidCallback prev, VoidCallback next) => Row(mainAxisSize: MainAxisSize.min, children: [
      IconButton.outlined(tooltip: 'Πίσω', onPressed: prev, icon: const Icon(Icons.chevron_left_rounded)),
      Padding(padding: const EdgeInsets.symmetric(horizontal: 10), child: Text(title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800))),
      IconButton.outlined(tooltip: 'Μπροστά', onPressed: next, icon: const Icon(Icons.chevron_right_rounded)),
    ]);

/// Όνομα (ενοικιαστή, προσώπου, αυτοκινήτου…) σε τίτλο κάρτας.
/// Μία λέξη δεν σπάει ποτέ: αν δεν χωράει, μικραίνει λίγο. Πολλές λέξεις μένουν σε μία γραμμή
/// αν χωράνε· αλλιώς μοιράζονται ισόρροπα σε δύο γραμμές (όχι μία μεγάλη και μία λέξη μόνη της).
class NameText extends StatelessWidget {
  const NameText(this.text, {super.key, this.style = const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)});
  final String text;
  final TextStyle style;

  /// Πού χωρίζεται το κείμενο: ίδιο αν χωράει, αλλιώς σε δύο γραμμές με το μικρότερο δυνατό πλάτος
  static String split(String text, double maxW, double Function(String) width) {
    final s = text.trim();
    final words = s.split(RegExp(r'\s+'));
    if (words.length < 2 || width(s) <= maxW) return s;
    var best = 1;
    var bestW = double.infinity;
    for (var i = 1; i < words.length; i++) {
      final a = width(words.take(i).join(' ')), b = width(words.skip(i).join(' '));
      final m = a > b ? a : b;
      if (m < bestW) { bestW = m; best = i; }
    }
    return '${words.take(best).join(' ')}\n${words.skip(best).join(' ')}';
  }

  @override
  Widget build(BuildContext context) {
    final st = DefaultTextStyle.of(context).style.merge(style);
    final scaler = MediaQuery.textScalerOf(context);
    final dir = Directionality.of(context);
    return LayoutBuilder(builder: (context, box) {
      final maxW = box.maxWidth.isFinite ? box.maxWidth : MediaQuery.sizeOf(context).width - 96;
      double width(String s) => (TextPainter(text: TextSpan(text: s, style: st), textDirection: dir, textScaler: scaler, maxLines: 1)..layout()).width;
      return ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxW),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: GText(split(text, maxW, width), style: style, softWrap: false),
        ),
      );
    });
  }
}
