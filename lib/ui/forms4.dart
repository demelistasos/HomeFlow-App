// HomeFlow · Παράθυρα της Φάσης 4: λογαριασμός (κινήσεις, κατάθεση/ανάληψη/μεταφορά, νέο υπόλοιπο, στοιχεία),
// ισοτιμία, ασφάλειες και τέλη, «Η χρονιά σου», πρόταση προβλέψεων, κλείσιμο μήνα.
// (accounts.js, extras.js, dialogs/main.js, policies.js, monthclose.js)
part of 'forms3.dart';

String _signed(double v, String? cur) => '${v < 0 ? '−' : '+'}${money(v.abs(), cur)}';

/// Γράφημα «Έσοδα και έξοδα ανά μήνα» (και πέρσι, διακεκομμένο)
Widget monthChartWidget(BuildContext context, List<double> inc, List<double> exp, List<double>? lastExp, int year) {
  final c = context.hf;
  return BarChart(
    labels: monthsShort,
    tipHead: (i) => '${months[i]} $year',
    series: [ChartSeries('Έσοδα', inc, c.inc), ChartSeries('Έξοδα', exp, c.exp)],
    line: lastExp != null ? ChartSeries('Έξοδα ${year - 1}', lastExp, c.ink3) : null,
  );
}

// ======================= η καρτέλα του λογαριασμού =======================
Future<void> openAccView(BuildContext context, AppState app, J a) {
  var limit = 60;
  return _show(
    context,
    FormShell(
      title: '🏦 ${app.db!.accLabel(a)}',
      body: (ctx, set) => [
        ListenableBuilder(
          listenable: app,
          builder: (ctx, _) {
            final db = app.db!;
            final c = ctx.hf;
            final cur = strOf(a['currency']);
            final rows = db.accTimeline(a).reversed.toList();
            final lb = rows.isEmpty ? null : rows.first;
            final shown = rows.take(limit).toList();
            final st = db.accInvestStats(a);
            final pts = db.accChartPts(a);
            final part = db.isLimited(a);
            final inv = const ['stocks', 'funds'].contains(a['kind']);
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const SizedBox(height: 8),
              Wrap(spacing: 16, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, alignment: WrapAlignment.spaceBetween, children: [
                Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text(part ? 'Όσα σας αφορούν' : 'Τρέχον υπόλοιπο', style: TextStyle(color: c.ink2, fontWeight: FontWeight.w600)),
                  Text(lb == null ? '—' : part ? _signed(db.seenSum(a), cur) : money(lb.bal, cur), style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800, fontFeatures: [FontFeature.tabularFigures()])),
                ]),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  smallBtn(ctx, '＋ Κατάθεση', () => openAccMove(ctx, app, a, 'in'), primary: true, color: c.inc),
                  smallBtn(ctx, '− Ανάληψη', () => openAccMove(ctx, app, a, 'out'), primary: true, color: c.exp),
                  smallBtn(ctx, '⇄ Μεταφορά', () => openAccMove(ctx, app, a, 'transfer')),
                  if (a['kind'] == 'current' && cur == 'EUR' && db.cashAccounts().isNotEmpty) smallBtn(ctx, '🏧 ATM', () => accAtm(ctx, app, a)),
                  if (!part) smallBtn(ctx, '✎ Νέο υπόλοιπο', () => openBal(ctx, app, a)),
                ]),
              ]),
              if (part) fHint(ctx, 'Βλέπετε μόνο τις δικές σας κινήσεις και τα λεφτά που σας έβαλαν. Δεν είναι το υπόλοιπο του λογαριασμού.'),
              if (inv && st != null)
                Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: Wrap(spacing: 28, runSpacing: 10, children: [
                    _kpi(ctx, 'Επενδυμένο κεφάλαιο (από ${shortDate(st.from)})', money(st.put, cur)),
                    _kpi(ctx, 'Τρέχουσα αξία', money(st.now, cur)),
                    _kpi(ctx, st.gain >= 0 ? 'Κέρδος' : 'Ζημιά', '${_signed(st.gain, cur)} (${st.gain >= 0 ? '+' : '−'}${pctStr(st.pct.abs())}%)', color: st.gain >= 0 ? c.inc : c.exp),
                  ]),
                ),
              if (pts.isNotEmpty && !part)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: AreaChart(
                    labels: [for (final p in pts) shortDate(p.d)],
                    values: [for (final p in pts) p.v],
                    color: pts.last.v >= pts.first.v ? c.inc : c.exp,
                    height: 210,
                    fromZero: false,
                    fmt: (v) => money(v, cur),
                  ),
                ),
              if (cur != 'EUR') fHint(ctx, 'Τα έσοδα/έξοδα (σε €) δεν συνδέονται με λογαριασμούς σε ${currencyOf(cur).name}· εδώ γράφετε μόνο καταθέσεις, αναλήψεις και μεταφορές.'),
              const SizedBox(height: 12),
              if (rows.isEmpty)
                const EmptyNote('Δεν υπάρχουν ακόμα κινήσεις.')
              else ...[
                HfTable(
                  headers: ['Ημερομηνία', 'Περιγραφή', 'Ποσό', part ? '' : 'Υπόλοιπο', ''],
                  right: const {2, 3},
                  minWidth: 560,
                  rows: [
                    for (final r in shown)
                      r.snap != null
                          ? [
                              Text(shortDate(r.date)),
                              const GText('📌 Καταχώρηση υπολοίπου'),
                              const Text(''),
                              Text(money(r.bal, cur), style: const TextStyle(fontWeight: FontWeight.w800)),
                              const SizedBox.shrink(),
                            ]
                          : [
                              Text(shortDate(r.date)),
                              Text('${r.tx != null ? '${db.catIcon(r.tx!['categoryId'] as String?)} ' : r.kind == 'transfer' ? '⇄ ' : ''}${r.text.isNotEmpty ? r.text : r.amount > 0 ? 'Κατάθεση' : 'Ανάληψη'}'),
                              Text(_signed(r.amount, cur), style: TextStyle(color: r.amount < 0 ? c.exp : c.inc, fontWeight: FontWeight.w700)),
                              Text(r.started && !part ? money(r.bal, cur) : ''),
                              r.move != null && !(part && truthy(r.move!['person']))
                                  ? IconButton(tooltip: 'Διαγραφή', icon: const Icon(Icons.delete_outline_rounded, size: 20), onPressed: () => _delMove(ctx, app, a, r.move!))
                                  : const SizedBox.shrink(),
                            ],
                  ],
                  onTap: (i) {
                    final tx = shown[i].tx;
                    if (tx == null) return;
                    Navigator.pop(ctx);
                    app.hooks?.openTx('', id: strOf(tx['id']));
                  },
                ),
                if (rows.length > shown.length) Padding(padding: const EdgeInsets.only(top: 10), child: Align(alignment: Alignment.centerLeft, child: smallBtn(ctx, 'Παλαιότερα (${rows.length - shown.length})', () => set(() => limit += 200)))),
              ],
              if (!part) fHint(ctx, 'Όταν γράφετε ένα έξοδο ή έσοδο, διαλέξτε λογαριασμό και το υπόλοιπο ενημερώνεται αυτόματα. Αν το βιβλιάριο δείχνει άλλο ποσό, πατήστε «✎ Νέο υπόλοιπο»: στο εξής οι υπολογισμοί ξεκινούν από αυτό.'),
            ]);
          },
        ),
      ],
    ),
    maxWidth: 820,
  );
}

