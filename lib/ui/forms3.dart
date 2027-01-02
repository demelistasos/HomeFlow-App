// HomeFlow · Παράθυρα της Φάσης 3: ενοικιαστής, ξενοίκιασμα, εφορία, οφειλές, αυτοκίνητα, χωράφι, ΔΕΗ
// (dialogs/main.js, dialogs/more.js, actions.js)
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/state.dart';
import '../core/format.dart';
import '../data/currency.dart';
import '../data/db.dart';
import '../data/model.dart';
import '../data/phase3.dart';
import '../data/phase4.dart';
import '../data/tx.dart';
import '../data/storage.dart' show isDesktop;
import 'charts.dart';
import 'exports.dart';
import 'files.dart';
import 'forms.dart';
import 'theme.dart';
import 'widgets.dart';

part 'forms4.dart';

// ======================= κοινά κομμάτια =======================
/// «✓ Πλήρωσε», «Μερικώς…», «✗ Δεν πλήρωσε»
Widget statusPill(BuildContext context, String text, String cls) {
  final c = context.hf;
  final (bg, fg) = switch (cls) { 'ok' => (c.incSoft, c.inc), 'part' => (c.warnSoft, c.warn), 'late' => (c.expSoft, c.exp), _ => (c.soft, c.ink2) };
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
    child: Text(text, style: TextStyle(color: fg, fontWeight: FontWeight.w800, fontSize: 14)),
  );
}

/// «Οφειλή 100 €» / «Πιστωτικό υπόλοιπο…» / «Χωρίς οφειλή ✓»
Widget balanceText(BuildContext context, double b, {String owes = 'Οφειλή', String over = 'Πιστωτικό υπόλοιπο', double size = 18}) {
  final c = context.hf;
  if (b > 0.005) return Text.rich(TextSpan(children: [TextSpan(text: '$owes '), TextSpan(text: eur(b), style: const TextStyle(fontWeight: FontWeight.w800))]), style: TextStyle(color: c.exp, fontSize: size));
  if (b < -0.005) return Text.rich(TextSpan(children: [TextSpan(text: '$over '), TextSpan(text: eur(-b), style: const TextStyle(fontWeight: FontWeight.w800))]), style: TextStyle(color: c.inc, fontSize: size));
  return Text('Χωρίς οφειλή ✓', style: TextStyle(color: c.inc, fontWeight: FontWeight.w800, fontSize: size));
}

/// Το «σήμα» του αυτοκινήτου: κύκλος στο χρώμα του με το είδος του ή τη φωτογραφία του
class CarBadge extends StatelessWidget {
  const CarBadge({super.key, required this.photo, required this.type, required this.color, this.size = 48});
  final String photo, type, color;
  final double size;
  @override
  Widget build(BuildContext context) {
    final c = context.hf;
    final col = carColor({'color': color});
    final bytes = photo.startsWith('data:') ? _dataBytes(photo) : null;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(shape: BoxShape.circle, color: col != null ? Color(col.$3).withValues(alpha: .22) : c.soft, border: Border.all(color: col != null ? Color(col.$3) : c.line2, width: 3)),
      clipBehavior: Clip.antiAlias,
      alignment: Alignment.center,
      child: bytes != null ? Image.memory(bytes, width: size, height: size, fit: BoxFit.cover) : Text(type.isEmpty ? '🚗' : type, style: TextStyle(fontSize: size * .5)),
    );
  }
}

Uint8List? _dataBytes(String url) {
  try { return base64Decode(url.substring(url.indexOf(',') + 1)); } catch (_) { return null; }
}

/// Φωτογραφία από τον υπολογιστή: μικραίνει σε τετράγωνο 256×256 και μπαίνει μέσα στα δεδομένα
Future<String?> pickPhoto(AppState app) async {
  final f = await FilePicker.pickFile(dialogTitle: 'Διαλέξτε φωτογραφία', type: FileType.custom, allowedExtensions: ['png', 'jpg', 'jpeg', 'webp', 'gif', 'bmp']);
  if (f == null) return null;
  final bytes = await f.readAsBytes();
  if (bytes.length > 25 * 1024 * 1024) { app.toast('Η φωτογραφία είναι πολύ μεγάλη.'); return null; }
  try {
    final codec = await ui.instantiateImageCodec(bytes);
    final img = (await codec.getNextFrame()).image;
    const s = 256.0;
    final k = [s / img.width, s / img.height].reduce((a, b) => a > b ? a : b);
    final w = img.width * k, h = img.height * k;
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec);
    canvas.drawRect(const Rect.fromLTWH(0, 0, s, s), Paint()..color = Colors.white);
    canvas.drawImageRect(img, Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()), Rect.fromLTWH((s - w) / 2, (s - h) / 2, w, h), Paint()..filterQuality = FilterQuality.high);
    final out = await rec.endRecording().toImage(s.toInt(), s.toInt());
    final png = await out.toByteData(format: ui.ImageByteFormat.png);
    return png == null ? null : 'data:image/png;base64,${base64Encode(png.buffer.asUint8List())}';
  } catch (_) {
    app.toast('Η φωτογραφία δεν διαβάζεται. Δοκιμάστε JPG ή PNG.');
    return null;
  }
}

Widget _tf(TextEditingController ctl, {String hint = '', bool number = false, bool decimal = false, double? width, String? suffix, bool autofocus = false, bool upper = false}) {
  final f = TextField(
    controller: ctl,
    autofocus: autofocus,
    keyboardType: number || decimal ? TextInputType.numberWithOptions(decimal: decimal) : TextInputType.text,
    inputFormatters: [
      if (number) FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
      if (decimal) FilteringTextInputFormatter.allow(RegExp(r'[0-9,.+\-*/() ]')),
    ],
    textCapitalization: upper ? TextCapitalization.characters : TextCapitalization.none,
    decoration: InputDecoration(hintText: hint),
  );
  final box = width == null ? f : SizedBox(width: width, child: f);
  if (suffix == null) return box;
  // η μονάδα («του μήνα», «%», «€») δίπλα στο κουτί και όχι μέσα του:
  // στο κινητό, με μεγάλα γράμματα, μέσα στο κουτί έπιανε όλο τον χώρο και δεν γραφόταν ο αριθμός
  return Row(mainAxisSize: MainAxisSize.min, children: [
    width == null ? Flexible(child: f) : box,
    const SizedBox(width: 8),
    Text(suffix, style: const TextStyle(fontWeight: FontWeight.w600)),
  ]);
}

