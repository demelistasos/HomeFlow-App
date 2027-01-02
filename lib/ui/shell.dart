// HomeFlow · Το πλαίσιο: πλαϊνή μπάρα (υπολογιστής) ή κάτω μπάρα με «Περισσότερα» (κινητό)
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'help_dialog.dart';
import 'update_ui.dart';
import 'exports.dart';
import 'package:flutter/services.dart';

import '../app/cloud.dart';
import '../app/state.dart';
import '../core/keys.dart';
import 'pages/activity_page.dart';
import 'pages/cars_page.dart';
import 'pages/field_page.dart';
import 'pages/history_page.dart';
import 'pages/home_page.dart';
import 'pages/money_page.dart';
import 'pages/year_page.dart';
import 'pages/list_page.dart';
import 'pages/people_page.dart';
import 'pages/recurring_page.dart';
import 'pages/rent_page.dart';
import 'pages/tax_page.dart';
import 'search.dart';
import 'pages/settings_page.dart';
import 'theme.dart';
import 'widgets.dart';

/// Οι σελίδες της κάτω μπάρας στο κινητό. Οι υπόλοιπες είναι στο «Περισσότερα».

class Shell extends StatelessWidget {
  const Shell({super.key, required this.app});
  final AppState app;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final page = _page(context);
    final body = Column(children: [UpdateBar(app: app), _TopBar(app: app, cloud: app.cloud, logo: !wide), Expanded(child: page)]);
    final shortcuts = <ShortcutActivator, VoidCallback>{
      cmdKey(LogicalKeyboardKey.keyE): () => _newTx(context, 'expense'),
      cmdKey(LogicalKeyboardKey.keyI): () => _newTx(context, 'income'),
      cmdKey(LogicalKeyboardKey.keyK): () => openSearchPalette(context, app),
      const SingleActivator(LogicalKeyboardKey.f1): () => openHelp(context, null, app.hiddenPages),
      cmdKey(LogicalKeyboardKey.keyP): () => exportSummary(app),
      for (var i = 0; i < 9 && i < app.shownPages.length - 1; i++)
        cmdKey(LogicalKeyboardKey(LogicalKeyboardKey.digit1.keyId + i)): () => app.go(app.shownPages[i].key),
      cmdKey(LogicalKeyboardKey.digit0): () => app.go('settings'),
    };
    return CallbackShortcuts(
      bindings: shortcuts,
      child: Focus(
        autofocus: true,
        child: wide
            ? Scaffold(body: SafeArea(child: Row(children: [_Sidebar(app: app, onNew: (t) => _newTx(context, t)), Expanded(child: body)])))
            : _HideOnScroll(
                page: app.page,
                builder: (hideFab, watch) => Scaffold(
                body: SafeArea(bottom: false, child: watch(body)),
                floatingActionButton: _HidingFab(hide: hideFab, onPressed: () => _newSheet(context)),
                bottomNavigationBar: _BottomBar(app: app),
              )),
      ),
    );
  }

  Widget _page(BuildContext context) {
    final p = app.orderedPages.firstWhere((x) => x.key == app.page, orElse: () => pages.first);
    return switch (p.key) {
      'home' => HomePage(app: app),
      'activity' => ActivityPage(app: app),
      'settings' => SettingsPage(app: app),
      'list' => ListPage(app: app),
      'recurring' => RecurringPage(app: app),
      'rent' => RentPage(app: app),
      'tax' => TaxPage(app: app),
      'people' => PeoplePage(app: app),
      'cars' => CarsPage(app: app),
      'field' => FieldPage(app: app),
      'money' => MoneyPage(app: app),
      'year' => YearPage(app: app),
      'history' => HistoryPage(app: app),
      _ => _ComingPage(info: p),
    };
  }

  void _newTx(BuildContext context, String type) => app.hooks?.openTx(type);

  void _newSheet(BuildContext context) {
    final c = context.hf;
    showModalBottomSheet<void>(
      context: context, sheetAnimationStyle: motionStyle(context),
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            FilledButton(style: FilledButton.styleFrom(backgroundColor: c.exp, padding: const EdgeInsets.all(18)), onPressed: () { Navigator.pop(ctx); _newTx(context, 'expense'); },
                child: const Text('−  Νέο έξοδο', style: TextStyle(fontSize: 18))),
            const SizedBox(height: 10),
            FilledButton(style: FilledButton.styleFrom(backgroundColor: c.inc, padding: const EdgeInsets.all(18)), onPressed: () { Navigator.pop(ctx); _newTx(context, 'income'); },
                child: const Text('+  Νέο έσοδο', style: TextStyle(fontSize: 18))),
          ]),
        ),
      ),
    );
  }
}

