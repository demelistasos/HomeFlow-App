// HomeFlow · Ρυθμίσεις → Κατηγορίες εξόδων / εσόδων
// (νέα, σειρά, εικονίδιο, όνομα, πρόβλεψη, έκτακτο, κρυφή, σβήσιμο — όπως στο settings.js του παλιού)
import 'package:flutter/material.dart';

import '../../app/state.dart';
import '../../core/emoji.dart';
import '../../core/format.dart';
import '../../data/db.dart';
import '../../data/phase5.dart';
import '../forms.dart' show HfChip;
import '../forms3.dart' show suggestBudgets;
import '../theme.dart';
import '../widgets.dart';

/// Πεδίο κειμένου που αποθηκεύει όταν πατηθεί Enter ή όταν φύγει η εστίαση
class SaveField extends StatefulWidget {
  const SaveField({super.key, required this.value, required this.onSave, this.hint, this.width, this.number = false});
  final String value;
  final String? hint;
  final double? width;
  final bool number;
  final void Function(String v) onSave;
  @override
  State<SaveField> createState() => _SaveFieldState();
}

class _SaveFieldState extends State<SaveField> {
  late final ctl = TextEditingController(text: widget.value);
  final focus = FocusNode();
  @override
  void initState() {
    super.initState();
    focus.addListener(() { if (!focus.hasFocus) _save(); });
  }

  @override
  void didUpdateWidget(SaveField old) {
    super.didUpdateWidget(old);
    if (!focus.hasFocus && old.value != widget.value) ctl.text = widget.value;
  }

  void _save() { if (ctl.text != widget.value) widget.onSave(ctl.text); }

  @override
  void dispose() { ctl.dispose(); focus.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) => SizedBox(
        width: widget.width,
        child: TextField(
          controller: ctl,
          focusNode: focus,
          keyboardType: widget.number ? const TextInputType.numberWithOptions(decimal: true) : null,
          decoration: InputDecoration(hintText: widget.hint, isDense: true),
          onSubmitted: (_) => _save(),
        ),
      );
}

class CategoriesPanel extends StatelessWidget {
  const CategoriesPanel({super.key, required this.app, required this.type});
  final AppState app;
  final String type;