Widget _kpi(BuildContext context, String label, String value, {Color? color}) => Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Text(label, style: TextStyle(color: context.hf.ink2, fontSize: 14)),
      Text(value, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: color, fontFeatures: const [FontFeature.tabularFigures()])),
    ]);

Future<void> _delMove(BuildContext context, AppState app, J a, J m) async {
  final cur = strOf(a['currency']);
  if (!await confirmBox(context, 'Να διαγραφεί η κίνηση ${money(numOf(m['amount']).abs(), cur)} της ${shortDate(strOf(m['date']))};',
      body: truthy(m['pair']) ? 'Διαγράφεται και από τον άλλο λογαριασμό της μεταφοράς.' : '', ok: 'Διαγραφή', danger: true)) {
    return;
  }
  app.db!.deleteAccMove(m);
  app.changed();
}

// ======================= κατάθεση, ανάληψη, μεταφορά =======================
Future<void> openAccMove(BuildContext context, AppState app, J a, String k, {String text = '', String to = ''}) {
  final db = app.db!;
  final d = AccMoveDraft(strOf(a['id']), k)
    ..text = text
    ..to = to;
  final amount = TextEditingController(), note = TextEditingController(text: text);
  final cur = strOf(a['currency']);
  final others = db.accounts.where((x) => x['archived'] != true && x['id'] != a['id'] && x['currency'] == cur).toList();
  String? picked;
  // αν ο λογαριασμός είναι ανοιχτός σε ένα μόνο μέλος, τα λεφτά είναι μάλλον για εκείνο
  String who() {
    final l = app.limitedIn(d.k == 'in' ? d.id : d.to);
    return picked != null && (picked!.isEmpty || l.contains(picked)) ? picked! : l.length == 1 ? l.single : '';
  }
  const kk = {'in': ('Κατάθεση', '＋'), 'out': ('Ανάληψη', '−'), 'transfer': ('Μεταφορά', '⇄')};
  return _show(
    context,
    StatefulBuilder(builder: (ctx, setOuter) {
      final c = ctx.hf;
      return FormShell(
        title: '${kk[d.k]!.$1}: ${db.accLabel(a)}',
        color: d.k == 'in' ? c.inc : d.k == 'out' ? c.exp : c.brand,
        controllers: [amount, note],
        body: (ctx, set) => [
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final e in kk.entries) HfChip('${e.value.$2} ${e.value.$1}', sel: d.k == e.key, onTap: () => setOuter(() => d.k = e.key)),
          ]),
          fLabel(ctx, 'Ποσό'),
          AmountField(ctl: amount, autofocus: true, suffix: curSym(cur)),
          if (d.k == 'transfer') ...[
            fLabel(ctx, 'Λογαριασμός προορισμού'),
            DropdownButtonFormField<String>(
              initialValue: d.to.isEmpty ? null : d.to,
              isExpanded: true,
              hint: const Text('—'),
              items: [for (final o in others) DropdownMenuItem(value: strOf(o['id']), child: Text(db.accLabel(o)))],
              onChanged: (v) => set(() => d.to = v ?? ''),
            ),
          ],
          if (d.k != 'out' && app.limitedIn(d.k == 'in' ? d.id : d.to).isNotEmpty) ...[
            fLabel(ctx, 'Για ποιον είναι τα λεφτά'),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final p in app.limitedIn(d.k == 'in' ? d.id : d.to)) HfChip(p, sel: who() == p, onTap: () => set(() => picked = p)),
              HfChip('Για κανέναν', sel: who().isEmpty, onTap: () => set(() => picked = '')),
            ]),
            fHint(ctx, who().isEmpty ? 'Δεν θα το δει κανένα από τα μέλη που βλέπουν μόνο ό,τι τα αφορά.' : 'Θα δει το ποσό, όχι από ποιον λογαριασμό ήρθε.'),
          ],
          _row([
            _field(ctx, 'Ημερομηνία', _dayBtn(ctx, d.date, (v) => set(() => d.date = v))),
            _field(ctx, 'Σημείωση (προαιρετικά)', _tf(note, hint: d.k == 'in' ? 'π.χ. κατάθεση μετρητών' : d.k == 'out' ? 'π.χ. ανάληψη από ATM' : 'π.χ. για την προθεσμιακή', width: 300), width: 300),
          ]),
          fHint(ctx, 'Οι καταθέσεις, αναλήψεις και μεταφορές αλλάζουν μόνο τα υπόλοιπα. Δεν υπολογίζονται στα έσοδα και τα έξοδα του μήνα.'),
        ],
        onSave: () {
          d
            ..amountStr = amount.text
            ..person = d.k == 'out' ? '' : who()
            ..text = note.text.trim();
          final r = db.saveAccMove(d);
          if (r.error != null) return r.error;
          app.changed();
          final amt = parseAmount(d.amountStr)!;
          app.toast('${kk[d.k]!.$1} ${money(amt, cur)}', undo: () { db.undoAccMoves(r.added); app.changed(); });
          return null;
        },
      );
    }),
    maxWidth: 620,
  );
}