Widget _field(BuildContext context, String label, Widget child, {double? width}) => SizedBox(
      width: width,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [fLabel(context, label), child]),
    );

/// Πεδία στη σειρά: οι τίτλοι ξεκινούν στο ίδιο ύψος, ακόμα κι όταν ένα πεδίο έχει κουμπιά από κάτω
Widget _row(List<Widget> children) => Wrap(spacing: 20, runSpacing: 0, crossAxisAlignment: WrapCrossAlignment.start, children: children);

/// Δύο ίσα πεδία που πιάνουν όλο το πλάτος. Στο κινητό, ή με πολύ μεγάλα γράμματα, μπαίνουν το ένα κάτω από το άλλο.
Widget _pair(Widget a, Widget b) => LayoutBuilder(
      builder: (ctx, bc) => bc.maxWidth >= MediaQuery.textScalerOf(ctx).scale(480)
          ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: a), const SizedBox(width: 20), Expanded(child: b)])
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [a, b]),
    );

Widget _dayBtn(BuildContext context, String date, ValueChanged<String> on, {String empty = 'Διαλέξτε…'}) => OutlinedButton(
      onPressed: () async { final d = await pickDay(context, date.isEmpty ? todayStr() : date); if (d != null) on(d); },
      child: GText(date.isEmpty ? empty : '📅 ${shortDate(date)}'),
    );

Widget _monthBtn(BuildContext context, String ym, ValueChanged<String> on, {String title = 'Διαλέξτε μήνα', String empty = 'Διαλέξτε…'}) => OutlinedButton(
      onPressed: () async { final m = await pickMonth(context, ym.isEmpty ? curYM() : ym, title: title); if (m != null) on(m); },
      child: Text(RegExp(r'^\d{4}-\d{2}$').hasMatch(ym) ? ymLabel(ym) : empty),
    );

Widget _check(String label, bool v, ValueChanged<bool> on) => CheckboxListTile(
      contentPadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.leading,
      value: v,
      onChanged: (x) => on(x == true),
      title: Text(label),
    );

Widget _notice(BuildContext context, Widget child, {bool info = false}) {
  final c = context.hf;
  return Container(
    margin: const EdgeInsets.only(top: 14),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(color: info ? c.brandSoft : c.warnSoft, borderRadius: BorderRadius.circular(14)),
    child: DefaultTextStyle.merge(style: TextStyle(color: c.ink, fontSize: 15), child: child),
  );
}


Future<void> _show(BuildContext context, Widget w, {double maxWidth = 680}) => showHfDialog<void>(context, (_) => w, maxWidth: maxWidth);

// ======================= από υπενθυμίσεις και ημερολόγιο =======================
void runP3(BuildContext context, AppState app, String action, Map<String, dynamic> args) {
  final db = app.db!;
  final id = args['id'] as String?;
  switch (action) {
    case 'tax-pay':
      final t = db.taxById(id);
      if (t != null) openTaxPay(context, app, t, (args['k'] as num).toInt());
    case 'tenant-pay':
      final t = db.tenantById(id);
      if (t != null) payTenant(app, t);
    case 'tenant-edit':
      openTenantForm(context, app, db.tenantById(id));
    case 'car-service':
      final c = db.carById(id);
      if (c != null) openService(context, app, c);
    case 'car-edit':
      final c = db.carById(id);
      if (c != null) openCarForm(context, app, c);
    case 'field-pay':
      openFieldPay(context, app);
    case 'pol-pay':
      final p = db.polById(id);
      if (p != null) openPolPay(context, app, p);
    case 'acc-edit':
      openAccForm(context, app, db.accById(id));
    case 'acc-bal':
      final a = db.accById(id);
      if (a != null) openBal(context, app, a);
    case 'acc-open':
      final a = db.accById(id);
      if (a != null) openAccView(context, app, a);
  }
}

// ======================= ενοίκια =======================
void payTenant(AppState app, J t) => app.hooks?.openTx('income', preset: app.db!.tenantPayDraft(t));

