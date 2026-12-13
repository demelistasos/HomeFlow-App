// HomeFlow · Γραφήματα (charts.js): μπάρες με στρογγυλή κορυφή, ομαλή καμπύλη με σκίαση, ντόνατ με κενά,
// και ταμπελάκι με το ποσό στο πέρασμα του ποντικιού ή στο άγγιγμα. Χωράνε σε όποιο πλάτος.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/format.dart';
import 'theme.dart';

/// «1,2χ», «3εκ» για τον άξονα
String chK(num v) {
  final a = v.abs();
  String f(num x) => numFmt(x, decimals: 1, minDecimals: 0);
  return (v < 0 ? '−' : '') + (a >= 1e6 ? '${f(a / 1e6)}εκ' : a >= 1000 ? '${f(a / 1000)}χ' : int0(a));
}

double chStep(double raw) {
  final p = math.pow(10, (math.log(raw <= 0 ? 1 : raw) / math.ln10).floor()).toDouble();
  final n = raw / p;
  return (n <= 1 ? 1 : n <= 2 ? 2 : n <= 5 ? 5 : 10) * p;
}

class ChartSeries {
  const ChartSeries(this.name, this.values, this.color);
  final String name;
  final List<double?> values;
  final Color color;
}

const _axis = TextStyle(fontFamily: 'Commissioner', fontSize: 12, fontWeight: FontWeight.w600);

/// Το ταμπελάκι: τίτλος και γραμμές
class _Tip extends StatelessWidget {
  const _Tip(this.lines);
  final List<String> lines;
  @override
  Widget build(BuildContext context) {
    final c = context.hf;
    return IgnorePointer(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(color: c.dark ? const Color(0xF0262A4E) : const Color(0xF012142B), borderRadius: BorderRadius.circular(12), boxShadow: const [BoxShadow(blurRadius: 14, color: Color(0x33000000))]),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(lines.first, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14)),
          for (final l in lines.skip(1)) Text(l, style: const TextStyle(color: Color(0xFFE5E7F5), fontSize: 13)),
        ]),
      ),
    );
  }
}

Widget _legend(BuildContext context, List<(String, Color, bool)> items) => Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(spacing: 16, runSpacing: 6, children: [
        for (final (n, col, dash) in items)
          Row(mainAxisSize: MainAxisSize.min, children: [
            Container(width: dash ? 18 : 12, height: dash ? 3 : 12, decoration: BoxDecoration(color: col, borderRadius: BorderRadius.circular(dash ? 2 : 4))),
            const SizedBox(width: 6),
            Text(n, style: TextStyle(color: context.hf.ink2, fontSize: 14, fontWeight: FontWeight.w600)),
          ]),
      ]),
    );

/// Κοινό: κουτί με σημείο που δείχνει το ποντίκι/δάχτυλο και ταμπελάκι
class _Hover extends StatefulWidget {
  const _Hover({required this.height, required this.index, required this.tip, required this.paint, this.onTap});
  final double height;
  final int? Function(Offset p, Size s) index;
  final List<String> Function(int i) tip;
  final CustomPainter Function(int? hover, Color ink3, Hf c) paint;
  final void Function(int i)? onTap;
  @override
  State<_Hover> createState() => _HoverState();
}