/// Ανάληψη μετρητών: φεύγουν από τον λογαριασμό και μπαίνουν στο πορτοφόλι
Future<void> accAtm(BuildContext context, AppState app, J a) {
  final cash = app.db!.cashAccounts();
  return openAccMove(context, app, a, 'transfer', text: 'ATM', to: cash.isEmpty ? '' : strOf(cash.first['id']));
}

// ======================= νέο υπόλοιπο =======================
Future<void> openBal(BuildContext context, AppState app, J a) {
  final db = app.db!;
  final lb = db.lastBal(a);
  final cur = strOf(a['currency']);
  final amount = TextEditingController(text: lb != null ? amtStr(lb.balance) : ''), pct = TextEditingController();
  amount.selection = TextSelection(baseOffset: 0, extentOffset: amount.text.length);
  var date = todayStr();
  return _show(
    context,
    FormShell(
      title: 'Νέο υπόλοιπο: ${db.accLabel(a)}',
      controllers: [amount, pct],
      body: (ctx, set) {
        final c = ctx.hf;
        final diff = db.balDiff(a, parseAmount(amount.text));
        return [
          if (lb != null) Padding(padding: const EdgeInsets.only(top: 10), child: BoldText('Τελευταίο υπόλοιπο: <b>${money(lb.balance, cur)}</b> στις ${shortDate(lb.date)}', style: const TextStyle(fontSize: 17))),
          fLabel(ctx, 'Νέο υπόλοιπο'),
          AmountField(ctl: amount, autofocus: true, suffix: curSym(cur), onChanged: (_) => set(() {})),
          if (diff != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: diff.d.abs() < 0.005
                  ? const Text('Καμία μεταβολή.')
                  : Text.rich(TextSpan(children: [
                      TextSpan(text: '${diff.d > 0 ? 'Αύξηση' : 'Μείωση'} '),
                      TextSpan(text: '${money(diff.d.abs(), cur)}${diff.pct != null ? ' (${diff.d > 0 ? '+' : '−'}${pctStr(diff.pct!.abs())}%)' : ''}', style: TextStyle(fontWeight: FontWeight.w800, color: diff.d > 0 ? c.inc : c.exp)),
                      const TextSpan(text: ' από την προηγούμενη φορά.'),
                    ])),
            ),
          if (lb != null) ...[
            fLabel(ctx, 'ή ποσοστό μεταβολής % (π.χ. 3,5 ή −2)'),
            SizedBox(
              width: 160,
              child: TextField(
                controller: pct,
                keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                decoration: const InputDecoration(hintText: '0', suffixText: '%'),
                onChanged: (v) { final s = db.balFromPct(a, v.replaceAll('−', '-')); if (s != null) set(() => amount.text = s); },
              ),
            ),
          ],
          _field(ctx, 'Ημερομηνία', _dayBtn(ctx, date, (v) => set(() => date = v))),
        ];
      },
      onSave: () {
        final r = db.saveBal(a, amount.text, date);
        if (r.error != null) return r.error;
        app.changed();
        app.toast('${db.accLabel(a)}: ${money(parseAmount(amount.text)!, cur)}', undo: () { a['history'] = r.before; app.changed(); });
        return null;
      },
    ),
    maxWidth: 600,
  );
}