Future<void> openTenantForm(BuildContext context, AppState app, [J? t]) {
  if (viewOnly(app, t)) return Future.value();
  final db = app.db!;
  final d = db.tenantDraft(t);
  final name = TextEditingController(text: d.name), prop = TextEditingController(text: d.property), rent = TextEditingController(text: d.rentStr);
  final due = TextEditingController(text: '${d.dueDay}'), share = TextEditingController(text: d.shareStr), opening = TextEditingController(text: d.openingStr), note = TextEditingController(text: d.note);
  var more = false; // «Περισσότερα στοιχεία»
  return _show(
    context,
    FormShell(
      title: d.id != null ? 'Στοιχεία ενοικιαστή' : 'Νέος ενοικιαστής',
      controllers: [name, prop, rent, due, share, opening, note],
      body: (ctx, set) => [
        _pair(
          _field(ctx, 'Όνομα ενοικιαστή', _tf(name, hint: 'π.χ. Παπαδόπουλος', autofocus: true)),
          _field(ctx, 'Ακίνητο', _tf(prop, hint: 'π.χ. Τρίπολη – κατάστημα')),
        ),
        _row([
          _field(ctx, 'Μηνιαίο ενοίκιο', AmountField(ctl: rent, big: false, hint: '0,00'), width: 220),
          _field(ctx, 'Ημέρα πληρωμής', _tf(due, number: true, width: 72, suffix: 'κάθε μήνα'), width: 220),
        ]),
        if (d.id != null) fHint(ctx, 'Αν αλλάξει το ενοίκιο, το νέο ποσό ισχύει από τον τρέχοντα μήνα. Οι προηγούμενοι μήνες δεν αλλάζουν.'),
        const SizedBox(height: 14),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            onPressed: () => set(() => more = !more),
            icon: Icon(more ? Icons.expand_less_rounded : Icons.expand_more_rounded),
            label: Text(more ? 'Λιγότερα στοιχεία' : 'Περισσότερα στοιχεία'),
          ),
        ),
        // κλειστό: φαίνεται τι ισχύει, για να μη μένει κάτι κρυφό
        if (!more)
          fHint(ctx, [
            if (d.start.length == 7) 'Έναρξη: ${ymLabel(d.start)}',
            'μερίδιο ${share.text.trim().isEmpty ? '100' : share.text.trim()}%',
            if (opening.text.trim().isNotEmpty && opening.text.trim() != '0') 'προηγούμενη οφειλή ${opening.text.trim()} €',
            if (d.leaseEnd.isNotEmpty) 'λήξη συμβολαίου ${shortDate(d.leaseEnd)}',
            if (d.adjust.isNotEmpty) 'αναπροσαρμογή ${shortDate(d.adjust)}',
            if (d.end.isNotEmpty) 'αποχώρηση ${ymLabel(d.end)}',
          ].join(' · ')),
        if (more) ...[
          fLabel(ctx, 'Μερίδιό μας στο ενοίκιο'),
          Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            _tf(share, number: true, width: 90, suffix: '%'),
            HfChip('Όλο (100%)', sel: share.text == '100', onTap: () => set(() => share.text = '100')),
            HfChip('Μισό (50%)', sel: share.text == '50', onTap: () => set(() => share.text = '50')),
          ]),
          fHint(ctx, 'Σε ακίνητο με συνιδιοκτησία, στα έσοδα καταχωρείται μόνο το μερίδιό μας από κάθε πληρωμή. Η οφειλή του ενοικιαστή υπολογίζεται πάντα στο συνολικό ενοίκιο.'),
          _row([
            _field(ctx, 'Μήνας έναρξης', _monthBtn(ctx, d.start, (m) => set(() => d.start = m), title: 'Μήνας έναρξης')),
            _field(ctx, 'Προηγούμενη οφειλή', _tf(opening, decimal: true, width: 160, hint: '0', suffix: '€'), width: 200),
          ]),
          fHint(ctx, 'Αν δεν υπάρχει οφειλή, αφήστε το κενό.'),
          _row([
            _field(ctx, 'Λήξη συμβολαίου (προαιρετικά)', Wrap(spacing: 4, children: [
              _dayBtn(ctx, d.leaseEnd, (v) => set(() => d.leaseEnd = v), empty: '—'),
              if (d.leaseEnd.isNotEmpty) IconButton(tooltip: 'Χωρίς', onPressed: () => set(() => d.leaseEnd = ''), icon: const Icon(Icons.close_rounded)),
            ])),
            _field(ctx, 'Επόμενη αναπροσαρμογή (προαιρετικά)', Wrap(spacing: 4, children: [
              _dayBtn(ctx, d.adjust, (v) => set(() => d.adjust = v), empty: '—'),
              if (d.adjust.isNotEmpty) IconButton(tooltip: 'Χωρίς', onPressed: () => set(() => d.adjust = ''), icon: const Icon(Icons.close_rounded)),
            ])),
          ]),
          fHint(ctx, 'Θα εμφανιστεί υπενθύμιση έναν μήνα πριν.'),
          fLabel(ctx, 'Σημείωση (προαιρετικά)'),
          _tf(note),
          if (d.id != null) ...[
            fLabel(ctx, 'Αποχώρηση: τελευταίος μήνας χρέωσης'),
            Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
              _monthBtn(ctx, d.end, (m) => set(() => d.end = m), empty: 'Χωρίς αποχώρηση'),
              if (d.end.isNotEmpty) TextButton(onPressed: () => set(() => d.end = ''), child: const Text('✕ Χωρίς αποχώρηση')),
            ]),
          ],
        ],
      ],
      onSave: () {
        d
          ..name = name.text.trim()
          ..property = prop.text.trim()
          ..rentStr = rent.text.trim()
          ..dueDay = (int.tryParse(due.text.trim()) ?? 1).clamp(1, 31)
          ..shareStr = share.text.trim()
          ..openingStr = opening.text.trim()
          ..note = note.text.trim();
        final err = db.saveTenant(d);
        if (err != null) { if (d.name.isNotEmpty && !err.contains('ενοίκιο')) more = true; return err; } // το λάθος μπορεί να είναι στα κρυφά πεδία
        app.changed();
        app.toast(d.id != null ? 'Τα στοιχεία αποθηκεύτηκαν.' : 'Νέος ενοικιαστής: ${d.name}');
        return null;
      },
      onDelete: t == null
          ? null
          : () async {
              final n = db.tenantPayments(t).length;
              if (!await confirmBox(context, 'Να διαγραφεί ο ενοικιαστής «${t['name']}»;',
                  body: '${n > 0 ? 'Οι $n πληρωμές του μένουν στα έσοδα (χωρίς όνομα ενοικιαστή).\n\n' : ''}Αν έχει αποχωρήσει, προτιμήστε την «Αποχώρηση» αντί για διαγραφή.', ok: 'Διαγραφή', danger: true)) {
                return false;
              }
              db.deleteTenant(t);
              app.tenantId = null;
              app.changed();
              return true;
            },
    ),
  );
}

Future<void> openLeave(BuildContext context, AppState app, J t) {
  if (viewOnly(app, t)) return Future.value();
  final db = app.db!;
  var end = curYM();
  final prev = addMonths(curYM(), -1);
  return _show(
    context,
    FormShell(
      title: '🚪 Αποχώρηση ενοικιαστή: ${t['name']}',
      body: (ctx, set) {
        final b = db.leaveBalance(t, end);
        return [
          const SizedBox(height: 12),
          Text('Επιλέξτε τον τελευταίο μήνα χρέωσης ενοικίου. Από τον επόμενο μήνα το ακίνητο${truthy(t['property']) ? ' (${t['property']})' : ''} εμφανίζεται ως κενό και δεν χρεώνεται άλλο ενοίκιο.',
              style: const TextStyle(fontSize: 16)),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            HfChip('Ο προηγούμενος μήνας (${ymLabel(prev)})', sel: end == prev, onTap: () => set(() => end = prev)),
            HfChip('Αυτός ο μήνας (${ymLabel(curYM())})', sel: end == curYM(), onTap: () => set(() => end = curYM())),
            _monthBtn(ctx, end, (m) => set(() => end = m), empty: 'ή διαλέξτε μήνα'),
          ]),
          if (b > 0.005) _notice(ctx, Text.rich(TextSpan(children: [TextSpan(text: '${t['name']}: η οφειλή μέχρι και αυτόν τον μήνα θα είναι '), TextSpan(text: eur(b), style: const TextStyle(fontWeight: FontWeight.w800)), const TextSpan(text: '. Παραμένει στην καρτέλα μέχρι να εξοφληθεί.')]))),
        ];
      },
      onSave: () {
        final err = db.checkLeave(t, end);
        if (err != null) return err;
        t['end'] = end;
        app.changed();
        app.toast('${t['name']}: καταχωρήθηκε η αποχώρηση (τελευταίος μήνας ${ymLabel(end)}).');
        return null;
      },
    ),
    maxWidth: 600,
  );
}

