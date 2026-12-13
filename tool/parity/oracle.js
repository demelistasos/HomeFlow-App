// Σύγκριση με το παλιό HomeFlow (Electron).
// Τρέχει τον ΠΑΛΙΟ κώδικα (../app/renderer/js) πάνω στα ΨΕΥΤΙΚΑ δεδομένα δοκιμής (../app/tests/fixture.js)
// με σταθερή ημερομηνία, και γράφει:
//   test/parity/fixture.json   τα ψεύτικα δεδομένα (όπως είναι, πριν το normalize)
//   test/parity/expected.json  τι υπολογίζει το παλιό HomeFlow
// Οι δοκιμές του Flutter (test/parity_test.dart) υπολογίζουν τα ίδια και τα συγκρίνουν.
// ΠΟΤΕ πραγματικά δεδομένα εδώ.
//
//   node tool/parity/oracle.js
'use strict';
const fs = require('fs');
const path = require('path');
const vm = require('vm');

const ROOT = path.resolve(__dirname, '..', '..');
const OLD = path.resolve(ROOT, '..', 'app');
const FIXED = new Date(2026, 11, 12, 12, 0, 0).getTime(); // 12 Δεκεμβρίου 2026, 12:00 (τοπική ώρα)

const RealDate = Date;
class FakeDate extends RealDate {
  constructor(...a) { if (a.length === 0) super(FIXED); else super(...a); }
  static now() { return FIXED; }
}

const { makeFixture } = require(path.join(OLD, 'tests', 'fixture.js'));
const fixture = makeFixture(new RealDate(FIXED));

const noop = () => {};
const el = () => ({ style: {}, dataset: {}, classList: { add: noop, remove: noop, toggle: noop }, appendChild: noop, addEventListener: noop, setAttribute: noop });
const ctx = {
  console, Date: FakeDate, Math, JSON, Intl, Promise, Set, Map, Array, Object, String, Number, RegExp, Error, isNaN, isFinite, parseFloat, parseInt, Symbol, Uint8Array, Uint32Array, TextEncoder,
  setTimeout: noop, setInterval: noop, clearTimeout: noop, clearInterval: noop,
  localStorage: { getItem: () => null, setItem: noop, removeItem: noop },
  navigator: { platform: 'Win32', userAgent: 'Windows' },
  crypto: require('crypto').webcrypto,
  document: { querySelector: () => null, querySelectorAll: () => [], getElementById: () => null, addEventListener: noop, createElement: el, body: el(), documentElement: el() },
  matchMedia: () => ({ matches: false, addEventListener: noop }),
  MutationObserver: class { observe() {} disconnect() {} },
  requestAnimationFrame: noop, getComputedStyle: () => ({ getPropertyValue: () => '' }), innerWidth: 1400, innerHeight: 900, screen: { width: 1920, height: 1080 }, location: { href: '' },
  addEventListener: noop
};
ctx.window = ctx;
vm.createContext(ctx);

const html = fs.readFileSync(path.join(OLD, 'renderer', 'index.html'), 'utf8');
const skip = new Set(['js/init.js', 'js/events.js', 'js/features/update.js']);
const files = [...html.matchAll(/<script src="([^"]+)"/g)].map(m => m[1]).filter(f => !skip.has(f));
let src = files.map(f => fs.readFileSync(path.join(OLD, 'renderer', f), 'utf8').replace(/^'use strict';/m, '')).join('\n;\n');