  @override
  Widget build(BuildContext context) {
    final c = context.hf;
    final db = app.db!;
    final cats = db.catsOf(type);
    final counts = db.catCounts();
    final isExp = type == 'expense';
    return Panel(
      title: isExp ? '📂 Κατηγορίες εξόδων' : '💶 Κατηγορίες εσόδων',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (isExp) ...[
          Text('«Πρόβλεψη» είναι τα αναμενόμενα έξοδα της χρονιάς (εμφανίζεται στη σελίδα «Έτος»). Τα «Έκτακτα» δεν υπολογίζονται στα «Έξοδα χωρίς έκτακτα». '
              'Οι κρυφές κατηγορίες δεν εμφανίζονται στη νέα καταχώρηση.', style: TextStyle(color: c.ink3)),
          const SizedBox(height: 10),
          Wrap(spacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
            smallBtn(context, '💡 Πρόταση προβλέψεων από το ${now.year - 1}', () => suggestBudgets(context, app)),
            Text('ορίζει σε κάθε κατηγορία τα περσινά έξοδα, στρογγυλοποιημένα', style: TextStyle(color: c.ink3)),
          ]),
          const SizedBox(height: 12),
        ] else ...[
          Text('Οι κρυφές κατηγορίες δεν εμφανίζονται στη νέα καταχώρηση.', style: TextStyle(color: c.ink3)),
          const SizedBox(height: 12),
        ],
        for (var i = 0; i < cats.length; i++) _row(context, db, cats[i], i, cats.length, counts[cats[i]['id']] ?? 0),
        const SizedBox(height: 10),
        FilledButton.tonal(onPressed: () => _add(context, db), child: Text('+ Νέα κατηγορία ${isExp ? 'εξόδων' : 'εσόδων'}')),
      ]),
    );
  }

  Widget _row(BuildContext context, Db db, J cat, int i, int n, int count) {
    final c = context.hf;
    final isExp = type == 'expense';
    Widget check(String label, String k) => Row(mainAxisSize: MainAxisSize.min, children: [
          Checkbox(value: cat[k] == true, onChanged: (v) { cat[k] = v == true; app.changed(); }),
          Text(label),
        ]);
    return Opacity(
      key: ValueKey(cat['id']),
      opacity: cat['archived'] == true ? .55 : 1,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(color: c.paper2, borderRadius: BorderRadius.circular(16), border: Border.all(color: c.line)),
        child: Wrap(spacing: 10, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
          IconButton(
            tooltip: 'Αλλαγή εικονιδίου',
            onPressed: () => _pickIcon(context, cat),
            icon: Text(strOf(cat['icon']), style: const TextStyle(fontSize: 24)),
          ),
          SaveField(value: strOf(cat['name']), width: 230, onSave: (v) { db.setCatName(cat, v); app.changed(); }),
          if (isExp)
            Row(mainAxisSize: MainAxisSize.min, children: [
              Text('Πρόβλεψη €/χρόνο ', style: TextStyle(color: c.ink3)),
              SaveField(value: cat['budget'] == null ? '' : jsNumStr(cat['budget']), hint: '—', width: 90, number: true, onSave: (v) { db.setCatBudget(cat, v); app.changed(); }),
            ]),
          if (isExp) check('Έκτακτο', 'extra'),
          check('Κρυφή', 'archived'),
          IconButton(tooltip: 'Μετακίνηση πάνω', onPressed: i == 0 ? null : () { db.moveCat(cat, -1); app.changed(); }, icon: const Icon(Icons.arrow_upward)),
          IconButton(tooltip: 'Μετακίνηση κάτω', onPressed: i == n - 1 ? null : () { db.moveCat(cat, 1); app.changed(); }, icon: const Icon(Icons.arrow_downward)),
          if (count > 0)
            Text('$count κιν.', style: TextStyle(color: c.ink3, fontSize: 14))
          else
            TextButton(
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: context, animationStyle: motionStyle(context),
                  builder: (ctx) => AlertDialog(
                    title: Text('Να διαγραφεί η κατηγορία «${strOf(cat['name'])}»;'),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Ακύρωση')),
                      FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Διαγραφή')),
                    ],
                  ),
                );
                if (ok == true && db.deleteCat(cat)) app.changed();
              },
              style: TextButton.styleFrom(foregroundColor: c.exp),
              child: const GText('🗑 Διαγραφή'),
            ),
        ]),
      ),
    );
  }

  Future<void> _add(BuildContext context, Db db) async {
    final ctl = TextEditingController();
    final ideas = db.catIdeas(type);
    String? err;
    await showDialog<void>(
      context: context, animationStyle: motionStyle(context),
      builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
        void add(String name, [String? icon]) {
          final e = db.addCat(type, name, 'c${uid()}', icon: icon);
          if (e != null) { set(() => err = e); return; }
          app.changed();
          app.toast('Νέα κατηγορία: ${name.trim()}');
          Navigator.pop(ctx);
        }
        void ok() => add(ctl.text);
        return AlertDialog(
          title: Text(type == 'expense' ? 'Νέα κατηγορία εξόδων' : 'Νέα κατηγορία εσόδων'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                const SizedBox(height: 6), // να μην κόβεται η ετικέτα του πεδίου
                TextField(controller: ctl, autofocus: true, onSubmitted: (_) => ok(), decoration: InputDecoration(labelText: 'Όνομα', errorText: err)),
                if (ideas.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text('Ή πατήστε μία έτοιμη', style: TextStyle(fontWeight: FontWeight.w700, color: ctx.hf.ink2)),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, runSpacing: 8, children: [for (final (n, i) in ideas) HfChip('$i $n', sel: false, onTap: () => add(n, i))]),
                ],
              ]),
            ),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Ακύρωση')), FilledButton(onPressed: ok, child: const Text('✓ Αποθήκευση'))],
        );
      }),
    );
    // όχι ctl.dispose() εδώ: το πεδίο φαίνεται ακόμα όσο κλείνει το παράθυρο
  }

  Future<void> _pickIcon(BuildContext context, J cat) async {
    final own = TextEditingController();
    final v = await showDialog<String>(
      context: context, animationStyle: motionStyle(context),
      builder: (ctx) {
        final c = ctx.hf;
        return AlertDialog(
          title: Text('Εικόνα για «${strOf(cat['name'])}»'),
          content: SizedBox(
            width: 640,
            child: ListView(shrinkWrap: true, children: [
              for (final (g, list) in emojiGroups) ...[
                Padding(padding: const EdgeInsets.only(top: 10, bottom: 6), child: Text(g, style: TextStyle(fontWeight: FontWeight.w700, color: c.ink2))),
                Wrap(spacing: 4, runSpacing: 4, children: [
                  for (final e in list)
                    InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => Navigator.pop(ctx, e),
                      child: Container(
                        width: 44, height: 44, alignment: Alignment.center,
                        decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), color: e == cat['icon'] ? c.brandSoft : null),
                        child: Text(e, style: const TextStyle(fontSize: 24)),
                      ),
                    ),
                ]),
              ],
              Padding(padding: const EdgeInsets.only(top: 14, bottom: 6), child: Text('Δεν το βρίσκετε; Γράψτε ή επικολλήστε δικό σας', style: TextStyle(fontWeight: FontWeight.w700, color: c.ink2))),
              Wrap(spacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
                SizedBox(width: 90, child: TextField(controller: own, textAlign: TextAlign.center, style: const TextStyle(fontSize: 22))),
                OutlinedButton(onPressed: () => Navigator.pop(ctx, '\u0000${own.text}'), child: const Text('✓ Επιλογή')),
                Text('Στα Windows: πλήκτρο Windows + τελεία (.)', style: TextStyle(color: c.ink3)),
              ]),
            ]),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Κλείσιμο'))],
        );
      },
    );
    // όχι own.dispose() εδώ: το πεδίο φαίνεται ακόμα όσο κλείνει το παράθυρο
    if (v == null) return;
    var icon = v;
    if (v.startsWith('\u0000')) {
      final t = v.substring(1).trim();
      if (t.isEmpty || !t.runes.any((r) => r >= 0x2190)) { app.toast('Γράψτε ένα emoji.'); return; }
      icon = t.characters.first;
    }
    cat['icon'] = icon;
    app.changed();
  }
}

String jsNumStr(dynamic v) => v is num ? (v == v.roundToDouble() ? v.toInt().toString() : v.toString()) : strOf(v);