Future<void> unleaveTenant(BuildContext context, AppState app, J t) async {
  if (viewOnly(app, t)) return;
  if (!await confirmBox(context, 'Να ακυρωθεί η αποχώρηση: ${t['name']};', body: 'Το ενοίκιο θα χρεώνεται ξανά κάθε μήνα.')) return;
  t['end'] = '';
  app.changed();
  app.toast('${t['name']}: η αποχώρηση ακυρώθηκε.');
}

// ======================= ΔΕΗ =======================
Future<void> openPset(BuildContext context, AppState app, J cfg) {
  final db = app.db!;
  final d = db.psetDraft(cfg);
  final name = TextEditingController(text: d.name), tot = TextEditingController(text: d.totStr), m2 = TextEditingController(text: d.m2Str), g = TextEditingController(text: d.gStr), last = TextEditingController(text: d.lastStr);
  final ts = db.tenants.where((t) => !truthy(t['end']) || le(curYM(), strOf(t['end']))).toList();
  Widget pick(String sel, String none, ValueChanged<String> on) => DropdownButton<String>(
        isExpanded: true,
        value: ts.any((t) => t['id'] == sel) ? sel : '',
        items: [DropdownMenuItem(value: '', child: Text(none)), for (final t in ts) DropdownMenuItem(value: strOf(t['id']), child: Text('${t['name']}${truthy(t['property']) ? ' – ${t['property']}' : ''}'))],
        onChanged: (v) => on(v ?? ''),
      );
  return _show(
    context,
    FormShell(
      title: '⚙️ Επιμερισμός ΔΕΗ',
      controllers: [name, tot, m2, g, last],
      body: (ctx, set) => [
        fLabel(ctx, 'Όνομα'),
        _tf(name),
        _row([
          _field(ctx, 'Συνολικά τετραγωνικά', _tf(tot, decimal: true, width: 150, suffix: 'τ.μ.'), width: 200),
          _field(ctx, 'Τετραγωνικά με υπομετρητή', _tf(m2, decimal: true, width: 150, suffix: 'τ.μ.'), width: 240),
        ]),
        fLabel(ctx, 'Ενοικιαστής με υπομετρητή'),
        pick(d.meteredTenantId, '— κανένας —', (v) => set(() => d.meteredTenantId = v)),
        fLabel(ctx, 'Ενοικιαστής υπόλοιπου χώρου (${d.restName})'),
        pick(d.restTenantId, 'Κενό: η πληρωμή βαρύνει εμάς', (v) => set(() => d.restTenantId = v)),
        fHint(ctx, 'Όταν νοικιαστεί, διαλέξτε εδώ τον νέο ενοικιαστή (πρώτα προσθέστε τον στα Ενοίκια).'),
        _row([
          _field(ctx, 'Μερίδιο συνιδιοκτήτη όταν είναι κενό', _tf(g, number: true, width: 100, suffix: '%'), width: 330),
          _field(ctx, 'Τελευταία ένδειξη υπομετρητή', _tf(last, decimal: true, width: 150), width: 240),
        ]),
      ],
      onSave: () {
        d
          ..name = name.text.trim()
          ..totStr = tot.text.trim()
          ..m2Str = m2.text.trim()
          ..gStr = g.text.trim()
          ..lastStr = last.text.trim();
        final err = db.savePset(cfg, d);
        if (err != null) return err;
        app.changed();
        app.toast('Αποθηκεύτηκε.');
        return null;
      },
      onDelete: db.powers.length > 1
          ? () async {
              if (db.billsOf(cfg).isNotEmpty) { app.toast('Υπάρχουν καταχωρημένοι λογαριασμοί. Διαγράψτε πρώτα αυτούς.'); return false; }
              if (!await confirmBox(context, 'Να διαγραφεί το «${cfg['name']}»;', ok: 'Διαγραφή', danger: true)) return false;
              db.powers.removeWhere((p) => p['id'] == cfg['id']);
              app.powerId = null;
              app.changed();
              return true;
            }
          : null,
    ),
  );
}