// ======================= στοιχεία λογαριασμού =======================
Future<void> openAccForm(BuildContext context, AppState app, [J? a]) {
  final db = app.db!;
  final d = db.accDraft(a);
  final bank = TextEditingController(text: d.bank), name = TextEditingController(text: d.name), owner = TextEditingController(text: d.owner), amount = TextEditingController(), rate = TextEditingController();
  void pick(String x) { d.currency = x; rate.text = _rateText(db, x); }
  pick(d.currency);
  final banks = db.knownBanks(), owners = {...db.knownOwners(), ...app.persons}.toList();
  return _show(
    context,
    FormShell(
      title: a != null ? 'Στοιχεία λογαριασμού' : 'Νέος λογαριασμός',
      controllers: [bank, name, owner, amount, rate],
      body: (ctx, set) => [
        // πρώτα το είδος: για «Μετρητά» δεν χρειάζεται τράπεζα
        fLabel(ctx, 'Είδος'),
        Wrap(spacing: 8, runSpacing: 8, children: [for (final (k, l, i) in accKinds) HfChip('$i $l', sel: d.kind == k, onTap: () => set(() => d.kind = k))]),
        if (d.kind == 'cash') ...[
          fLabel(ctx, 'Όνομα'),
          _tf(name, hint: 'π.χ. Πορτοφόλι, Μετρητά σπιτιού', width: 320),
          fHint(ctx, 'Όταν πληρώνετε με μετρητά, επιλέξτε στο έξοδο τα «Μετρητά», είτε στον λογαριασμό είτε στον τρόπο πληρωμής: το άλλο συμπληρώνεται μόνο του.'),
        ] else _pair(
          _field(ctx, 'Τράπεζα', Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _tf(bank, hint: 'π.χ. ΕΤΕ', autofocus: a == null),
            if (banks.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Wrap(spacing: 6, runSpacing: 6, children: [for (final b in banks) HfChip(b, small: true, sel: bank.text == b, onTap: () => set(() => bank.text = b))])),
          ])),
          _field(ctx, 'Όνομα ή αριθμός λογαριασμού', _tf(name, hint: 'π.χ. 795 ή Μισθοδοσία')),
        ),
        fLabel(ctx, 'Δικαιούχος'),
        _tf(owner),
        if (owners.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Wrap(spacing: 6, runSpacing: 6, children: [for (final o in owners) HfChip(o, small: true, sel: owner.text == o, onTap: () => set(() => owner.text = o))])),
        fLabel(ctx, 'Νόμισμα'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          // το ευρώ, όσα έχει ήδη σε λογαριασμούς, και αυτό που μόλις διάλεξε
          for (final x in {'EUR', ...db.usedCurrencies(), d.currency}) HfChip('${curSym(x)} ${currencyOf(x).title}', sel: d.currency == x, onTap: () => set(() => pick(x))),
          HfChip('Άλλο νόμισμα…', sel: false, onTap: () async { final x = await pickCurrency(ctx); if (x != null) set(() => pick(x)); }),
        ]),
        if (d.currency != 'EUR') ..._rateField(ctx, rate, d.currency, set),
        if (a == null) ...[fLabel(ctx, d.kind == 'cash' ? 'Διαθέσιμα μετρητά σήμερα' : 'Υπόλοιπο σήμερα'), SizedBox(width: 260, child: AmountField(ctl: amount, big: false, suffix: curSym(d.currency), hint: '0,00'))],
        if (d.kind == 'deposit') ...[
          fLabel(ctx, 'Ημερομηνία λήξης'),
          Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            _dayBtn(ctx, d.maturity, (v) => set(() => d.maturity = v), empty: 'Χωρίς ημερομηνία'),
            if (d.maturity.isNotEmpty) smallBtn(ctx, '✕ Χωρίς ημερομηνία', () => set(() => d.maturity = '')),
          ]),
          fHint(ctx, 'Θα εμφανιστεί υπενθύμιση μία εβδομάδα πριν από τη λήξη.'),
        ],
        if (a != null) ...[
          fLabel(ctx, 'Ιστορικό υπολοίπων'),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: HfTable(headers: const ['Ημερομηνία', 'Υπόλοιπο', ''], right: const {1}, rows: [
              for (var i = listOf(a['history']).length - 1; i >= 0; i--)
                () {
                  final h = listOf(a['history'])[i];
                  return [
                    Text(shortDate(strOf(h['date']))),
                    Text(money(numOf(h['balance']), strOf(a['currency'])), style: const TextStyle(fontWeight: FontWeight.w800)),
                    listOf(a['history']).length > 1
                        ? IconButton(
                            tooltip: 'Διαγραφή',
                            icon: const Icon(Icons.delete_outline_rounded, size: 20),
                            onPressed: () async {
                              if (!await confirmBox(ctx, 'Να διαγραφεί το υπόλοιπο ${money(numOf(h['balance']), strOf(a['currency']))} της ${shortDate(strOf(h['date']))};', ok: 'Διαγραφή', danger: true)) return;
                              db.deleteAccHist(a, i);
                              app.changed();
                              set(() {});
                            })
                        : const SizedBox.shrink(),
                  ];
                }(),
            ]),
          ),
          _check('Κλειστός λογαριασμός (δεν υπολογίζεται στα σύνολα)', d.archived, (v) => set(() => d.archived = v)),
        ],
      ],
      onSave: () {
        d
          ..bank = bank.text.trim()
          ..name = name.text.trim()
          ..owner = owner.text.trim()
          ..amountStr = amount.text;
        // πρώτα η ισοτιμία: χωρίς αυτήν το ποσό δεν μπορεί να μετρήσει στο σύνολο σε ευρώ
        if (d.currency != 'EUR' && (rate.text != _rateText(db, d.currency) || db.rateOf(d.currency) == null)) {
          final bad = db.setRate(rate.text, d.currency);
          if (bad != null) return bad;
        }
        final err = db.saveAcc(d);
        if (err != null) return err;
        app.changed();
        app.toast(a != null ? 'Ο λογαριασμός αποθηκεύτηκε.' : 'Νέος λογαριασμός.');
        return null;
      },
    ),
    maxWidth: 720,
  );
}