class _HoverState extends State<_Hover> {
  int? hover;
  Offset pos = Offset.zero;
  @override
  Widget build(BuildContext context) {
    final c = context.hf;
    return LayoutBuilder(builder: (ctx, bc) {
      final size = Size(bc.maxWidth, widget.height);
      void at(Offset p) => setState(() { pos = p; hover = widget.index(p, size); });
      return MouseRegion(
        onHover: (e) => at(e.localPosition),
        onExit: (_) => setState(() => hover = null),
        cursor: widget.onTap != null && hover != null ? SystemMouseCursors.click : MouseCursor.defer,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (e) => at(e.localPosition),
          onTapUp: (e) { final i = widget.index(e.localPosition, size); if (i != null) widget.onTap?.call(i); },
          child: SizedBox(
            width: size.width,
            height: size.height,
            child: Stack(clipBehavior: Clip.none, children: [
              Positioned.fill(child: CustomPaint(painter: widget.paint(hover, c.ink3, c))),
              if (hover != null)
                Positioned(
                  left: pos.dx > size.width - 190 ? null : pos.dx + 14,
                  right: pos.dx > size.width - 190 ? size.width - pos.dx + 14 : null,
                  top: math.max(0, pos.dy - 70),
                  child: _Tip(widget.tip(hover!)),
                ),
            ]),
          ),
        ),
      );
    });
  }
}

TextPainter _tp(String s, TextStyle st) => TextPainter(text: TextSpan(text: s, style: st), textDirection: TextDirection.ltr)..layout();

void _grid(Canvas cv, Size s, double l, double r, double Function(double) y, double lo, double top, double step, Hf c, {bool baseLine = true}) {
  final gp = Paint()..color = c.line..strokeWidth = 1;
  for (var v = lo; v <= top + 1e-6; v += step) {
    final yy = y(v);
    cv.drawLine(Offset(l, yy), Offset(s.width - r, yy), v == 0 && baseLine ? (Paint()..color = c.line2..strokeWidth = 1.5) : gp);
    final t = _tp(chK(v), _axis.copyWith(color: c.ink3));
    t.paint(cv, Offset(l - 6 - t.width, yy - t.height / 2));
  }
}

// ======================= μπάρες =======================
/// Ομαδοποιημένες μπάρες, με προαιρετική διακεκομμένη γραμμή (π.χ. πέρσι)
class BarChart extends StatelessWidget {
  const BarChart({super.key, required this.labels, required this.series, this.line, this.height = 280, this.fmt = eur, required this.tipHead, this.onTap});
  final List<String> labels;
  final List<ChartSeries> series;
  final ChartSeries? line;
  final double height;
  final String Function(num) fmt;
  final String Function(int i) tipHead;
  final void Function(int i)? onTap;

  @override
  Widget build(BuildContext context) {
    const l = 46.0, r = 6.0, t = 14.0, b = 30.0;
    final n = labels.length;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _Hover(
        height: height,
        onTap: onTap,
        index: (p, s) {
          if (p.dx < l || p.dx > s.width - r || n == 0) return null;
          return ((p.dx - l) / ((s.width - l - r) / n)).floor().clamp(0, n - 1);
        },
        tip: (i) => [
          tipHead(i),
          for (final s in series) if (s.values[i] != null) '${s.name}: ${fmt(s.values[i]!)}',
          if (line != null && line!.values[i] != null) '${line!.name}: ${fmt(line!.values[i]!)}',
        ],
        paint: (hover, _, c) => _BarPainter(this, hover, c, l, r, t, b),
      ),
      _legend(context, [for (final s in series) (s.name, s.color, false), if (line != null) (line!.name, line!.color, true)]),
    ]);
  }
}