/// Κινητό: το «+» κρύβεται όσο κατεβαίνει η σελίδα, για να μη σκεπάζει ποσά, και ξαναβγαίνει μόλις ανέβει.
class _HideOnScroll extends StatefulWidget {
  const _HideOnScroll({required this.page, required this.builder});
  final String page;
  final Widget Function(bool hide, Widget Function(Widget) watch) builder;
  @override
  State<_HideOnScroll> createState() => _HideOnScrollState();
}

class _HideOnScrollState extends State<_HideOnScroll> {
  bool _hide = false;

  void _set(bool v) { if (mounted && v != _hide) setState(() => _hide = v); }

  @override
  void didUpdateWidget(_HideOnScroll old) {
    super.didUpdateWidget(old);
    if (old.page != widget.page) _hide = false;
  }

  Widget _watch(Widget child) => NotificationListener<ScrollMetricsNotification>(
        // άλλαξε το περιεχόμενο (π.χ. καρτέλα) και η σελίδα είναι στην αρχή ή χωράει ολόκληρη
        onNotification: (n) {
          if (n.metrics.axis == Axis.vertical && n.depth == 0 && (n.metrics.pixels <= 0 || n.metrics.maxScrollExtent <= 0)) _set(false);
          return false;
        },
        child: NotificationListener<UserScrollNotification>(
          onNotification: (n) {
            if (n.metrics.axis != Axis.vertical || n.depth != 0) return false;
            if (n.direction == ScrollDirection.reverse) _set(true);
            if (n.direction == ScrollDirection.forward) _set(false);
            return false;
          },
          child: child,
        ),
      );

  @override
  Widget build(BuildContext context) => widget.builder(_hide, _watch);
}