/// Λογαριασμός «Μετρητά (πορτοφόλι)» και άνοιγμα της καρτέλας του
void newCashAccount(BuildContext context, AppState app) {
  final a = app.db!.newCashAccount();
  app.changed();
  openAccView(context, app, a);
}

Future<void> closeZeroAccounts(BuildContext context, AppState app) async {
  final db = app.db!;
  final z = db.zeroAccounts();
  if (z.isEmpty) return;
  if (!await confirmBox(context, 'Να κλείσουν ${z.length} λογαριασμοί με 0 €;',
      body: '${z.map(db.accLabel).join('\n')}\n\nΔεν διαγράφονται: μεταφέρονται στους «Κλειστούς» και μπορούν να ανοίξουν ξανά από το ⚙.')) {
    return;
  }
  final closed = db.closeZeroAccounts();
  app.changed();
  app.toast('Έκλεισαν ${closed.length} λογαριασμοί', undo: () { for (final a in closed) { a['archived'] = false; } app.changed(); });
}

String _rateText(Db db, String cur) { final r = db.rateOf(cur); return r == null ? '' : rateStr(r); }

/// Το πεδίο της ισοτιμίας, με παράδειγμα από κάτω για να φαίνεται αν γράφτηκε ανάποδα
List<Widget> _rateField(BuildContext context, TextEditingController ctl, String cur, StateSetter set, {bool autofocus = false}) {
  final x = currencyOf(cur);
  final v = parseRate(ctl.text, cur);
  final n = x.about < 20 ? 100 : x.about < 2000 ? 1000 : 100000;
  return [
    fLabel(context, 'Ισοτιμία: 1 ευρώ σε ${x.name}'),
    SizedBox(width: 260, child: AmountField(ctl: ctl, big: false, autofocus: autofocus, suffix: x.symbol, onChanged: (_) => set(() {}))),
    fHint(context, '${v == null ? '' : '${money0(n, cur)} = ${eur(n / v)}. '}Τη βρίσκετε στην τράπεζά σας ή στο Google («1 EUR σε $cur»).'),
  ];
}

Future<void> openRate(BuildContext context, AppState app, String cur) {
  final db = app.db!;
  final ctl = TextEditingController(text: _rateText(db, cur));
  return _show(
    context,
    FormShell(
      title: '💱 Ισοτιμία: ${currencyOf(cur).name}',
      controllers: [ctl],
      body: (ctx, set) => _rateField(ctx, ctl, cur, set, autofocus: true),
      onSave: () {
        final err = db.setRate(ctl.text, cur);
        if (err != null) return err;
        app.changed();
        app.toast('Ισοτιμία: 1 € = ${_rateText(db, cur)} ${curSym(cur)}');
        return null;
      },
    ),
    maxWidth: 520,
  );
}

/// Όλα τα νομίσματα, με αναζήτηση στο όνομα ή στον κωδικό. Επιστρέφει τον κωδικό, ή null.
Future<String?> pickCurrency(BuildContext context) {
  final q = TextEditingController();
  return showHfDialog<String>(
    context,
    (_) => FormShell(
      title: '💱 Νόμισμα',
      controllers: [q],
      body: (ctx, set) {
        final s = normS(q.text.trim());
        final found = [for (final x in currencies) if (normS('${x.name} ${x.code}').contains(s)) x];
        return [
          const SizedBox(height: 12),
          TextField(controller: q, decoration: const InputDecoration(hintText: 'π.χ. λίρες ή GBP'), onChanged: (_) => set(() {})),
          const SizedBox(height: 8),
          for (final x in found)
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => Navigator.pop(ctx, x.code),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 8),
                child: Row(children: [
                  Expanded(child: Text(x.title, style: const TextStyle(fontWeight: FontWeight.w600))),
                  const SizedBox(width: 12),
                  Text(x.symbol == x.code ? x.code : '${x.symbol}  ${x.code}', style: TextStyle(color: ctx.hf.ink3)),
                ]),
              ),
            ),
          if (found.isEmpty) const EmptyNote('Δεν βρέθηκε τέτοιο νόμισμα.'),
        ];
      },
    ),
    maxWidth: 520,
  );
}