class _BarPainter extends CustomPainter {
  _BarPainter(this.w, this.hover, this.c, this.l, this.r, this.t, this.b);
  final BarChart w;
  final int? hover;
  final Hf c;
  final double l, r, t, b;
  @override
  void paint(Canvas cv, Size s) {
    final all = [for (final x in w.series) ...x.values, ...?w.line?.values].whereType<double>();
    final mx = math.max(1.0, all.isEmpty ? 1.0 : all.reduce(math.max));
    final step = chStep(mx / 4), top = (mx / step).ceil() * step;
    double y(double v) => t + (s.height - t - b) * (1 - v / top);
    _grid(cv, s, l, r, y, 0, top, step, c);
    final n = w.labels.length;
    if (n == 0) return;
    final gw = (s.width - l - r) / n, k = w.series.length;
    final inner = gw * (n > 16 ? .78 : .62);
    final bw = math.min(46.0, (inner - (k - 1) * 3) / k);
    final grp = bw * k + (k - 1) * 3;
    final every = math.max(1, (n * 34 / (s.width - l - r)).ceil());
    for (var i = 0; i < n; i++) {
      final cx = l + i * gw + gw / 2, x0 = cx - grp / 2;
      if (hover == i) cv.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(l + i * gw + 1, t, gw - 2, s.height - t - b), const Radius.circular(10)), Paint()..color = c.track);
      for (var j = 0; j < k; j++) {
        final v = w.series[j].values[i];
        if (v == null || v <= 0) continue;
        final rect = Rect.fromLTRB(x0 + j * (bw + 3), y(v), x0 + j * (bw + 3) + bw, y(0));
        if (rect.height < .5) continue;
        final rad = Radius.circular(math.min(7, math.min(bw / 2, rect.height)));
        final col = w.series[j].color;
        cv.drawRRect(RRect.fromRectAndCorners(rect, topLeft: rad, topRight: rad),
            Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [col, col.withValues(alpha: .55)]).createShader(rect));
      }
      if (i % every == 0) {
        final tp = _tp(w.labels[i], _axis.copyWith(color: c.ink3));
        tp.paint(cv, Offset(cx - tp.width / 2, s.height - b + 8));
      }
    }
    final ln = w.line;
    if (ln != null) {
      final pts = [for (var i = 0; i < n; i++) if (ln.values[i] != null) Offset(l + i * gw + gw / 2, y(ln.values[i]!))];
      _dashed(cv, smoothPath(pts), Paint()..color = ln.color..strokeWidth = 2.5..style = PaintingStyle.stroke);
      for (final p in pts) {
        cv.drawCircle(p, 4, Paint()..color = c.dark ? const Color(0xFF171A33) : Colors.white);
        cv.drawCircle(p, 4, Paint()..color = ln.color..style = PaintingStyle.stroke..strokeWidth = 2.5);
      }
    }
  }

  void _dashed(Canvas cv, Path p, Paint paint) {
    for (final m in p.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 12) { cv.drawPath(m.extractPath(d, math.min(d + 7, m.length)), paint); }
    }
  }

  @override
  bool shouldRepaint(covariant _BarPainter o) => true;
}

/// Ομαλή καμπύλη (monotone): δεν «φουσκώνει» πάνω από τα σημεία
Path smoothPath(List<Offset> p) {
  final path = Path();
  if (p.isEmpty) return path;
  path.moveTo(p[0].dx, p[0].dy);
  if (p.length < 3) { for (final q in p.skip(1)) { path.lineTo(q.dx, q.dy); } return path; }
  final n = p.length;
  final d = [for (var i = 0; i < n - 1; i++) (p[i + 1].dy - p[i].dy) / (p[i + 1].dx - p[i].dx)];
  final m = List<double>.filled(n, 0);
  m[0] = d[0];
  m[n - 1] = d[n - 2];
  for (var i = 1; i < n - 1; i++) { m[i] = d[i - 1] * d[i] <= 0 ? 0 : (d[i - 1] + d[i]) / 2; }
  for (var i = 0; i < n - 1; i++) {
    final h = (p[i + 1].dx - p[i].dx) / 3;
    path.cubicTo(p[i].dx + h, p[i].dy + m[i] * h, p[i + 1].dx - h, p[i + 1].dy - m[i + 1] * h, p[i + 1].dx, p[i + 1].dy);
  }
  return path;
}