class _HidingFab extends StatelessWidget {
  const _HidingFab({required this.hide, required this.onPressed});
  final bool hide;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) => IgnorePointer(
        ignoring: hide,
        child: ExcludeSemantics(
          excluding: hide,
          child: AnimatedScale(
            scale: hide ? 0 : 1,
            duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            child: DecoratedBox(
              decoration: const ShapeDecoration(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(18))),
                gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF8079FF), Color(0xFF5B52F0), Color(0xFF4338CA)]),
                shadows: [BoxShadow(color: Color(0x734F46E5), offset: Offset(0, 8), blurRadius: 18, spreadRadius: -6)],
              ),
              child: FloatingActionButton(
                tooltip: 'Νέα κίνηση',
                onPressed: onPressed,
                backgroundColor: Colors.transparent,
                foregroundColor: Colors.white,
                elevation: 0, focusElevation: 0, hoverElevation: 0, highlightElevation: 0,
                shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(18))),
                child: const Icon(Icons.add_rounded, size: 32),
              ),
            ),
          ),
        ),
      );
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({required this.app, required this.onNew});
  final AppState app;
  final ValueChanged<String> onNew;

  @override
  Widget build(BuildContext context) {
    final c = context.hf;
    return SizedBox(
      width: 250,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 16, 6, 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.asset('assets/logo.png', width: 42, height: 42)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Wordmark(size: 20),
                Text('Όλα τα οικονομικά σας σε τάξη', style: TextStyle(fontSize: 12.5, color: c.ink3)),
              ]),
            ),
          ]),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => openSearchPalette(context, app),
            icon: const Icon(Icons.search_rounded, size: 20),
            label: Row(children: [const Text('Αναζήτηση'), const Spacer(), Text(keyText('Ctrl K'), style: TextStyle(fontSize: 12, color: c.ink3))]),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: ListView(children: [
              for (final (i, p) in app.shownPages.indexed) _navItem(context, p, i),
              _navRow(context, Icons.help_outline_rounded, 'Βοήθεια', keyText('F1'), () => openHelp(context, null, app.hiddenPages)),
            ]),
          ),
          FilledButton(style: FilledButton.styleFrom(backgroundColor: c.exp, padding: const EdgeInsets.all(15)), onPressed: () => onNew('expense'),
              child: const Text('−  Νέο έξοδο', style: TextStyle(fontSize: 16))),
          const SizedBox(height: 8),
          FilledButton(style: FilledButton.styleFrom(backgroundColor: c.inc, padding: const EdgeInsets.all(15)), onPressed: () => onNew('income'),
              child: const Text('+  Νέο έσοδο', style: TextStyle(fontSize: 16))),
          const SizedBox(height: 10),
          _SaveLine(app: app),
        ]),
      ),
    );
  }

  Widget _navItem(BuildContext context, PageInfo p, int i) => _navRow(
        context, p.icon, p.label, keyText(p.key == 'settings' ? 'Ctrl+0' : i < 9 ? 'Ctrl+${i + 1}' : ''), () => app.go(p.key),
        sel: app.page == p.key,
        badge: p == activityPage ? app.sync?.news.length ?? 0 : 0,
        note: p.phase > 4 ? 'Φ${p.phase}' : '',
      );

  Widget _navRow(BuildContext context, IconData icon, String label, String tip, VoidCallback onTap, {bool sel = false, int badge = 0, String note = ''}) {
    final c = context.hf;
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        color: sel ? (c.dark ? const Color(0x2EFFFFFF) : Colors.white) : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Tooltip(
            message: tip,
            waitDuration: const Duration(milliseconds: 700),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(children: [
                Icon(icon, size: 22, color: sel ? c.brand : c.ink2),
                const SizedBox(width: 12),
                Expanded(child: Text(label, style: TextStyle(fontSize: 16, fontWeight: sel ? FontWeight.w800 : FontWeight.w600, color: sel ? c.ink : c.ink2))),
                if (badge > 0) Badge(label: Text('$badge'), backgroundColor: c.brand),
                if (note.isNotEmpty) Text(note, style: TextStyle(fontSize: 11, color: c.ink3)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Πάνω δεξιά ποιος είναι συνδεδεμένος, με ρυθμίσεις και αποσύνδεση. Χωρίς λογαριασμό ([cloud] null), από εδώ συνδέεται.
class _TopBar extends StatelessWidget {
  const _TopBar({required this.app, required this.cloud, required this.logo});
  final AppState app;
  final Cloud? cloud;
  final bool logo;

  Future<void> _signOut() async {
    final e = await cloud!.signOut();
    if (e != null) app.toast(e);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: cloud ?? app,
        builder: (context, _) {
          final c = context.hf, cloud = this.cloud;
          final email = cloud?.email ?? '', name = cloud?.me?.name ?? '';
          final who = name.isNotEmpty ? name : email;
          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 14, 0),
            child: Row(children: [
              if (logo) ...[
                ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.asset('assets/logo.png', width: 28, height: 28)),
                const SizedBox(width: 8),
                const Wordmark(size: 17),
              ],
              const Spacer(),
              PopupMenuButton<String>(
                tooltip: 'Το προφίλ μου',
                position: PopupMenuPosition.under,
                padding: EdgeInsets.zero,
                onSelected: (v) => switch (v) { 'out' => _signOut(), 'in' => app.openAccounts(), _ => app.go('settings') },
                itemBuilder: (_) => [
                  if (who.isNotEmpty) ...[
                    PopupMenuItem(
                      enabled: false,
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(who, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w800, color: c.ink)),
                        if (cloud?.username case final u?) Text(u, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13.5, color: c.ink3)),
                        if (name.isNotEmpty && email.isNotEmpty) Text(email, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13.5, color: c.ink3)),
                      ]),
                    ),
                    const PopupMenuDivider(),
                  ],
                  for (final (v, icon, label) in [
                    if (cloud == null) ('in', Icons.login_rounded, 'Σύνδεση ή εγγραφή'),
                    ('settings', Icons.tune_rounded, 'Ρυθμίσεις'),
                    if (cloud != null) ('out', Icons.logout_rounded, 'Αποσύνδεση'),
                  ])
                    PopupMenuItem(value: v, child: Row(children: [Icon(icon, size: 22, color: c.ink2), const SizedBox(width: 12), Text(label)])),
                ],
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: CircleAvatar(
                    radius: 20, backgroundColor: c.brand, foregroundColor: c.dark ? c.bg : Colors.white,
                    child: who.isEmpty
                        ? const Icon(Icons.person_rounded, size: 22)
                        : Text(who.characters.first.toUpperCase(), textScaler: TextScaler.noScaling, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                  ),
                ),
              ),
            ]),
          );
        },
      );
}