src += `
;globalThis.__run = (fixtureJson) => {
  const strip = s => String(s).replace(/<[^>]+>/g, '').replace(/&amp;/g, '&').replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&quot;/g, '"').replace(/&#39;/g, "'");
  DB = normalize(JSON.parse(fixtureJson));
  const normalized = JSON.parse(JSON.stringify(DB));
  const __ids0 = []; (function w(v) { if (Array.isArray(v)) v.forEach(w); else if (v && typeof v === "object") for (const k of Object.keys(v)) { if (k === "id" && typeof v[k] === "string") __ids0.push(v[k]); w(v[k]); } })(DB);
  const added = generateRecurring();
  const generated = DB.transactions.filter(t => t.source === 'recurring' && t.planned).map(t => ({ date: t.date, type: t.type, amount: t.amount, categoryId: t.categoryId, note: t.note, recurringId: t.recurringId }));
  const out = { today: todayStr(), normalized, added, generated, months: {}, reminders: [], tenants: {}, accounts: {}, years: {}, categoryYear: {} };
  const Y = now.getFullYear();
  for (let m = 1; m <= 12; m++) {
    for (const y of [Y - 1, Y]) {
      const exp = txIn(y, m, { type: 'expense' }), inc = txIn(y, m, { type: 'income' }), pl = txIn(y, m, { planned: true });
      const ev = calEvents(y, m);
      out.months[ymOf(y, m)] = {
        exp: sum(exp), inc: sum(inc), planned: pl.length,
        cal: Object.fromEntries(Object.entries(ev).map(([d, l]) => [d, l.map(e => ({ icon: e.icon, text: e.text, amt: e.amt || 0, cls: e.cls }))])),
        rent: Object.fromEntries(DB.tenants.filter(t => tenantActiveIn(t, ymOf(y, m))).map(t => { const st = tenantMonthStatus(t, ymOf(y, m)); return [t.id, { due: st.due, paid: st.paid, cls: st.cls, text: st.text }]; }))
      };
    }
  }
  out.reminders = reminders().map(r => ({ sort: r.sort, cls: r.cls, icon: r.icon, text: strip(r.text), sub: strip(r.sub) }));
  for (const t of DB.tenants) { const l = tenantLedger(t); out.tenants[t.id] = { balance: l.balance, rows: l.rows.map(r => ({ s: r.s, due: r.due, paid: r.paid, bal: r.bal })) }; }
  for (const a of DB.accounts) { const b = accBalanceAt(a); out.accounts[a.id] = b ? { date: b.date, balance: b.balance } : null; }
  for (const y of [Y - 5, Y - 1, Y]) { const a = yearAgg(y); out.years[y] = { mExp: a.mExp.map(round2), mInc: a.mInc.map(round2), mExpNoExtra: a.mExpNoExtra.map(round2), monthly: monthlyExpensesFor(y) }; }
  for (const c of DB.categories) out.categoryYear[c.id] = { last: categoryYearTotal(c.id, Y - 1), avg: catLastYearAvg(c.id, Y) };
  out.format = [0, 5, 1234.5, 12345.678, -1234.5, 0.005, 1.005, 2.675, 1234567, 99.995].map(n => [n, eur(n), eur0(n), hrs(n)]);
  // ---- Φάση 2: φίλτρα, αναζήτηση, φόρμα, πάγια ----
  const LF = [
    { year: Y, month: 0, type: 'all', cat: '', q: '' }, { year: Y, month: 12, type: 'expense', cat: '', q: '' }, { year: 0, month: 0, type: 'all', cat: '', q: 'λαϊκή' },
    { year: 0, month: 0, type: 'income', cat: '', q: '' }, { year: Y - 1, month: 0, type: 'all', cat: '', q: '50' }, { year: 0, month: 0, type: 'all', cat: 'x_rent', q: '' }
  ];
  out.lists = LF.map(f => { ui.list = { ...f, limit: 200 }; return filteredList().map(t => t.id); });
  const SKIP_G = ['Σελίδες και ενέργειες', 'Βοήθεια', 'Γρήγορα'];
  out.search = ['λαϊκή', 'ενοίκια', 'maria', '50', 'δεη', 'σουπερ', 'eurobank', 'μαρ'].map(q => [q, searchAll(q).filter(r => !SKIP_G.includes(r.group)).map(r => r.group + ' | ' + r.title)]);
  out.usage = { expense: usageCount('expense'), income: usageCount('income') };
  out.catOrder = ['expense', 'income'].map(type => { const usage = usageCount(type); return activeCats(type).slice().sort((a, b) => (usage[b.id] || 0) - (usage[a.id] || 0) || a.order - b.order).map(c => c.id); });
  out.notes = Object.fromEntries(DB.categories.map(c => [c.id, frequentNotes(c.id)]));
  out.covers = [];
  for (const t of DB.tenants) for (const amt of [100, 400, 800, 1250, 2000]) for (const date of [todayStr(), Y + '-03-05']) out.covers.push([t.id, amt, date, coverOptions({ type: 'income', tenantId: t.id, categoryId: rentCatId(), date }, amt)]);
  out.rec = DB.recurring.map(r => ({ id: r.id, freq: freqText(r), next: nextDue(r), ended: recEnded(r) }));
  out.recMonthly = ['expense', 'income'].map(type => round2(DB.recurring.filter(r => r.active && !recEnded(r) && r.type === type).reduce((a, r) => a + r.amount / (r.every || 1), 0)));
  out.payAccounts = payAccounts().map(a => a.id);
  out.norm = ['Λαϊκή', 'ΆΈΉΊΌΎΏ ΪΫ ΐΰ', 'Σούπερ Μάρκετ', 'Café Müller', 'οδός'].map(x => [x, normS(x), skel(x)]);
  // ---- Φάση 3: ενοίκια, ΔΕΗ, οφειλές, αυτοκίνητα, εφορία, χωράφι ----
  out.p3 = {
    currentRent: Object.fromEntries(DB.tenants.map(t => [t.id, currentRent(t)])),
    split: Object.fromEntries(DB.tenants.map(t => [t.id, [Y - 1, Y].map(y => tenantYearSplit(t, y))])),
    later: Object.fromEntries(DB.tenants.map(t => [t.id, tenantLedger(t).later.length])),
    decl: [Y - 1, Y].map(y => declRows(y).map(r => ({ id: r.t.id, months: r.months, rents: r.rents, contract: r.contract, received: r.received, rentPaid: r.rentPaid, extra: r.extra, share: r.share, ours: r.ours, oursRec: r.oursRec }))),
    rentTabs: { active: DB.tenants.filter(t => !t.end || t.end >= curYM()).map(t => t.id), gone: DB.tenants.filter(t => t.end && t.end < curYM()).map(t => t.id),
      unpaid: DB.tenants.filter(t => (!t.end || t.end >= curYM()) && tenantActiveIn(t, curYM()) && tenantMonthStatus(t, curYM()).cls !== "ok").map(t => t.id), owing: DB.tenants.filter(t => tenantLedger(t).balance > 0.005).map(t => t.id) },
    rentSum: (() => { const s = curYM(); let expect = 0, got = 0, owed = 0, gotExtra = 0; for (const t of DB.tenants.filter(t => !t.end || t.end >= s)) { if (tenantActiveIn(t, s)) { const st = tenantMonthStatus(t, s); expect += st.due; got += st.paid; gotExtra += splitPaid(st.due, st.paid).extra; } } for (const t of DB.tenants) { const b = tenantLedger(t).balance; if (b > 0) owed += b; } return { expect, got, gotExtra, owed }; })(),
    leaveBal: DB.tenants.map(t => [t.id, ["2026-06", "2026-11", ""].map(e => tenantLedger({ ...t, end: e || t.end }).balance)]),
    pay: DB.tenants.map(t => { const st = tenantMonthStatus(t, curYM()); const suggest = st.due > st.paid ? round2(st.due - st.paid) : currentRent(t); return [t.id, suggest ? numFmt.format(suggest).replace(/\\./g, "") : ""]; }),
    power: (DB.powers || []).map(c => ({ owed: c.bills.reduce((a, b) => a + (b.metered.who && !b.metered.paid ? b.metered.amount : 0) + (b.rest.tenant && !b.rest.paid ? b.rest.amount : 0), 0), calc: c.bills.map(b => powerCalc(c, b)) })),
    powerOwedCount: powerOwedCount(),
    people: DB.people.map(p => [p.id, personBalance(p)]),
    cars: DB.cars.map(c => ({ id: c.id, km: carKm(c), service: carService(c) && { next: carService(c).next, left: carService(c).left }, ykm: [Y - 1, Y].map(y => carYearKm(c, y)), fuel: c.fuelCategoryId ? sum(DB.transactions.filter(t => t.categoryId === c.fuelCategoryId && yOf(t) === Y && !t.planned)) : 0, sub: strip(carSub(c)) })),
    tax: [Y - 1, Y].map(year => { const list = taxInst().filter(x => +x.i.due.slice(0, 4) === year); return { paid: round2(list.filter(x => x.i.paid).reduce((a, x) => a + x.i.amount, 0)), left: round2(list.filter(x => !x.i.paid).reduce((a, x) => a + x.i.amount, 0)), overdue: list.filter(x => !x.i.paid && x.i.due < todayStr()).map(x => x.t.id + "#" + x.k), next: list.filter(x => !x.i.paid).sort((a, b) => a.i.due.localeCompare(b.i.due)).slice(0, 6).map(x => x.t.id + "#" + x.k), spent: sum(DB.transactions.filter(t => t.type === "expense" && !t.planned && yOf(t) === year && t.categoryId === taxCatId())), obligations: DB.taxes.filter(t => t.installments.some(i => +i.due.slice(0, 4) === year)).map(t => t.id) }; }),
    field: { years: [...new Set([...fieldCfg().waterings.map(w => +w.date.slice(0, 4)), ...fieldCfg().payments.map(p => p.year)])].sort((a, b) => b - a).map(y => { const r = fieldYear(y); return { y, ws: r.ws.map(w => w.id), hours: r.hours, paid: r.paid }; }), rate: fieldRate(), cat: fieldCatId(),
      payYear: (() => { const y0 = now.getFullYear(); const prev = fieldYear(y0 - 1); return prev.hours && !prev.paid ? y0 - 1 : y0; })(), suggest: [Y - 1, Y].map(y => { const r = fieldYear(y); return r.hours && fieldRate() ? numFmt.format(Math.round(r.hours * fieldRate())).replace(/\\./g, "") : ""; }) }
  };

  // ---- Φάση 4: χρήματα, χρονιά, ιστορικό, κλείσιμο μήνα, ασφάλειες ----
  out.p4 = (() => {
    const r = {};
    r.totals = [undefined, Y + '-01-01', '2026-06-30', '2025-12-31'].map(d => moneyTotals(d));
    r.chart = (() => { const dates = DB.accounts.flatMap(a => [...a.history.map(h => h.date), ...(a.moves || []).map(m => m.date)]).sort(); if (!dates.length) return []; const pts = []; let s = dates[0].slice(0, 7); const end = curYM(); for (let g = 0; s <= end && g < 240; s = addMonths(s, 1), g++) pts.push({ s, v: moneyTotals(s + '-' + pad(lastDay(s))).all }); const show = pts.slice(-12); return show.length < 2 ? [] : show; })();
    r.byBank = (() => { const byBank = {}; for (const a of DB.accounts.filter(a => !a.archived)) { const b = (lastBal(a) || {}).balance || 0; const k = a.bank || kindLabel(a.kind)[1]; byBank[k] = (byBank[k] || 0) + toEur(b, a.currency); } return Object.entries(byBank).sort((a, b) => b[1] - a[1]); })();
    r.diff = DB.accounts.map(a => { const lb = lastBal(a); const hs = a.history, last = hs[hs.length - 1]; const moved = lb && last && Math.abs(lb.balance - last.balance) > 0.005; const prev = moved ? last : (hs.length > 1 ? hs[hs.length - 2] : null); return [a.id, lb && prev ? lb.balance - prev.balance : 0, prev ? prev.date : null]; });
    r.groups = KINDS.map(([k]) => [k, DB.accounts.filter(a => !a.archived && a.kind === k).sort((x, y) => (x.bank || '').localeCompare(y.bank || '', 'el') || x.order - y.order).map(a => a.id)]);
    r.pie = (() => { const parts = KINDS.map(([k, label, icon], i) => { let v = 0; for (const a of DB.accounts) if (!a.archived && a.kind === k) { const b = lastBal(a); if (b) v += toEur(b.balance, a.currency); } return { k, v: Math.max(0, v) }; }).filter(p => p.v > 0.5); const usd = DB.accounts.filter(a => !a.archived && a.currency === 'USD').reduce((s, a) => s + Math.max(0, toEur((lastBal(a) || {}).balance || 0, 'USD')), 0); return { parts, usd }; })();
    r.invest = DB.accounts.map(a => [a.id, accInvestStats(a)]);
    r.accChart = DB.accounts.map(a => { const pts = accTimeline(a).filter(x => x.started).map(x => ({ d: x.date, v: x.bal })); const by = {}; for (const p of pts) by[p.d] = p.v; const ds = Object.keys(by).sort().slice(-40); return [a.id, ds.length < 2 ? [] : ds.map(d => ({ d, v: by[d] }))]; });
    r.zero = zeroAccounts().map(a => a.id); r.cash = cashAccounts().map(a => a.id);
    r.balDiff = [6200.5, 6300, 6000, 'x'].map(v => strip(balDiffHint(accById('a1'), parseAmount(String(v)))));
    r.pol = { yearly: round2(DB.policies.reduce((a, p) => a + (p.amount || 0) * 12 / (p.every || 12), 0)), cats: POL_KINDS.map(k => [k[0], polDefaultCat(k[0])]),
      next: [['2026-01-31', 1], ['2026-01-31', 12], ['2024-02-29', 12], ['2026-08-31', 6], ['2026-11-30', 3], ['', 12], ['2026-12-15', 0]].map(([n, e]) => nextPolDate({ next: n, every: e })) };
    r.people = [Y - 1, Y].map(y => personYearRows(y));
    r.history = historyRows();
    r.review = [Y - 1, Y].map(year => { const a = yearAgg(year); const sumA = arr => round2(arr.reduce((x, y) => x + y, 0)); const tI = sumA(a.mInc), tE = sumA(a.mExp); const lastY = monthlyExpensesFor(year - 1); const upto = year === now.getFullYear() ? now.getMonth() + 1 : 12; const lastE = lastY ? sumA(lastY.slice(0, upto)) : 0;
      const months = a.mExp.map((v, i) => ({ i, v })).filter(m => m.v > 0); const maxM = months.slice().sort((x, y) => y.v - x.v)[0], minM = months.slice().sort((x, y) => x.v - y.v)[0];
      const cats = Object.entries(a.exp).map(([id, arr]) => ({ id, v: sumA(arr) })).filter(c => c.v > 0).sort((x, y) => y.v - x.v);
      const big = DB.transactions.filter(t => yOf(t) === year && t.type === 'expense' && !t.planned).sort((x, y) => y.amount - x.amount).slice(0, 5).map(t => t.id);
      const dr = declRows(year); const isCur = year === now.getFullYear();
      return { tI, tE, lastE, upto, maxM: maxM || null, minM: minM || null, n: months.length, top: cats.slice(0, 6), big, rentC: round2(dr.reduce((s, r) => s + r.ours, 0)), rentX: round2(dr.reduce((s, r) => s + r.extra, 0)), m0: moneyTotals(year + '-01-01').all, m1: moneyTotals(isCur ? todayStr() : year + '-12-31').all }; });
    r.budget = [Y - 1, Y].map(y => DB.categories.filter(c => c.type === 'expense' && !c.archived && !c.extra).map(c => ({ id: c.id, v: categoryYearTotal(c.id, y) })).filter(x => x.v > 0).map(x => [x.id, x.v, Math.round(x.v / 10) * 10]));
    r.close = ['2026-11', '2026-10', '2026-03', '2025-12'].map(s => { const x = closeSummary(s); return { tI: x.tI, tE: x.tE, bal: x.bal, pE: x.pE, top: x.top, unpaid: x.unpaid.map(u => [u.t.id, u.st.due, u.st.paid]) }; });
    r.hasData = ['2024-12', '2025-01', '2026-11'].map(hasDataUpTo);
    r.rate = ['1,08', '1.2', '5', 'abc', '0,5x', ' 1,1 '].map(v => { const x = parseFloat(v.replace(',', '.')); return [v, x > 0.3 && x < 3 ? x : null]; });
    return r;
  })();
  // ---- Φάση 5: σύνοψη μήνα (PDF) και Excel ----
  out.p5 = (() => {
    const r = { report: {} }; const toast0 = toast; toast = () => {};
    for (const [y, m] of [[Y, 12], [Y, 11], [Y, 1], [Y - 1, 6], [Y - 1, 12]]) {
      const s = ymOf(y, m);
      const inc = txIn(y, m, { type: 'income' }), exp = txIn(y, m, { type: 'expense' });
      const a = yearAgg(y);
      const cI = rptCatList(inc), cE = rptCatList(exp), rent = rptRentRows(s), todo = rptTodoItems(y, m);
      r.report[s] = { tI: sum(inc), tE: sum(exp), yI: round2(a.mInc.slice(0, m).reduce((x, z) => x + z, 0)), yE: round2(a.mExp.slice(0, m).reduce((x, z) => x + z, 0)),
        extra: round2(exp.filter(t => (catById(t.categoryId) || {}).extra).reduce((x, t) => x + t.amount, 0)), cI, cE,
        rent: rent.map(x => ({ name: x.t.name, property: x.t.property || '', share: shareOf(x.t), due: x.st.due, paid: x.st.paid, bal: x.bal, state: x.state, bad: x.bad })),
        todo: todo.map(x => ({ sort: String(x.sort), text: x.text, when: x.when || '', amt: x.amt || 0, late: !!x.late })),
        L: rptLayout(Math.max(cI.length, cE.length, 1), rent.length, todo.length) };
    }
    r.layouts = [[3, 2, 1], [20, 10, 30], [40, 5, 2], [5, 30, 40], [1, 0, 0], [15, 0, 25], [12, 6, 9]].map(([a, b, c]) => [a, b, c, rptLayout(a, b, c)]);
    r.books = {};
    for (const [y, f] of [[Y, 'home'], [Y, 'rent'], [Y - 1, 'list'], [Y, 'tax'], [Y, 'cars']]) r.books[y + '/' + f] = buildSummaryBook(y, f);
    exportTxXlsx(DB.transactions.slice().sort((a, b) => a.date.localeCompare(b.date)), 'Όλες οι κινήσεις', 'x.xlsx'); r.txBook = window.__lastBook;
    exportTxXlsx(txIn(Y, 11), 'Κινήσεις Νοέμβριος ' + Y, 'x.xlsx'); r.txBook2 = window.__lastBook;
    saveText = (text, name, kind) => { r.csv = { text, name, kind }; };
    exportYear(Y); toast = toast0;
    return r;
  })();
  // Σενάριο: ίδιες ενέργειες με τα παράθυρα του παλιού, και η κατάσταση που μένει
  renderDlg = () => {}; render = () => {}; persist = () => {}; toast = () => {}; confirmBox = () => true; alertBox = () => {};
  const S = o => { dlg = { error: "", ...o }; saveDlg(); const e = dlg ? dlg.error : ""; dlg = null; return e || ""; };
  const E = (fn) => { openTenantDialog(fn); return dlg; };
  const errs = [];
  errs.push(S({ kind: "tenant", id: null, name: "", property: "", rentStr: "", shareStr: "100", start: "2026-12", openingStr: "", dueDay: 1, note: "", end: "", leaseEnd: "", adjust: "" }));
  errs.push(S({ kind: "tenant", id: null, name: "Νέος Ε", property: "Αποθήκη", rentStr: "350", shareStr: "100", start: "2026-10", openingStr: "50", dueDay: 3, note: "σημ", end: "", leaseEnd: "2027-09-30", adjust: "" }));
  { const d = E(tenantById("ten_a")); out.p3.tenantDraft = { ...d }; d.rentStr = "550"; d.shareStr = "50"; saveDlg(); errs.push(dlg ? dlg.error : ""); dlg = null; }
  { const d = E(tenantById("ten_b")); d.start = "2026-02"; saveDlg(); errs.push(dlg ? dlg.error : ""); dlg = null; }
  errs.push(S({ kind: "leave", id: "ten_a", end: "2025-01" }));
  errs.push(S({ kind: "leave", id: "ten_b", end: "2026-11" }));
  errs.push(S({ kind: "tax", id: null, name: "", person: "", count: "1", amountStr: "", from: "2026-12", year: Y }));
  errs.push(S({ kind: "tax", id: null, name: "Φόρος εισοδήματος 2027", person: "Μητέρα", count: "3", amountStr: "100,50", from: "2026-07", year: Y }));
  errs.push(S({ kind: "taxpay", tid: "tx1", k: 4, amountStr: "120,50", date: "2026-12-10", addExpense: true, accountId: "a1" }));
  errs.push(S({ kind: "taxpay", tid: "tx1", k: 5, amountStr: "121", date: "2026-12-11", addExpense: false, accountId: "" }));
  actions["tax-unpay"]({ dataset: { id: "tx1", k: "4" } });
  actions["tax-pay-overdue"]();
  errs.push(S({ kind: "tax", id: "tx2", name: "Φόρος εισοδ. 2026", person: "Πατέρας", year: Y }));
  errs.push(S({ kind: "person", id: null, name: "", note: "" }));
  errs.push(S({ kind: "person", id: null, name: "Φίλος Ζ", note: "δανεικά" }));
  errs.push(S({ kind: "pentry", pid: "p1", eid: null, dir: "out", amountStr: "80", text: "ΔΕΗ", date: "2026-12-01" }));
  errs.push(S({ kind: "pentry", pid: "p1", eid: "e2", dir: "in", amountStr: "175", text: "μας έστειλαν", date: "2026-03-11" }));
  errs.push(S({ kind: "pentry", pid: "p1", eid: null, dir: "in", amountStr: "0", text: "", date: "2026-12-01" }));
  errs.push(S({ kind: "km", cid: "c1", kmStr: "59.000", date: "2026-12-12" }));
  errs.push(S({ kind: "service", cid: "c1", sid: null, work: "Τακάκια", date: "2026-12-12", kmStr: "59000", nextStr: "", amountStr: "90", addExpense: true }));
  errs.push(S({ kind: "service", cid: "c1", sid: null, work: "Λάδια και φίλτρα", date: "2026-12-05", kmStr: "58800", nextStr: "73800", amountStr: "", addExpense: true }));
  errs.push(S({ kind: "service", cid: "c1", sid: "s1", work: "Λάδια", date: "2026-01-05", kmStr: "50000", nextStr: "49000" }));
  errs.push(S({ kind: "service", cid: "c1", sid: null, work: "", date: "2026-12-05", kmStr: "", nextStr: "", amountStr: "", addExpense: true }));
  errs.push(S({ kind: "car", id: null, photo: "", name: "", brand: "Toyota", model: "Yaris", plate: "xyz 999", year: "2020", color: "white", type: "🚙", fuel: "x_fuel", kteo: "", sold: false, kmStr: "12.345" }));
  errs.push(S({ kind: "car", id: "c2", photo: "", name: "Παλιό αυτοκίνητο", brand: "Fiat", model: "", plate: "", year: "", color: "red", type: "🚙", fuel: "", kteo: "", sold: false }));
  errs.push(S({ kind: "car", id: "c1", photo: "", name: "Αυτοκίνητο Α", brand: "Kia", model: "Ceed", plate: "ΑΒΓ 1234", year: "2019", color: "blue", type: "🚗", fuel: "x_fuel", kteo: "2027-01-10", sold: true }));
  errs.push(S({ kind: "car", id: null, photo: "", name: "", brand: "", model: "", plate: "", year: "", color: "", type: "🚗", fuel: "", kteo: "", sold: false, kmStr: "" }));
  errs.push(S({ kind: "water", hoursStr: "2,5", date: "2026-12-12" }));
  errs.push(S({ kind: "water", hoursStr: "0", date: "2026-12-12" }));
  errs.push(S({ kind: "fieldpay", year: 2026, amountStr: "60", date: "2026-12-12", addExpense: true, accountId: "a3" }));
  errs.push(S({ kind: "pset", name: "ΔΕΗ ισογείου", totStr: "180", m2Str: "70", meteredTenantId: "ten_b", restTenantId: "ten_a", restName: "Διαμέρισμα", gStr: "50", lastStr: "1000" }));
  errs.push(S({ kind: "pset", name: "ΔΕΗ", totStr: "50", m2Str: "70", meteredTenantId: "", restTenantId: "", restName: "", gStr: "0", lastStr: "" }));
  errs.push(S({ kind: "pbill", id: null, from: "2026-02-02", to: "2026-04-01", kwhStr: "400", energyStr: "120,40", feesStr: "55", r0Str: "1000", r1Str: "1130" }));
  errs.push(S({ kind: "pbill", id: "b1", from: "2026-01-01", to: "2026-02-01", kwhStr: "300", energyStr: "95", feesStr: "60", r0Str: "900", r1Str: "1000" }));
  errs.push(S({ kind: "pbill", id: null, from: "2026-04-02", to: "2026-06-01", kwhStr: "1", energyStr: "1", feesStr: "1", r0Str: "1130", r1Str: "1000" }));
  actions["pb-paid"]({ dataset: { id: "b1", p: "metered" } });
  dlg = { kind: "tenant", id: "ten_c" }; actions["tenant-delete"](); dlg = null;
  out.p3.errs = errs;
  out.p3.after = { tenants: DB.tenants, taxes: DB.taxes, people: DB.people, cars: DB.cars, field: DB.field, powers: DB.powers, transactions: DB.transactions, categories: DB.categories, taxCategoryId: DB.settings.taxCategoryId || "", rentCategoryId: DB.settings.rentCategoryId || "" };
  out.p3.ids0 = __ids0;

  // ---- Φάση 4: σενάριο σε καθαρά δεδομένα ----
  DB = normalize(JSON.parse(fixtureJson)); generateRecurring();
  { const e4 = [];
    let __vals = {};
    document.querySelector = sel => { const id = String(sel).replace(/^#/, ''); return id in __vals ? { value: __vals[id], checked: __vals[id] } : null; };
    const D = (o, vals) => { __vals = vals || {}; dlg = { error: "", ...o }; saveDlg(); const e = dlg && dlg.error ? dlg.error : ""; dlg = null; __vals = {}; return e; };
    e4.push(D({ kind: "bal", id: "a1", back: false, amountStr: "xx", date: "2026-12-10" }));
    e4.push(D({ kind: "bal", id: "a1", back: false, amountStr: "6.350,25", date: "2026-12-10" }));
    e4.push(D({ kind: "bal", id: "a1", back: false, amountStr: "6400", date: "2026-11-01" }));
    e4.push(D({ kind: "bal", id: "a3", back: false, amountStr: "250", date: "2026-13-01" }));
    e4.push(D({ kind: "acc", id: null, bank: "", name: "", owner: "", currency: "EUR", kind2: "current", amountStr: "", archived: false, maturity: "" }));
    e4.push(D({ kind: "acc", id: null, bank: "Τράπεζα Δ", name: "Μισθοδοσία", owner: "Μητέρα", currency: "EUR", kind2: "current", amountStr: "1500,50", archived: false, maturity: "" }));
    e4.push(D({ kind: "acc", id: null, bank: "Τράπεζα Δ", name: "Κουμπαράς", owner: "", currency: "EUR", kind2: "deposit", amountStr: "", archived: false, maturity: "2027-03-01" }));
    e4.push(D({ kind: "acc", id: null, bank: "", name: "Χ", owner: "", currency: "USD", kind2: "stocks", amountStr: "abc", archived: false, maturity: "" }));
    e4.push(D({ kind: "acc", id: "a2", bank: "Τράπεζα Β", name: "Προθεσμιακή $", owner: "Μητέρα", currency: "USD", kind2: "funds", archived: false, maturity: "2027-01-01" }));
    e4.push(D({ kind: "accmove", id: "a1", k: "in", amountStr: "0", date: "2026-12-05", text: "", to: "" }));
    e4.push(D({ kind: "accmove", id: "a1", k: "in", amountStr: "200", date: "2026-12-05", text: "κατάθεση μετρητών", to: "" }));
    e4.push(D({ kind: "accmove", id: "a1", k: "out", amountStr: "50+20", date: "2026-12-06", text: "", to: "" }));
    e4.push(D({ kind: "accmove", id: "a1", k: "transfer", amountStr: "100", date: "2026-12-07", text: "", to: "" }));
    e4.push(D({ kind: "accmove", id: "a1", k: "transfer", amountStr: "100", date: "2026-12-07", text: "ATM", to: "a3" }));
    e4.push(D({ kind: "accmove", id: "a1", k: "transfer", amountStr: "30", date: "2026-12-08", text: "", to: "a3" }));
    e4.push(D({ kind: "accmove", id: "a3", k: "out", amountStr: "15", date: "bad", text: "", to: "" }));
    { const a = accById("a1"); const m = a.moves.find(x => x.amount === -30); actions["acc-move-del"]({ dataset: { id: "a1", m: m.id } }); }
    { const a = accById("a1"); const m = a.moves.find(x => x.amount === -70); actions["acc-move-del"]({ dataset: { id: "a1", m: m.id } }); }
    dlg = { kind: "acc", id: "a1" }; actions["acc-hist-del"]({ dataset: { i: "0" } }); dlg = null;
    actions["acc-cash-new"](); dlg = null;
    e4.push(D({ kind: "acc", id: null, bank: "Τράπεζα Ε", name: "Άδειος", owner: "", currency: "EUR", kind2: "current", amountStr: "0", archived: false, maturity: "" }));
    actions["acc-close-zero"]();
    e4.push(D({ kind: "pol", id: null, pk: "home", every: 12 }, { "d-polname": "", "d-polwhat": "", "d-polco": "", "d-polnum": "", "d-amount": "", "d-polnext": "", "d-polcat": "" }));
    e4.push(D({ kind: "pol", id: null, pk: "home", every: 12 }, { "d-polname": "Ασφάλεια σπιτιού", "d-polwhat": "Σπίτι", "d-polco": "", "d-polnum": "", "d-amount": "abc", "d-polnext": "", "d-polcat": "" }));
    e4.push(D({ kind: "pol", id: null, pk: "home", every: 6 }, { "d-polname": "Ασφάλεια σπιτιού", "d-polwhat": "Σπίτι", "d-polco": "Εταιρεία", "d-polnum": "77", "d-amount": "180,40", "d-polnext": "2027-01-31", "d-polcat": "" }));
    e4.push(D({ kind: "pol", id: null, pk: "fee", every: 12 }, { "d-polname": "Τέλη κυκλοφορίας", "d-polwhat": "", "d-polco": "", "d-polnum": "", "d-amount": "", "d-polnext": "", "d-polcat": "x_car" }));
    e4.push(D({ kind: "pol", id: "pl1", pk: "car", every: 12 }, { "d-polname": "Ασφάλεια αυτοκινήτου", "d-polwhat": "Αυτοκίνητο Α", "d-polco": "Άλλη", "d-polnum": "123", "d-amount": "310", "d-polnext": "2027-01-01", "d-polcat": "x_ins" }));
    e4.push(D({ kind: "polpay", pid: "pl1" }, { "d-amount": "", "d-date": "2026-12-12", "d-addexp": true }));
    e4.push(D({ kind: "polpay", pid: "pl1" }, { "d-amount": "315", "d-date": "2026-12-12", "d-addexp": true }));
    { const p = DB.policies.find(x => x.name === "Ασφάλεια σπιτιού"); e4.push(D({ kind: "polpay", pid: p.id }, { "d-amount": "180,40", "d-date": "2026-12-11", "d-addexp": true })); e4.push(D({ kind: "polpay", pid: p.id }, { "d-amount": "180,40", "d-date": "2026-12-11", "d-addexp": false })); }
    { const p = DB.policies.find(x => x.name === "Τέλη κυκλοφορίας"); dlg = { kind: "pol", id: p.id }; actions["pol-delete"](); dlg = null; }
    actions["budget-suggest"]();
    out.p4.errs = e4;
    out.p4.after = { accounts: DB.accounts, policies: DB.policies, transactions: DB.transactions, categories: DB.categories };
  }
  out.parse = ['45,50', '1.234,56', '50+39+12,5', '12*3', '(2+3)*4', '-5', 'abc', '', '7/2', '1,005'].map(s => [s, parseAmount(s)]);
  return out;
};`;