// ======================= καμπύλη =======================
/// Καμπύλη με σκίαση (σύνολο χρημάτων, υπόλοιπο λογαριασμού)
class AreaChart extends StatelessWidget {
  const AreaChart({super.key, required this.labels, required this.values, required this.color, this.height = 240, this.fmt = eur0, this.tips, this.fromZero = true});
  final List<String> labels;
  final List<double> values;
  final Color color;
  final double height;
  final String Function(num) fmt;
  final List<String>? tips;
  final bool fromZero;
  @override
  Widget build(BuildContext context) {
    if (values.length < 2) return const SizedBox.shrink();
    const l = 50.0, r = 14.0;
    final n = values.length;
    return _Hover(
      height: height,
      index: (p, s) => p.dx < l - 10 ? null : (((p.dx - l) / ((s.width - l - r) / (n - 1))).round()).clamp(0, n - 1),
      tip: (i) => [tips != null ? tips![i] : labels[i], fmt(values[i])],
      paint: (hover, _, c) => _AreaPainter(this, hover, c, l, r),
    );
  }
}

class _AreaPainter extends CustomPainter {
  _AreaPainter(this.w, this.hover, this.c, this.l, this.r);
  final AreaChart w;
  final int? hover;
  final Hf c;
  final double l, r;
  @override
  void paint(Canvas cv, Size s) {
    const t = 20.0, b = 30.0;
    final vs = w.values, n = vs.length;
    var mn = w.fromZero ? math.min(0.0, vs.reduce(math.min)) : vs.reduce(math.min), mx = vs.reduce(math.max);
    if (!w.fromZero) {
      final padV = (mx - mn) * .15 == 0 ? (mx.abs() * .05 == 0 ? 1.0 : mx.abs() * .05) : (mx - mn) * .15;
      final pos = mn >= 0;
      mn -= padV;
      mx += padV;
      if (pos && mn < 0) mn = 0;
    }
    final step = chStep((mx - mn == 0 ? 1 : mx - mn) / 4), lo = (mn / step).floor() * step, top = (mx / step).ceil() * step;
    double y(double v) => t + (s.height - t - b) * (1 - (v - lo) / (top - lo == 0 ? 1 : top - lo));
    double x(int i) => l + (s.width - l - r) * i / (n - 1);
    _grid(cv, s, l, r, y, lo, top, step, c, baseLine: false);
    final pts = [for (var i = 0; i < n; i++) Offset(x(i), y(vs[i]))];
    final path = smoothPath(pts);
    final area = Path.from(path)..lineTo(pts.last.dx, y(lo))..lineTo(pts.first.dx, y(lo))..close();
    cv.drawPath(area, Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [w.color.withValues(alpha: .32), w.color.withValues(alpha: 0)]).createShader(Rect.fromLTRB(0, t, s.width, s.height - b)));
    cv.drawPath(path, Paint()..color = w.color..strokeWidth = 3..style = PaintingStyle.stroke..strokeCap = StrokeCap.round);
    final every = math.max(1, (n * 70 / (s.width - l - r)).ceil());
    for (var i = 0; i < n; i++) {
      if (i % every != 0 && i != n - 1) continue;
      if (i != n - 1 && n - 1 - i < every) continue;
      final tp = _tp(w.labels[i], _axis.copyWith(color: c.ink3));
      final dx = i == 0 ? x(i) : i == n - 1 ? x(i) - tp.width : x(i) - tp.width / 2;
      tp.paint(cv, Offset(dx, s.height - b + 8));
    }
    final paper = c.dark ? const Color(0xFF171A33) : Colors.white;
    cv.drawCircle(pts.last, 11, Paint()..color = w.color.withValues(alpha: .2));
    cv.drawCircle(pts.last, 6, Paint()..color = w.color);
    cv.drawCircle(pts.last, 6, Paint()..color = paper..style = PaintingStyle.stroke..strokeWidth = 3);
    final h = hover;
    if (h != null) {
      cv.drawLine(Offset(x(h), t), Offset(x(h), s.height - b), Paint()..color = c.line2..strokeWidth = 1.5);
      cv.drawCircle(pts[h], 5, Paint()..color = paper);
      cv.drawCircle(pts[h], 5, Paint()..color = w.color..style = PaintingStyle.stroke..strokeWidth = 3);
    }
  }

  @override
  bool shouldRepaint(covariant _AreaPainter o) => true;
}