class _SaveLine extends StatelessWidget {
  const _SaveLine({required this.app});
  final AppState app;
  @override
  Widget build(BuildContext context) {
    final c = context.hf;
    final b = app.backup;
    final extra = b?.cloud?.last != null ? ' · ☁️' : '';
    final (text, col) = switch (app.saveState) {
      SaveState.saving => ('Αποθήκευση…', c.ink3),
      SaveState.error => ('⚠ Πρόβλημα στην αποθήκευση!', c.exp),
      SaveState.ok => ('✓ Όλα αποθηκευμένα$extra', c.ink3),
    };
    return Text(text, textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: col, fontWeight: FontWeight.w600));
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.app});
  final AppState app;
  @override
  Widget build(BuildContext context) {
    // οι 4 κύριες σελίδες· αν κάποια είναι κρυμμένη, μπαίνει η επόμενη που χρησιμοποιείτε
    final shown = app.shownPages;
    final main = shown.where((p) => p.key != 'settings').take(4).toList();
    final news = app.sync?.news.length ?? 0;
    Widget icon(PageInfo p, double size, [Color? color]) => Badge(isLabelVisible: p == activityPage && news > 0, label: Text('$news'), backgroundColor: context.hf.brand, child: Icon(p.icon, size: size, color: color));
    final idx = main.indexWhere((p) => p.key == app.page);
    return NavigationBar(
      // μικρότερα γράμματα: «Λογαριασμοί» και «Περισσότερα» δίπλα δίπλα χωρούν και σε στενό κινητό
      labelTextStyle: WidgetStateProperty.resolveWith((st) => TextStyle(fontSize: 10.5, letterSpacing: 0, fontWeight: st.contains(WidgetState.selected) ? FontWeight.w800 : FontWeight.w600, color: context.hf.ink)),
      selectedIndex: idx >= 0 ? idx : main.length,
      onDestinationSelected: (i) => i < main.length ? app.go(main[i].key) : _more(context, main, icon),
      destinations: [
        for (final p in main) NavigationDestination(icon: icon(p, 24), label: p.label),
        NavigationDestination(icon: Badge(isLabelVisible: news > 0 && !main.contains(activityPage), label: Text('$news'), backgroundColor: context.hf.brand, child: const Icon(Icons.more_horiz_rounded)), label: 'Περισσότερα'),
      ],
    );
  }

  void _more(BuildContext context, List<PageInfo> main, Widget Function(PageInfo, double, [Color?]) icon) {
    final c = context.hf;
    Widget tile(BuildContext ctx, Widget icon, String label, VoidCallback onTap) => InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () { Navigator.pop(ctx); onTap(); },
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            icon,
            const SizedBox(height: 6),
            Text(label, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w600)),
          ]),
        );
    showModalBottomSheet<void>(
      context: context, sheetAnimationStyle: motionStyle(context),
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: GridView.count(
          crossAxisCount: 3,
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
          childAspectRatio: 1.3,
          children: [
            for (final p in app.shownPages.where((p) => !main.any((m) => m.key == p.key)))
              tile(ctx, icon(p, 28, app.page == p.key ? c.brand : c.ink2), p.label, () => app.go(p.key)),
            tile(ctx, Icon(Icons.help_outline_rounded, size: 28, color: c.ink2), 'Βοήθεια', () => openHelp(context, null, app.hiddenPages)),
          ],
        ),
      ),
    );
  }
}

class _ComingPage extends StatelessWidget {
  const _ComingPage({required this.info});
  final PageInfo info;
  @override
  Widget build(BuildContext context) {
    final c = context.hf;
    return ListView(padding: const EdgeInsets.all(20), children: [
      Text(info.label, style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w800)),
      const SizedBox(height: 14),
      Panel(
        child: Column(children: [
          Icon(info.icon, size: 52, color: c.brand),
          const SizedBox(height: 10),
          Text('Η σελίδα «${info.label}» έρχεται στη Φάση ${info.phase}.', textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text('Μέχρι τότε, στο παλιό HomeFlow δουλεύει κανονικά.', textAlign: TextAlign.center, style: TextStyle(color: c.ink3)),
        ]),
      ),
    ]);
  }
}
