// HomeFlow · Αναζήτηση παντού (Ctrl+K), όπως το search.js
import 'package:flutter/material.dart';
import 'help_dialog.dart';
import 'exports.dart';
import 'package:flutter/services.dart';

import '../app/state.dart';
import '../core/keys.dart';
import '../data/help.dart';
import '../data/model.dart';
import '../data/tx.dart';
import 'bank_dialog.dart';
import 'excel_dialog.dart';
import 'theme.dart';
import 'widgets.dart';

Future<void> openSearchPalette(BuildContext context, AppState app) async {
  if (app.db == null || app.locked) return;
  final go = await showDialog<SearchGo>(
    context: context, animationStyle: motionStyle(context),
    builder: (ctx) => Dialog(
      alignment: const Alignment(0, -.6),
      insetPadding: const EdgeInsets.all(16),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(constraints: BoxConstraints(maxWidth: 680, maxHeight: MediaQuery.sizeOf(ctx).height * .8), child: SearchPalette(app: app)),
    ),
  );
  if (go == null || !context.mounted) return;
  runSearchGo(app, go);
}

/// Τα αποτελέσματα χωρίς τις κρυμμένες σελίδες, με τα πλήκτρα όπως είναι στο μενού.
/// Τα ίδια τα στοιχεία (π.χ. ένας ενοικιαστής) βρίσκονται πάντα, και αν η σελίδα τους είναι κρυμμένη.
List<SearchHit> searchHits(AppState app, String q) {
  final hidden = app.hiddenPages;
  final menu = [for (final p in app.shownPages) p.key];
  final out = <SearchHit>[];
  for (final r in app.db!.searchAll(q)) {
    final a = r.go.args;
    if (r.go.kind == 'help' && a['topic'] != null && !helpShown(a['topic'] as int, hidden)) continue;
    final command = r.group == 'Σελίδες και ενέργειες' || r.group == 'Γρήγορα';
    if (!command || r.go.kind != 'page') { out.add(r); continue; }
    final page = a['page'] as String;
    if (hidden.contains(page) || page == activityPage.key && !menu.contains(page)) continue;
    if (a['tab'] != null || page == 'settings') { out.add(r); continue; }
    final i = menu.indexOf(page);
    out.add(SearchHit(r.group, r.icon, r.title, sub: r.sub, kbd: i < 9 ? 'Ctrl+${i + 1}' : '', go: r.go));
  }
  return out;
}

void runSearchGo(AppState app, SearchGo go) {
  final a = go.args;
  switch (go.kind) {
    case 'form':
      app.hooks?.openTx(a['type'] as String);
    case 'note':
      app.hooks?.openNote();
    case 'tx':
      app.hooks?.openTx('', id: a['id'] as String);
    case 'acc':
      app.go('money', tab: a['kind'] as String?);
      app.hooks?.openP3(app.db!.isLimited(app.db!.accById(a['id'] as String?) ?? const {}) ? 'acc-open' : 'acc-bal', {'id': a['id']});
    case 'excel':
      exportSummary(app);
    case 'pdf':
      exportMonthPdf(app);
    case 'bank':
      final c = app.navKey.currentContext;
      if (c != null) importBankPdf(c, app);
    case 'excel-in':
      final c = app.navKey.currentContext;
      if (c != null) importExcel(c, app);
    case 'help':
      final c = app.navKey.currentContext;
      if (c != null) openHelp(c, a['topic'] as int?, app.hiddenPages);
    case 'list':
      app.openList(year: a['year'] as int?, cat: (a['cat'] as String?) ?? '', q: (a['q'] as String?) ?? '');
    default:
      app.go(a['page'] as String, tab: a['tab'] as String?);
  }
}

class SearchPalette extends StatefulWidget {
  const SearchPalette({super.key, required this.app});
  final AppState app;
  @override
  State<SearchPalette> createState() => _SearchPaletteState();
}

class _SearchPaletteState extends State<SearchPalette> {
  final ctl = TextEditingController();
  final scroll = ScrollController();
  List<SearchHit> res = [];
  int sel = 0;

  @override
  void initState() {
    super.initState();
    res = searchHits(widget.app, '');
    ctl.addListener(() => setState(() { res = searchHits(widget.app, ctl.text); sel = 0; }));
  }

  @override
  void dispose() { ctl.dispose(); scroll.dispose(); super.dispose(); }

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    if (e.logicalKey == LogicalKeyboardKey.arrowDown) { setState(() => sel = (sel + 1).clamp(0, res.isEmpty ? 0 : res.length - 1)); return KeyEventResult.handled; }
    if (e.logicalKey == LogicalKeyboardKey.arrowUp) { setState(() => sel = (sel - 1).clamp(0, res.isEmpty ? 0 : res.length - 1)); return KeyEventResult.handled; }
    if (e.logicalKey == LogicalKeyboardKey.enter && res.isNotEmpty) { Navigator.pop(context, res[sel].go); return KeyEventResult.handled; }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.hf;
    final rows = <Widget>[];
    String? g;
    for (var i = 0; i < res.length; i++) {
      final r = res[i];
      if (r.group != g) {
        g = r.group;
        rows.add(Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 4), child: Text(g, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: c.ink3))));
      }
      rows.add(Material(
        color: i == sel ? c.brandSoft : Colors.transparent,
        child: InkWell(
          onTap: () => Navigator.pop(context, r.go),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
            child: Row(children: [
              SizedBox(width: 34, // οι σελίδες με απλό εικονίδιο· κατηγορίες και κινήσεις κρατούν το emoji τους
              child: r.group == 'Σελίδες και ενέργειες' ? Glyph(r.icon, size: 20, color: c.ink2) : Text(r.icon, style: const TextStyle(fontSize: 20))),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(r.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                  if (r.sub.isNotEmpty) Text(r.sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: c.ink3)),
                ]),
              ),
              if (r.amt.isNotEmpty)
                Padding(padding: const EdgeInsets.only(left: 8), child: Text(r.amt, style: TextStyle(fontWeight: FontWeight.w800, color: r.amtType == 'income' ? c.inc : r.amtType == 'expense' ? c.exp : c.ink2))),
              if (r.kbd.isNotEmpty)
                Container(
                  margin: const EdgeInsets.only(left: 8),
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(border: Border.all(color: c.line2), borderRadius: BorderRadius.circular(6)),
                  child: Text(keyText(r.kbd), style: TextStyle(fontSize: 12, color: c.ink3)),
                ),
            ]),
          ),
        ),
      ));
    }
    return Focus(
      onKeyEvent: _key,
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextField(
            controller: ctl,
            autofocus: true,
            decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'Αναζήτηση: ενοικιαστής, ΔΕΗ, 150, Maria, ρυθμίσεις…'),
            onSubmitted: (_) { if (res.isNotEmpty) Navigator.pop(context, res[sel].go); },
          ),
        ),
        Flexible(
          child: res.isEmpty
              ? Padding(padding: const EdgeInsets.all(20), child: Text('Δεν βρέθηκε τίποτα για «${ctl.text}».', textAlign: TextAlign.center, style: TextStyle(color: c.ink3)))
              : ListView(controller: scroll, shrinkWrap: true, children: rows),
        ),
        Container(
          decoration: BoxDecoration(border: Border(top: BorderSide(color: c.line))),
          padding: const EdgeInsets.all(10),
          child: Text(keyText('↑ ↓ για επιλογή · Enter για άνοιγμα · Esc για κλείσιμο · Ctrl+K ανοίγει την αναζήτηση από παντού'), textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, color: c.ink3)),
        ),
      ]),
    );
  }
}