Future<void> openPbill(BuildContext context, AppState app, J cfg, [J? bill]) {
  final db = app.db!;
  final d = bill != null ? db.pbillOf(bill) : db.pbillNew(cfg);
  final kwh = TextEditingController(text: d.kwhStr), energy = TextEditingController(text: d.energyStr), fees = TextEditingController(text: d.feesStr);
  final r0 = TextEditingController(text: d.r0Str), r1 = TextEditingController(text: d.r1Str);
  void sync() => d
    ..kwhStr = kwh.text.trim()
    ..energyStr = energy.text.trim()
    ..feesStr = fees.text.trim()
    ..r0Str = r0.text.trim()
    ..r1Str = r1.text.trim();
  return _show(
    context,
    FormShell(
      title: '⚡ ${d.id != null ? 'Λογαριασμός' : 'Νέος λογαριασμός'} ΔΕΗ',
      controllers: [kwh, energy, fees, r0, r1],
      body: (ctx, set) {
        Widget num(TextEditingController ctl, String unit) => SizedBox(width: 160, child: TextField(controller: ctl, onChanged: (_) => set(() {}), keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(suffixText: unit)));
        sync();
        final k = db.pbillPreview(cfg, d);
        final who = db.pwWho(cfg['meteredTenantId'], strOf(cfg['meteredName']));
        final rest = truthy(cfg['restTenantId']) ? db.pwWho(cfg['restTenantId'], '') : '${cfg['restName']} (εμείς)';
        return [
          _row([
            _field(ctx, 'Περίοδος από', _dayBtn(ctx, d.from, (v) => set(() => d.from = v))),
            _field(ctx, 'έως', _dayBtn(ctx, d.to, (v) => set(() => d.to = v))),
          ]),
          _row([
            _field(ctx, 'Συνολική κατανάλωση', num(kwh, 'kWh')),
            _field(ctx, 'Αξία ρεύματος', num(energy, '€')),
            _field(ctx, 'Δημοτικά τέλη κ.λπ.', num(fees, '€')),
          ]),
          _row([
            _field(ctx, 'Υπομετρητής: ένδειξη αρχή', num(r0, '')),
            _field(ctx, 'ένδειξη τέλος', num(r1, '')),
          ]),
          _notice(
            ctx,
            info: true,
            k == null
                ? const Text('Συμπληρώστε όλα τα πεδία για να δείτε τον επιμερισμό.')
                : Text('Σύνολο λογαριασμού ${eur(k.total)} · τιμή kWh ${numFmt(k.perKwh)} €\n'
                    '$who: ${int0(k.sub)} kWh = ${eur(k.mEnergy)} + τέλη ${eur(k.mFees)} = ${eur(k.metered)}\n'
                    '$rest: ${eur(k.rest)}'),
          ),
        ];
      },
      onSave: () {
        sync();
        final r = db.savePbill(cfg, d);
        if (r.error != null) return r.error;
        app.changed();
        app.toast(r.msg);
        return null;
      },
      onDelete: bill == null
          ? null
          : () async {
              if (!await confirmBox(context, 'Να διαγραφεί αυτός ο λογαριασμός;', ok: 'Διαγραφή', danger: true)) return false;
              cfg['bills'] = db.billsOf(cfg)..removeWhere((b) => b['id'] == bill['id']);
              app.changed();
              return true;
            },
    ),
  );
}

// ======================= εφορία =======================
Future<void> openTaxForm(BuildContext context, AppState app, [J? t]) {
  if (viewOnly(app, t)) return Future.value();
  final db = app.db!;
  final d = TaxDraft()..year = app.taxYear;
  if (t != null) {
    d
      ..id = strOf(t['id'])
      ..name = strOf(t['name'])
      ..person = strOf(t['person'])
      ..year = numOf(t['year']).toInt();
  }
  final name = TextEditingController(text: d.name), count = TextEditingController(text: d.count), amount = TextEditingController();
  final persons = app.persons;
  return _show(
    context,
    FormShell(
      title: d.id != null ? 'Οφειλή στην εφορία' : 'Νέα οφειλή στην εφορία',
      controllers: [name, count, amount],
      body: (ctx, set) => [
        fLabel(ctx, 'Είδος'),
        _tf(name, autofocus: true),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final n in ['ΕΝΦΙΑ ${d.year}', 'Φόρος εισοδήματος', 'Τέλη κυκλοφορίας']) HfChip(n, sel: name.text == n, small: true, onTap: () => set(() => name.text = n)),
        ]),
        if (persons.isNotEmpty) ...[
          fLabel(ctx, 'Υπόχρεος'),
          Wrap(spacing: 8, runSpacing: 8, children: [for (final p in persons) HfChip(p, sel: d.person == p, onTap: () => set(() => d.person = p))]),
        ],
        if (d.id == null) ...[
          _row([
            _field(ctx, 'Αριθμός δόσεων', _tf(count, number: true, width: 100), width: 140),
            _field(ctx, 'Ποσό κάθε δόσης', AmountField(ctl: amount, big: false, hint: '0,00'), width: 200),
            _field(ctx, 'Πρώτη δόση (μήνας)', _monthBtn(ctx, d.from, (m) => set(() => d.from = m), title: 'Πρώτη δόση')),
          ]),
          fHint(ctx, 'Κάθε δόση λήγει την τελευταία μέρα του μήνα.'),
        ],
      ],
      onSave: () {
        d
          ..name = name.text.trim()
          ..count = count.text.trim()
          ..amountStr = amount.text.trim();
        final err = db.saveTax(d);
        if (err != null) return err;
        app.changed();
        app.toast(d.id != null ? 'Αποθηκεύτηκε.' : 'Νέα οφειλή: ${d.name}, ${intOf(d.count)} δόσεις');
        return null;
      },
      onDelete: t == null
          ? null
          : () async {
              if (!await confirmBox(context, 'Να διαγραφεί η οφειλή «${t['name']} – ${t['person']}»;', body: 'Οι πληρωμές που έχουν καταχωρηθεί στα έξοδα διατηρούνται.', ok: 'Διαγραφή', danger: true)) return false;
              db.deleteTax(t);
              app.changed();
              return true;
            },
    ),
  );
}

Future<void> openTaxPay(BuildContext context, AppState app, J t, int k) {
  final db = app.db!;
  final inst = db.instOf(t);
  if (k < 0 || k >= inst.length) return Future.value();
  final i = inst[k];
  final amount = TextEditingController(text: amtStr(numOf(i['amount'])));
  var date = todayStr(), add = true, acc = db.suggestAcc(db.taxCatId());
  return _show(
    context,
    FormShell(
      title: 'Πληρωμή: ${t['name']} – ${t['person']}',
      color: context.hf.exp,
      controllers: [amount],
      body: (ctx, set) => [
        const SizedBox(height: 12),
        Text('Δόση ${k + 1} από ${inst.length}, λήξη ${shortDate(strOf(i['due']))}', style: const TextStyle(fontSize: 17)),
        fLabel(ctx, 'Ποσό'),
        AmountField(ctl: amount, autofocus: true),
        fLabel(ctx, 'Ημερομηνία πληρωμής'),
        Align(alignment: Alignment.centerLeft, child: _dayBtn(ctx, date, (v) => set(() => date = v))),
        const SizedBox(height: 8),
        _check('Καταχώρηση και στα έξοδα (${db.catName(db.taxCatId())})', add, (v) => set(() => add = v)),
        if (add) AccPicker(db: db, type: 'expense', sel: acc, onSelect: (v) => set(() => acc = v)),
        fHint(ctx, 'Αποεπιλέξτε το αν η πληρωμή έχει ήδη καταχωρηθεί στα έξοδα.'),
      ],
      onSave: () {
        final err = db.taxPay(t, k, amountStr: amount.text, date: date, addExpense: add, accountId: acc);
        if (err != null) return err;
        app.changed();
        app.toast('Πληρώθηκε: ${t['name']} – ${eur(numOf(db.instOf(t)[k]['amount']))}');
        return null;
      },
    ),
    maxWidth: 600,
  );
}