// ======================= ασφάλειες και τέλη =======================
Future<void> openPolForm(BuildContext context, AppState app, [J? p]) {
  if (viewOnly(app, p)) return Future.value();
  final db = app.db!;
  final d = db.polDraft(p);
  final name = TextEditingController(text: d.name), what = TextEditingController(text: d.what), co = TextEditingController(text: d.company), num = TextEditingController(text: d.number), amount = TextEditingController(text: d.amountStr);
  final cats = stableSorted(db.categories.where((c) => c['type'] == 'expense' && c['archived'] != true), (a, b) => elCompare(strOf(a['name']), strOf(b['name'])));
  return _show(
    context,
    FormShell(
      title: p != null ? '🛡️ Ασφάλεια / τέλος' : '🛡️ Νέα ασφάλεια / τέλος',
      controllers: [name, what, co, num, amount],
      body: (ctx, set) => [
        fLabel(ctx, 'Είδος'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (k, i, l) in polKinds)
            HfChip('$i $l', sel: d.pk == k, onTap: () => set(() {
                  d.name = name.text.trim();
                  db.polKindChange(d, k);
                  name.text = d.name;
                })),
        ]),
        _pair(
          _field(ctx, 'Όνομα', _tf(name)),
          _field(ctx, 'Αφορά (π.χ. αυτοκίνητο, σπίτι, πρόσωπο)', _tf(what)),
        ),
        _pair(
          _field(ctx, 'Εταιρεία (προαιρετικά)', _tf(co)),
          _field(ctx, 'Αριθμός συμβολαίου (προαιρετικά)', _tf(num)),
        ),
        _row([
          _field(ctx, 'Ποσό ανά πληρωμή', AmountField(ctl: amount, big: false, hint: '—'), width: 200),
          _field(ctx, 'Επόμενη πληρωμή', Wrap(spacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
            _dayBtn(ctx, d.next, (v) => set(() => d.next = v), empty: 'Χωρίς ημερομηνία'),
            if (d.next.isNotEmpty) IconButton(tooltip: 'Χωρίς ημερομηνία', onPressed: () => set(() => d.next = ''), icon: const Icon(Icons.close_rounded)),
          ])),
        ]),
        fLabel(ctx, 'Συχνότητα'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (n, l) in const [(12, 'Μία φορά τον χρόνο'), (6, 'Κάθε 6 μήνες'), (3, 'Κάθε 3 μήνες'), (1, 'Κάθε μήνα')]) HfChip(l, sel: d.every == n, onTap: () => set(() => d.every = n)),
        ]),
        fLabel(ctx, 'Κατηγορία εξόδων'),
        DropdownButtonFormField<String>(
          initialValue: d.cat,
          isExpanded: true,
          items: [
            const DropdownMenuItem(value: '', child: Text('—')),
            for (final c in cats) DropdownMenuItem(value: strOf(c['id']), child: Text('${c['icon']} ${c['name']}')),
            if (d.cat.isNotEmpty && !cats.any((c) => c['id'] == d.cat)) DropdownMenuItem(value: d.cat, child: Text(db.catName(d.cat))),
          ],
          onChanged: (v) => set(() => d.cat = v ?? ''),
        ),
      ],
      onSave: () {
        d
          ..name = name.text.trim()
          ..what = what.text.trim()
          ..company = co.text.trim()
          ..number = num.text.trim()
          ..amountStr = amount.text.trim();
        final err = db.savePol(d);
        if (err != null) return err;
        app.changed();
        app.toast('Αποθηκεύτηκε.');
        return null;
      },
      onDelete: p == null
          ? null
          : () async {
              if (!await confirmBox(context, 'Να διαγραφεί αυτή η ασφάλεια / τέλος;', body: 'Οι πληρωμές που έχουν καταχωρηθεί στα έξοδα διατηρούνται.', ok: 'Διαγραφή', danger: true)) return false;
              db.deletePol(p);
              app.changed();
              return true;
            },
    ),
    maxWidth: 720,
  );
}

Future<void> openPolPay(BuildContext context, AppState app, J p) {
  if (viewOnly(app, p)) return Future.value();
  final db = app.db!;
  final amount = TextEditingController(text: truthy(p['amount']) ? amtStr(numOf(p['amount'])) : '');
  var date = todayStr(), add = truthy(p['categoryId']);
  final next = truthy(p['next']) ? shortDate(db.nextPolDate(p)) : '—';
  return _show(
    context,
    FormShell(
      title: '✓ Πληρωμή: ${p['name']}${truthy(p['what']) ? ' – ${p['what']}' : ''}',
      color: context.hf.exp,
      controllers: [amount],
      body: (ctx, set) => [
        fLabel(ctx, 'Ποσό'),
        AmountField(ctl: amount, autofocus: true),
        fLabel(ctx, 'Ημερομηνία πληρωμής'),
        Align(alignment: Alignment.centerLeft, child: _dayBtn(ctx, date, (v) => set(() => date = v))),
        const SizedBox(height: 8),
        _check('Καταχώρηση και στα έξοδα${truthy(p['categoryId']) ? ' (${db.catName(p['categoryId'] as String?)})' : ''}', add, (v) => set(() => add = v)),
        BoldText('Επόμενη πληρωμή: <b>$next</b>.'),
      ],
      onSave: () {
        final err = db.payPol(p, amountStr: amount.text, date: date, addExpense: add);
        if (err != null) return err;
        app.changed();
        app.toast('Πληρώθηκε: ${p['name']} – ${eur(numOf(p['amount']))}${truthy(p['next']) ? ' · επόμενη ${shortDate(strOf(p['next']))}' : ''}');
        return null;
      },
    ),
    maxWidth: 600,
  );
}