vm.runInContext(src, ctx, { filename: 'old-homeflow.js' });
const out = ctx.__run(JSON.stringify(fixture));
// Φάση 5: τα αρχεία μέσα στο .xlsx του παλιού (με τον ίδιο κώδικα xlsx.js), χωρίς το docProps/core.xml που έχει ώρα
{
  const xsrc = fs.readFileSync(path.join(OLD, 'xlsx.js'), 'utf8').replace(/^'use strict';/m, '');
  const X = new Function('require', 'module', xsrc + '\n;return { buildXlsx };')(require, { exports: {} });
  const zlib = require('zlib');
  const unzip = buf => {
    const files = {};
    let o = 0;
    while (buf.readUInt32LE(o) === 0x04034b50) {
      const comp = buf.readUInt32LE(o + 18), nl = buf.readUInt16LE(o + 26), xl = buf.readUInt16LE(o + 28);
      const name = buf.toString('utf8', o + 30, o + 30 + nl);
      const data = buf.subarray(o + 30 + nl + xl, o + 30 + nl + xl + comp);
      if (name !== 'docProps/core.xml') files[name] = zlib.inflateRawSync(data).toString('utf8');
      o += 30 + nl + xl + comp;
    }
    return files;
  };
  out.p5.xlsx = {};
  for (const [k, book] of [...Object.entries(out.p5.books), ['tx', out.p5.txBook]]) out.p5.xlsx[k] = unzip(X.buildXlsx(JSON.parse(JSON.stringify(book))));
}
const dir = path.join(ROOT, 'test', 'parity');
fs.mkdirSync(dir, { recursive: true });
fs.writeFileSync(path.join(dir, 'fixture.json'), JSON.stringify(fixture, null, 1));
fs.writeFileSync(path.join(dir, 'expected.json'), JSON.stringify(out, null, 1));
console.log(`ok: ${out.reminders.length} υπενθυμίσεις, ${out.added} πάγια, ${Object.keys(out.months).length} μήνες`);