Future<void> unpayTax(BuildContext context, AppState app, J t, int k) async {
  if (viewOnly(app, app.db!.instOf(t)[k])) return;
  final i = app.db!.instOf(t)[k];
  if (!await confirmBox(context, 'Να αναιρεθεί η πληρωμή αυτής της δόσης;', body: truthy(i['txId']) ? 'Θα διαγραφεί και από τα έξοδα.' : '')) return;
  app.db!.taxUnpay(t, k);
  app.changed();
}

Future<void> payOverdueTaxes(BuildContext context, AppState app) async {
  final db = app.db!;
  final list = db.taxOverdue();
  final total = list.fold<double>(0, (a, x) => a + numOf(x.i['amount']));
  if (!await confirmBox(context, 'Να σημειωθούν ως πληρωμένες ${list.length} δόσεις (${eur(total)});',
      body: 'Θα καταχωρηθούν και στα έξοδα με σημερινή ημερομηνία. Αν υπάρχουν ήδη στα έξοδα, πατήστε «Όχι» και σημειώστε τις μία μία, χωρίς την επιλογή «Καταχώρηση και στα έξοδα».')) {
    return;
  }
  final n = db.taxPayOverdue();
  app.changed();
  app.toast('$n δόσεις πληρώθηκαν.');
}

// ======================= οφειλές με άλλους =======================
Future<void> openPersonForm(BuildContext context, AppState app, [J? p]) {
  if (viewOnly(app, p)) return Future.value();
  final db = app.db!;
  final name = TextEditingController(text: strOf(p?['name'])), note = TextEditingController(text: strOf(p?['note']));
  return _show(
    context,
    FormShell(
      title: p != null ? 'Στοιχεία' : 'Νέο πρόσωπο',
      controllers: [name, note],
      body: (ctx, set) => [fLabel(ctx, 'Όνομα'), _tf(name, autofocus: true), fLabel(ctx, 'Σημείωση'), _tf(note)],
      onSave: () {
        final err = db.savePerson(p?['id'] as String?, name.text.trim(), note.text.trim());
        if (err != null) return err;
        app.changed();
        app.toast('Αποθηκεύτηκε.');
        return null;
      },
      onDelete: p == null
          ? null
          : () async {
              if (!await confirmBox(context, 'Να διαγραφεί «${p['name']}» μαζί με όλη την καρτέλα (${listOf(p['entries']).length} κινήσεις);', ok: 'Διαγραφή', danger: true)) return false;
              db.deletePerson(p);
              app.personId = null;
              app.changed();
              return true;
            },
    ),
    maxWidth: 560,
  );
}

Future<void> openPentry(BuildContext context, AppState app, J p, String dir, [J? e]) {
  if (viewOnly(app, e)) return Future.value();
  final db = app.db!;
  var d = e != null ? strOf(e['dir']) : dir;
  var date = e != null ? strOf(e['date']) : todayStr();
  final amount = TextEditingController(text: e != null ? amtStr(numOf(e['amount'])) : ''), text = TextEditingController(text: strOf(e?['text']));
  final c = context.hf;
  return _show(
    context,
    FormShell(
      title: '${p['name']}: ${d == 'out' ? 'πληρωμή για λογαριασμό τους' : 'είσπραξη'}',
      color: d == 'out' ? c.exp : c.inc,
      controllers: [amount, text],
      body: (ctx, set) => [
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          HfChip('− Πληρωμή για λογαριασμό τους', sel: d == 'out', color: c.exp, onTap: () => set(() => d = 'out')),
          HfChip('+ Είσπραξη', sel: d == 'in', color: c.inc, onTap: () => set(() => d = 'in')),
        ]),
        fLabel(ctx, 'Ποσό'),
        AmountField(ctl: amount, autofocus: true, hint: '0,00'),
        fLabel(ctx, 'Περιγραφή'),
        _tf(text, hint: 'π.χ. ΕΝΦΙΑ, ΔΕΗ, τραπεζική κατάθεση'),
        fLabel(ctx, 'Ημερομηνία'),
        Align(alignment: Alignment.centerLeft, child: _dayBtn(ctx, date, (v) => set(() => date = v))),
      ],
      onSave: () {
        final err = db.savePentry(p, e?['id'] as String?, d, amount.text, text.text.trim(), date);
        if (err != null) return err;
        app.changed();
        app.toast('${p['name']}: ${d == 'out' ? 'πληρώσαμε' : 'μας έδωσαν'} ${eur(parseAmount(amount.text))}');
        return null;
      },
      onDelete: e == null
          ? null
          : () async {
              if (!await confirmBox(context, 'Να διαγραφεί αυτή η κίνηση;', ok: 'Διαγραφή', danger: true)) return false;
              db.deletePentry(p, strOf(e['id']));
              app.changed();
              return true;
            },
    ),
    maxWidth: 600,
  );
}

// ======================= αυτοκίνητα =======================
Future<void> openKm(BuildContext context, AppState app, J c) {
  final db = app.db!;
  final cur = db.carKm(c);
  final km = TextEditingController();
  var date = todayStr();
  return _show(
    context,
    FormShell(
      title: '📍 Χιλιόμετρα: ${c['name']}',
      controllers: [km],
      body: (ctx, set) => [
        if (cur != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text('Τελευταία: ${int0(numOf(cur['km']))} km στις ${shortDate(strOf(cur['date']))}', style: const TextStyle(fontSize: 17))),
        fLabel(ctx, 'Τρέχουσα ένδειξη χιλιομετρητή'),
        TextField(controller: km, autofocus: true, keyboardType: TextInputType.number, inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9. ]'))], style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800), decoration: const InputDecoration(suffixText: 'km')),
        fLabel(ctx, 'Ημερομηνία'),
        Align(alignment: Alignment.centerLeft, child: _dayBtn(ctx, date, (v) => set(() => date = v))),
      ],
      onSave: () async {
        final n = intOf(km.text);
        if (n == null || n == 0) return 'Γράψτε τα χιλιόμετρα.';
        final w = db.kmWarning(c, n, date);
        if (w != null && !await confirmBox(context, w)) return '';
        db.saveKm(c, n, date);
        app.changed();
        app.toast('${c['name']}: ${int0(n)} km');
        return null;
      },
    ),
    maxWidth: 560,
  );
}