// ======================= «Η χρονιά σου» =======================
Future<void> openYearReview(BuildContext context, AppState app, int year) {
  final db = app.db!;
  final r = db.yearReview(year);
  return _show(
    context,
    FormShell(
      title: '✨ Απολογισμός έτους $year',
      body: (ctx, set) {
        final c = ctx.hf;
        Widget card(String label, String val, String sub, Color col) => SizedBox(
              width: 200,
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: c.soft, borderRadius: BorderRadius.circular(18), border: Border.all(color: c.line)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(label, style: TextStyle(color: c.ink2, fontWeight: FontWeight.w600)),
                  Text(val, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: col)),
                  if (sub.isNotEmpty) Text(sub, style: TextStyle(color: c.ink3, fontSize: 13.5)),
                ]),
              ),
            );
        Widget h3(String t) => Padding(padding: const EdgeInsets.only(top: 18, bottom: 8), child: Text(t, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)));
        final bal = r.bal;
        final topMax = r.top.isEmpty ? 1.0 : r.top.first.v;
        final diffM = r.m1 - r.m0;
        return [
          const SizedBox(height: 10),
          Wrap(spacing: 12, runSpacing: 12, children: [
            card('Έσοδα', eur0(r.tI), '', c.inc),
            card('Έξοδα', eur0(r.tE), r.lastE != 0 ? '${r.tE > r.lastE ? '▲' : '▼'} ${((r.tE - r.lastE) / r.lastE * 100).abs().round()}% από ${r.upto < 12 ? 'τους ίδιους μήνες του ${year - 1}' : 'το ${year - 1}'}' : '', c.exp),
            card(bal >= 0 ? 'Υπόλοιπο' : 'Έλλειμμα', eur0(bal.abs()), r.tI != 0 ? 'το ${(bal.abs() / r.tI * 100).round()}% των εσόδων' : '', bal >= 0 ? c.inc : c.exp),
            if (r.m0 != 0 || r.m1 != 0) card('Περιουσία', eur0(r.m1), '${diffM >= 0 ? '+' : '−'}${eur0(diffM.abs())} από 1/1', diffM >= 0 ? c.inc : c.exp),
          ]),
          if (r.isCur) fHint(ctx, 'Η χρονιά δεν έχει ολοκληρωθεί: τα ποσά υπολογίζονται έως σήμερα.'),
          Wrap(spacing: 30, runSpacing: 0, children: [
            SizedBox(
              width: 330,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                h3('Κυριότερες κατηγορίες εξόδων'),
                if (r.top.isEmpty) const Text('—'),
                for (final t in r.top)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Row(children: [Expanded(child: Text('${db.catIcon(t.id)} ${db.catName(t.id)}')), Text(eur0(t.v), style: const TextStyle(fontWeight: FontWeight.w800))]),
                      const SizedBox(height: 3),
                      ClipRRect(borderRadius: BorderRadius.circular(6), child: LinearProgressIndicator(value: math.max(.03, t.v / topMax), minHeight: 8, color: c.exp, backgroundColor: c.track)),
                    ]),
                  ),
              ]),
            ),
            SizedBox(
              width: 330,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                h3('Μηνιαία στοιχεία'),
                if (r.maxM != null) BoldText('📈 Υψηλότερα έξοδα: <b>${months[r.maxM!.i]}</b>, ${eur0(r.maxM!.v)}.'),
                if (r.minM != null && r.minM != r.maxM) BoldText('📉 Χαμηλότερα έξοδα: <b>${months[r.minM!.i]}</b>, ${eur0(r.minM!.v)}.'),
                if (r.monthsN > 0) BoldText('Μέσος όρος εξόδων: <b>${eur0(r.tE / r.monthsN)}</b> τον μήνα.'),
                if (r.rentC != 0 || r.rentX != 0) ...[
                  h3('Ενοίκια'),
                  BoldText('Ενοίκια συμβολαίου (μερίδιό μας): <b>${eur0(r.rentC)}</b>${r.rentX != 0 ? '\nΕισπράξεις παλαιών οφειλών: <b>${eur0(r.rentX)}</b>' : ''}'),
                ],
              ]),
            ),
          ]),
          if (r.big.isNotEmpty) ...[
            h3('Τα 5 μεγαλύτερα έξοδα'),
            HfTable(
              headers: const ['Ημερομηνία', 'Περιγραφή', 'Ποσό'],
              right: const {2},
              rows: [
                for (final t in r.big)
                  [
                    Text(shortDate(strOf(t['date']))),
                    Text('${db.catIcon(t['categoryId'] as String?)} ${db.catName(t['categoryId'] as String?)}${truthy(t['note']) ? ' – ${t['note']}' : ''}'),
                    Text(eur(numOf(t['amount'])), style: TextStyle(color: c.exp, fontWeight: FontWeight.w800)),
                  ],
              ],
              onTap: (i) { Navigator.pop(ctx); app.hooks?.openTx('', id: strOf(r.big[i]['id'])); },
            ),
          ],
          h3('Έσοδα και έξοδα ανά μήνα'),
          monthChartWidget(ctx, r.agg.mInc, r.agg.mExp, r.lastY, year),
        ];
      },
    ),
    maxWidth: 860,
  );
}

/// Πρόταση προβλέψεων: όσα ξοδέψαμε πέρσι, στρογγυλεμένα στα 10 €
Future<void> suggestBudgets(BuildContext context, AppState app) async {
  final db = app.db!;
  final y = now.year - 1;
  final sug = db.budgetSuggestions(y);
  if (sug.isEmpty) { app.toast('Δεν υπάρχουν έξοδα για το $y.'); return; }
  if (!await confirmBox(context, 'Να οριστούν ως προβλέψεις τα ποσά του $y σε ${sug.length} κατηγορίες;', body: 'Αλλάζουν και όσες έχουν ήδη πρόβλεψη. Μπορείτε να το αναιρέσετε.')) return;
  final before = db.applyBudgets(sug);
  app.changed();
  app.toast('Προβλέψεις από το $y: ${sug.length} κατηγορίες', undo: () { for (final (c, b) in before) { c['budget'] = b; } app.changed(); });
}

// ======================= κλείσιμο μήνα =======================
typedef MonthSaved = ({String? path, String? error, List<String> copies});