// ======================= ντόνατ =======================
class DonutPart {
  const DonutPart(this.label, this.v, this.color);
  final String label;
  final double v;
  final Color color;
}

class DonutChart extends StatefulWidget {
  const DonutChart({super.key, required this.parts, this.sub = 'Σύνολο', this.fmt = eur0, this.size = 220, this.onTap});
  final List<DonutPart> parts;
  final String sub;
  final String Function(num) fmt;
  final double size;
  final void Function(int i)? onTap;
  @override
  State<DonutChart> createState() => _DonutState();
}

class _DonutState extends State<DonutChart> {
  int? hover;
  int? _at(Offset p) {
    final s = widget.size, cx = s / 2;
    final d = (p - Offset(cx, cx)).distance;
    if (d < s * .38 - s * .07 - 4 || d > s * .38 + s * .07 + 4) return null;
    var a = math.atan2(p.dy - cx, p.dx - cx) + math.pi / 2;
    if (a < 0) a += 2 * math.pi;
    final tot = widget.parts.fold<double>(0, (x, q) => x + q.v);
    var acc = 0.0;
    for (var i = 0; i < widget.parts.length; i++) { acc += widget.parts[i].v / tot * 2 * math.pi; if (a <= acc) return i; }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.hf;
    final tot = widget.parts.fold<double>(0, (x, q) => x + q.v);
    if (tot <= 0) return const SizedBox.shrink();
    final h = hover;
    return MouseRegion(
      onHover: (e) => setState(() => hover = _at(e.localPosition)),
      onExit: (_) => setState(() => hover = null),
      cursor: widget.onTap != null && hover != null ? SystemMouseCursors.click : MouseCursor.defer,
      child: GestureDetector(
        onTapUp: (e) { final i = _at(e.localPosition); if (i != null) widget.onTap?.call(i); },
        child: SizedBox(
          width: widget.size,
          height: widget.size,
          child: Stack(alignment: Alignment.center, children: [
            CustomPaint(size: Size.square(widget.size), painter: _DonutPainter(widget.parts, h, c)),
            Column(mainAxisSize: MainAxisSize.min, children: [
              Text(h == null ? widget.sub : widget.parts[h].label, textAlign: TextAlign.center, style: TextStyle(color: c.ink3, fontSize: 13, fontWeight: FontWeight.w600)),
              Text(widget.fmt(h == null ? tot : widget.parts[h].v), style: TextStyle(color: c.ink, fontSize: 20, fontWeight: FontWeight.w800)),
              if (h != null) Text('${(widget.parts[h].v / tot * 100).round()}%', style: TextStyle(color: c.ink3, fontSize: 13)),
            ]),
          ]),
        ),
      ),
    );
  }
}

class _DonutPainter extends CustomPainter {
  _DonutPainter(this.parts, this.hover, this.c);
  final List<DonutPart> parts;
  final int? hover;
  final Hf c;
  @override
  void paint(Canvas cv, Size s) {
    final r = s.width * .38, sw = s.width * .14, cen = Offset(s.width / 2, s.width / 2);
    final rect = Rect.fromCircle(center: cen, radius: r);
    cv.drawCircle(cen, r, Paint()..color = c.track..style = PaintingStyle.stroke..strokeWidth = sw);
    final tot = parts.fold<double>(0, (x, q) => x + q.v);
    final gap = parts.length > 1 ? 6 / r : 0.0;
    var a = -math.pi / 2;
    for (var i = 0; i < parts.length; i++) {
      final len = parts[i].v / tot * 2 * math.pi;
      final vis = math.max(.01, len - gap);
      cv.drawArc(rect, a, vis, false, Paint()..color = parts[i].color..style = PaintingStyle.stroke..strokeWidth = hover == i ? sw + 6 : sw);
      a += len;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter o) => true;
}