Future<void> openService(BuildContext context, AppState app, J c, [J? s]) {
  if (viewOnly(app, s)) return Future.value();
  final db = app.db!;
  final d = db.serviceDraft(c, s);
  final work = TextEditingController(text: d.work), km = TextEditingController(text: d.kmStr), next = TextEditingController(text: d.nextStr), cost = TextEditingController();
  return _show(
    context,
    FormShell(
      title: '🔧 ${d.sid != null ? 'Σέρβις' : 'Νέο σέρβις'}: ${c['name']}',
      controllers: [work, km, next, cost],
      body: (ctx, set) => [
        fLabel(ctx, 'Εργασίες'),
        _tf(work, hint: 'π.χ. λάδια, φίλτρα', autofocus: true),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final w in ['Λάδια και φίλτρα', 'Ελαστικά', 'Τακάκια', 'Μπαταρία', 'ΚΤΕΟ']) HfChip(w, small: true, sel: work.text == w, onTap: () => set(() => work.text = w)),
        ]),
        _row([
          _field(ctx, 'Ημερομηνία', _dayBtn(ctx, d.date, (v) => set(() => d.date = v))),
          _field(ctx, 'Χιλιόμετρα στο σέρβις', _tf(km, number: true, width: 160), width: 180),
          _field(
            ctx,
            'Επόμενο σέρβις στα (km)',
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _tf(next, number: true, width: 160),
              const SizedBox(height: 6),
              Wrap(spacing: 6, children: [
                for (final n in [10000, 15000]) HfChip('+${int0(n)}', small: true, sel: false, onTap: () => set(() => next.text = '${(jsInt(km.text.replaceAll(RegExp(r'\D'), '')) ?? 0) + n}')),
              ]),
            ]),
            width: 220,
          ),
        ]),
        if (d.sid == null) ...[
          _field(ctx, 'Κόστος (προαιρετικά)', AmountField(ctl: cost, big: false, hint: '—'), width: 200),
          _check('Καταχώρηση και στα έξοδα', d.addExpense, (v) => set(() => d.addExpense = v)),
        ],
      ],
      onSave: () {
        d
          ..work = work.text.trim()
          ..kmStr = km.text.trim()
          ..nextStr = next.text.trim()
          ..amountStr = cost.text.trim();
        final err = db.saveService(c, d);
        if (err != null) return err;
        app.changed();
        app.toast('${c['name']}: σέρβις αποθηκεύτηκε');
        return null;
      },
      onDelete: s == null
          ? null
          : () async {
              if (!await confirmBox(context, 'Να διαγραφεί αυτό το σέρβις;', ok: 'Διαγραφή', danger: true)) return false;
              db.deleteService(c, strOf(s['id']));
              app.changed();
              return true;
            },
    ),
  );
}

Future<void> openCarForm(BuildContext context, AppState app, [J? car]) {
  if (viewOnly(app, car)) return Future.value();
  final db = app.db!;
  final d = db.carDraft(car);
  final brand = TextEditingController(text: d.brand), model = TextEditingController(text: d.model), name = TextEditingController(text: d.name);
  final plate = TextEditingController(text: d.plate), year = TextEditingController(text: d.year), km = TextEditingController();
  var brandHooked = false;
  final cats = db.categories.where((x) => x['type'] == 'expense').toList()..sort((a, b) => strOf(a['name']).compareTo(strOf(b['name'])));
  return _show(
    context,
    FormShell(
      title: d.id != null ? 'Στοιχεία αυτοκινήτου' : 'Νέο αυτοκίνητο',
      controllers: [brand, model, name, plate, year, km],
      body: (ctx, set) {
        final c = ctx.hf;
        return [
          _pair(
            _field(
              ctx,
              'Μάρκα',
              Autocomplete<String>(
                initialValue: TextEditingValue(text: brand.text),
                optionsBuilder: (v) => v.text.isEmpty ? const <String>[] : carBrands.where((b) => b.toLowerCase().startsWith(v.text.toLowerCase())),
                onSelected: (v) => brand.text = v,
                fieldViewBuilder: (ctx, ctl, focus, onSubmit) {
                  if (!brandHooked) { brandHooked = true; ctl.addListener(() => brand.text = ctl.text); }
                  return TextField(controller: ctl, focusNode: focus, decoration: const InputDecoration(hintText: 'π.χ. Kia'));
                },
              ),
            ),
            _field(ctx, 'Μοντέλο', _tf(model, hint: 'π.χ. XCeed')),
          ),
          _field(ctx, 'Όνομα (προαιρετικά· αν μείνει κενό: μάρκα και μοντέλο)', _tf(name, hint: 'π.χ. Το Kia του μπαμπά')),
          _row([
            _field(ctx, 'Πινακίδα', _tf(plate, hint: 'ΙΚΑ 1234', upper: true), width: 180),
            _field(ctx, 'Χρονολογία', _tf(year, number: true, hint: '2019'), width: 120),
          ]),
          fLabel(ctx, 'Φωτογραφία (προαιρετικά)'),
          Wrap(spacing: 10, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            CarBadge(photo: d.photo, type: d.type, color: d.color, size: 64),
            OutlinedButton(onPressed: () async { final p = await pickPhoto(app); if (p != null) set(() => d.photo = p); }, child: GText('📷 ${d.photo.isNotEmpty ? 'Άλλη φωτογραφία' : 'Επιλογή φωτογραφίας'}')),
            if (d.photo.isNotEmpty) TextButton(onPressed: () => set(() => d.photo = ''), child: const Text('✕ Χωρίς φωτογραφία')),
          ]),
          fLabel(ctx, 'Είδος'),
          Wrap(spacing: 8, runSpacing: 8, children: [for (final (e, l) in carTypes) HfChip('$e $l', sel: d.type == e, onTap: () => set(() => d.type = e))]),
          fLabel(ctx, 'Χρώμα'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (k, l, hex) in carColors)
              Material(
                color: d.color == k ? c.brandSoft : c.soft,
                shape: StadiumBorder(side: BorderSide(color: d.color == k ? c.brand : c.line2, width: d.color == k ? 2 : 1)),
                child: InkWell(
                  customBorder: const StadiumBorder(),
                  onTap: () => set(() => d.color = d.color == k ? '' : k),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Container(width: 16, height: 16, decoration: BoxDecoration(color: Color(hex), shape: BoxShape.circle, border: Border.all(color: c.line2))),
                      const SizedBox(width: 6),
                      Text(l, style: TextStyle(fontWeight: d.color == k ? FontWeight.w800 : FontWeight.w600)),
                    ]),
                  ),
                ),
              ),
          ]),
          _row([
            _field(
              ctx,
              'Κατηγορία καυσίμων (για €/km)',
              DropdownButton<String>(
                isExpanded: true,
                value: cats.any((x) => x['id'] == d.fuel) ? d.fuel : '',
                items: [const DropdownMenuItem(value: '', child: Text('—')), for (final x in cats) DropdownMenuItem(value: strOf(x['id']), child: Text('${x['icon']} ${x['name']}'))],
                onChanged: (v) => set(() => d.fuel = v ?? ''),
              ),
              width: 280,
            ),
            _field(ctx, 'Επόμενο ΚΤΕΟ', Wrap(spacing: 4, children: [
              _dayBtn(ctx, d.kteo, (v) => set(() => d.kteo = v), empty: '—'),
              if (d.kteo.isNotEmpty) IconButton(tooltip: 'Χωρίς', onPressed: () => set(() => d.kteo = ''), icon: const Icon(Icons.close_rounded)),
            ])),
          ]),
          if (d.id == null) _field(ctx, 'Χιλιόμετρα σήμερα', _tf(km, number: true), width: 200),
          if (d.id != null) _check('Το αυτοκίνητο πουλήθηκε ή αποσύρθηκε', d.sold, (v) => set(() => d.sold = v)),
        ];
      },
      onSave: () {
        d
          ..brand = brand.text
          ..model = model.text
          ..name = name.text
          ..plate = plate.text
          ..year = year.text
          ..kmStr = km.text;
        final err = db.saveCar(d);
        if (err != null) return err;
        app.changed();
        app.toast('Αποθηκεύτηκε.');
        return null;
      },
      onDelete: car == null
          ? null
          : () async {
              if (!await confirmBox(context, 'Να διαγραφεί το «${car['name']}» με όλο το ιστορικό του;', ok: 'Διαγραφή', danger: true)) return false;
              db.deleteCar(car);
              app.carId = null;
              app.changed();
              return true;
            },
    ),
    maxWidth: 760,
  );
}