/// Κλείσιμο μήνα: σώζει μόνο του το PDF κάθε μήνα που έκλεισε στον φάκελο «Μηνιαίες συνόψεις»
/// (και στα δεύτερα αντίγραφα) και δείχνει πώς πήγε. [force] = από το κουμπί στις Ρυθμίσεις.
/// Επιστρέφει false αν δεν υπήρχε τίποτα να κλείσει.
Future<bool> runMonthClose(BuildContext context, AppState app, {bool force = false}) async {
  final d = app.db;
  if (d == null) return false;
  final r = d.monthClose(force: force);
  if (r.changed) app.persist();
  final x = r.sum;
  if (x == null) return false;
  MonthSaved? saved;
  for (var i = r.more; i >= 0; i--) {
    final s = addMonths(x.s, -i);
    final res = await archiveMonthPdf(app, s);
    if (i == 0) saved = res;
  }
  if (!context.mounted) return true;
  // στο μεταξύ άνοιξε κάτι άλλο: το PDF σώθηκε, το μήνυμα δεν χρειάζεται (εκτός αν το ζήτησε ο χρήστης)
  if (!force && Navigator.of(context).canPop()) return true;
  await showMonthClose(context, app, x, r.more, saved: saved);
  return true;
}

Future<void> showMonthClose(BuildContext context, AppState app, CloseSummary x, int more, {MonthSaved? saved}) {
  final db = app.db!;
  final name = months[x.m - 1];
  final diff = x.pE != 0 ? ((x.tE - x.pE) / x.pE * 100).round() : null;
  final prevAcc = months[(x.m + 10) % 12].replaceFirst(RegExp(r'ς$'), '');
  return _show(
    context,
    FormShell(
      title: '📅 Κλείσιμο μήνα: $name',
      body: (ctx, set) {
        final c = ctx.hf;
        Widget tot(String l, double v, Color col) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(l, style: TextStyle(color: c.ink2, fontWeight: FontWeight.w600)),
              Text(v < 0 ? '−${eur(-v)}' : eur(v), style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: col)),
            ]);
        Widget row(String l, String v, {Color? col}) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(children: [Expanded(child: Text(l, style: const TextStyle(fontSize: 16))), Text(v, style: TextStyle(fontWeight: FontWeight.w800, color: col))]),
            );
        return [
          const SizedBox(height: 10),
          Wrap(spacing: 30, runSpacing: 10, children: [tot('Έσοδα', x.tI, c.inc), tot('Έξοδα', x.tE, c.exp), tot('Υπόλοιπο', x.bal, x.bal < 0 ? c.exp : c.inc)]),
          if (diff != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text.rich(
                diff > 3
                    ? TextSpan(children: [TextSpan(text: '▲ $diff% περισσότερα έξοδα', style: TextStyle(color: c.exp, fontWeight: FontWeight.w800)), TextSpan(text: ' από τον $prevAcc.')])
                    : diff < -3
                        ? TextSpan(children: [TextSpan(text: '▼ ${-diff}% λιγότερα έξοδα', style: TextStyle(color: c.inc, fontWeight: FontWeight.w800)), TextSpan(text: ' από τον $prevAcc.')])
                        : TextSpan(text: 'Έξοδα περίπου ίδια με τον $prevAcc.'),
                style: const TextStyle(fontSize: 17),
              ),
            ),
          if (x.top.isNotEmpty) ...[fLabel(ctx, 'Κυριότερες κατηγορίες εξόδων'), for (final t in x.top) row('${db.catIcon(t.id)} ${db.catName(t.id)}', eur(t.v))],
          if (x.unpaid.isNotEmpty) ...[
            fLabel(ctx, 'Ενοίκια με υπόλοιπο'),
            for (final u in x.unpaid) row('🔑 ${u.t['name']}', eur(round2(u.st.due - u.st.paid)), col: c.exp),
          ] else
            Padding(padding: const EdgeInsets.only(top: 14), child: Text('✓ Όλα τα ενοίκια του μήνα πληρώθηκαν.', style: TextStyle(color: c.inc, fontSize: 16, fontWeight: FontWeight.w700))),
          const SizedBox(height: 14),
          if (saved?.path != null)
            fHint(ctx, '📄 Η σύνοψη σε PDF αποθηκεύτηκε στον φάκελο «Μηνιαίες συνόψεις»${saved!.copies.isNotEmpty ? ' και στο ${saved.copies.map((k) => k == 'usb' ? 'USB' : 'cloud').join(' και στο ')}' : ''}.${more > 0 ? ' Αποθηκεύτηκαν και $more προηγούμενοι μήνες που εκκρεμούσαν.' : ''}')
          else if (saved?.error != null)
            fHint(ctx, '⚠️ Το PDF δεν αποθηκεύτηκε: ${saved!.error}')
          else if (more > 0)
            fHint(ctx, 'Έκλεισαν και $more προηγούμενοι μήνες που εκκρεμούσαν.'),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            OutlinedButton(
              onPressed: () async {
                if (saved?.path != null) {
                  final err = await openFile(saved!.path!);
                  if (err != null) app.toast(err);
                } else {
                  await exportMonthPdf(app, x.y, x.m);
                }
              },
              child: const GText('📄 Άνοιγμα PDF'),
            ),
            if (isDesktop) OutlinedButton(onPressed: () => openDir(app.storage.monthsDir), child: const GText('📂 Μηνιαίες συνόψεις')),
          ]),
        ];
      },
    ),
    maxWidth: 600,
  );
}