// ======================= χωράφι =======================
Future<void> openWater(BuildContext context, AppState app) {
  final db = app.db!;
  final hours = TextEditingController(text: '2');
  var date = todayStr();
  return _show(
    context,
    FormShell(
      title: '💧 Πότισμα χωραφιού',
      controllers: [hours],
      body: (ctx, set) => [
        fLabel(ctx, 'Ώρες ποτίσματος'),
        TextField(controller: hours, autofocus: true, onChanged: (_) => set(() {}), keyboardType: const TextInputType.numberWithOptions(decimal: true), style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800), decoration: const InputDecoration(suffixText: 'ώρες')),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [for (final h in ['1', '1,5', '2', '2,5', '3']) HfChip('$h ${h == '1' ? 'ώρα' : 'ώρες'}', sel: hours.text == h, onTap: () => set(() => hours.text = h))]),
        fLabel(ctx, 'Ημερομηνία'),
        Align(alignment: Alignment.centerLeft, child: _dayBtn(ctx, date, (v) => set(() => date = v))),
      ],
      onSave: () {
        final err = db.saveWater(hours.text.trim(), date);
        if (err != null) return err;
        app.changed();
        app.toast('Πότισμα: ${hrs(parseAmount(hours.text))} ώρες');
        return null;
      },
    ),
    maxWidth: 560,
  );
}

Future<void> openFieldPay(BuildContext context, AppState app) {
  final db = app.db!;
  var year = db.fieldPayYear();
  final amount = TextEditingController(text: db.fieldSuggest(year));
  var date = todayStr(), add = true, acc = db.suggestAcc(db.fieldCatId());
  return _show(
    context,
    FormShell(
      title: '💶 Πληρωμή ποτίσματος $year',
      color: context.hf.exp,
      controllers: [amount],
      body: (ctx, set) {
        final r = db.fieldYearInfo(year);
        return [
          const SizedBox(height: 12),
          Text('$year: ${hrs(r.hours)} ώρες σε ${r.ws.length} ποτίσματα${r.paid != 0 ? ' · έχουν ήδη πληρωθεί ${eur(r.paid)}' : ''}', style: const TextStyle(fontSize: 17)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            for (final y in [now.year - 1, now.year]) HfChip('$y', sel: year == y, onTap: () => set(() { year = y; amount.text = db.fieldSuggest(y); })),
          ]),
          fLabel(ctx, 'Ποσό πληρωμής'),
          AmountField(ctl: amount, autofocus: true, hint: '0,00'),
          fLabel(ctx, 'Ημερομηνία'),
          Align(alignment: Alignment.centerLeft, child: _dayBtn(ctx, date, (v) => set(() => date = v))),
          const SizedBox(height: 8),
          _check('Καταχώρηση και στα έξοδα (${db.catName(db.fieldCatId())})', add, (v) => set(() => add = v)),
          if (add) AccPicker(db: db, type: 'expense', sel: acc, onSelect: (v) => set(() => acc = v)),
        ];
      },
      onSave: () {
        final err = db.fieldPay(year, amountStr: amount.text, date: date, addExpense: add, accountId: acc);
        if (err != null) return err;
        app.changed();
        app.toast('Πότισμα $year: πληρώθηκαν ${eur(parseAmount(amount.text))}');
        return null;
      },
    ),
    maxWidth: 600,
  );
}
