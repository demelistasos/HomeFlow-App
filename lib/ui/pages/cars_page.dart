// HomeFlow · Σελίδα «Αυτοκίνητα» (cars.js)
import 'package:flutter/material.dart';
import '../exports.dart';
import '../attach.dart';

import '../../app/state.dart';
import '../../core/format.dart';
import '../../data/db.dart';
import '../../data/model.dart';
import '../../data/phase3.dart';
import '../forms.dart';
import '../forms3.dart';
import '../theme.dart';
import '../widgets.dart';

class CarsPage extends StatelessWidget {
  const CarsPage({super.key, required this.app});
  final AppState app;

  CarBadge _badge(J c, {double size = 48}) => CarBadge(photo: strOf(c['photo']), type: strOf(c['type']), color: strOf(c['color']), size: size);

  Widget _plate(BuildContext context, J c) => !truthy(c['plate'])
      ? const SizedBox.shrink()
      : Container(
          margin: const EdgeInsets.only(left: 8),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(6), border: Border.all(color: const Color(0xFF1D2023), width: 1.5)),
          child: Text(strOf(c['plate']), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Color(0xFF1D2023), letterSpacing: 1)),
        );

  @override
  Widget build(BuildContext context) {
    final c = context.hf;
    final db = app.db!;
    final car = db.carById(app.carId);
    if (car != null) return _car(context, db, car);
    final active = db.cars.where((x) => !truthy(x['sold'])).toList(), sold = db.cars.where((x) => truthy(x['sold'])).toList();
    return ListView(padding: const EdgeInsets.fromLTRB(20, 18, 20, 100), children: [
      pageHead(context, const GText('Αυτοκίνητα'), [smallBtn(context, '+ Νέο αυτοκίνητο', () => openCarForm(context, app), primary: true), smallBtn(context, '📊 Excel', () => exportSummary(app))]),
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Text('Καταχωρείτε τα χιλιόμετρα περίπου μία φορά τον μήνα και κάθε σέρβις μαζί με το επόμενο. Όταν πλησιάζει, εμφανίζεται υπενθύμιση στον «Μήνα».', style: TextStyle(color: c.ink3)),
      ),
      if (active.isEmpty) const Panel(child: EmptyNote('Δεν υπάρχουν ακόμα αυτοκίνητα.')) else cardGrid([for (final x in active) _card(context, db, x)]),
      if (sold.isNotEmpty) ...[
        const Padding(padding: EdgeInsets.only(top: 18, bottom: 10), child: Text('Παλιά', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800))),
        cardGrid([for (final x in sold) _card(context, db, x)]),
      ],
    ]);
  }

  Widget _card(BuildContext context, Db db, J car) {
    final c = context.hf;
    final year = now.year;
    final cur = db.carKm(car), st = db.carServiceInfo(car);
    final ykm = db.carYearKm(car, year);
    final fuel = db.isLocked(car) ? 0.0 : db.carFuel(car, year);
    final per = ykm != 0 ? fuel / ykm : 0;
    final sub = db.carSub(car);
    final (stTxt, stCol) = st == null
        ? ('Δεν έχει οριστεί επόμενο σέρβις', c.ink3)
        : st.left < 0
            ? ('Εκπρόθεσμο σέρβις (προβλεπόταν στα ${int0(st.next)} km)', c.exp)
            : st.left < 1500 ? ('Σέρβις σύντομα: σε ${int0(st.left)} km', c.warn) : ('Επόμενο σέρβις σε ${int0(st.left)} km', c.inc);
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _badge(car),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [NameText(strOf(car['name'])), _plate(context, car)]),
              if (sub.isNotEmpty) Text(sub, style: TextStyle(color: c.ink3)),
              Text('${cur != null ? '${int0(numOf(cur['km']))} km (${shortDate(strOf(cur['date']))})' : 'Χωρίς χιλιόμετρα'}${truthy(car['sold']) ? ' · πουλήθηκε' : ''}', style: TextStyle(color: c.ink2)),
            ]),
          ),
        ]),
        const SizedBox(height: 10),
        Text(stTxt, style: TextStyle(color: stCol, fontWeight: FontWeight.w700, fontSize: 16.5)),
        const SizedBox(height: 4),
        Text('$year: ${int0(ykm)} km${fuel != 0 ? ' · καύσιμα ${eur(fuel)}${per != 0 ? ' · ${numFmt(per)} €/km' : ''}' : ''}${truthy(car['kteo']) ? ' · ΚΤΕΟ ${shortDate(strOf(car['kteo']))}' : ''}',
            style: TextStyle(color: c.ink3, fontSize: 14.5)),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          smallBtn(context, '📍 Χιλιόμετρα', () => openKm(context, app, car), primary: true),
          smallBtn(context, '🔧 Σέρβις', () => openService(context, app, car)),
          smallBtn(context, '📒 Καρτέλα', () => app.openCar(strOf(car['id']))),
        ]),
      ]),
    );
  }

  Widget _car(BuildContext context, Db db, J car) {
    final c = context.hf;
    final sv = listOf(car['services'])..sort((a, b) => strOf(b['date']).compareTo(strOf(a['date'])));
    final log = listOf(car['km'])..sort((a, b) => strOf(b['date']).compareTo(strOf(a['date'])));
    final nAtt = listOf(car['attachments']).length;
    final items = [
      TabItem('service', 'Σέρβις και επισκευές', icon: '🔧', count: sv.length),
      TabItem('km', 'Χιλιόμετρα', icon: '📍', count: log.length),
      if (!db.isLocked(car)) TabItem('docs', 'Έγγραφα', icon: '📎', count: nAtt),
    ];
    final tab = items.any((i) => i.k == app.tabs['car']) ? app.tabs['car']! : 'service';
    final sub = db.carSub(car);
    return ListView(padding: const EdgeInsets.fromLTRB(20, 18, 20, 100), children: [
      pageHead(
        context,
        Row(mainAxisSize: MainAxisSize.min, children: [
          IconButton(tooltip: 'Όλα', onPressed: () => app.openCar(null), icon: const Icon(Icons.arrow_back_rounded)),
          _badge(car, size: 56),
          const SizedBox(width: 10),
          Flexible(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [Text(strOf(car['name'])), _plate(context, car)]),
              if (sub.isNotEmpty) Text(sub, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: c.ink3)),
            ]),
          ),
        ]),
        [
          smallBtn(context, '📍 Χιλιόμετρα', () => openKm(context, app, car), primary: true),
          smallBtn(context, '🔧 Σέρβις', () => openService(context, app, car)),
          if (!db.isLocked(car)) smallBtn(context, '✎', () => openCarForm(context, app, car)),
        ],
      ),
      HfTabs(items: items, current: tab, onSelect: (k) => app.setTab('car', k)),
      if (tab == 'docs')
        Panel(title: '📎 Έγγραφα · άδεια, ασφαλιστήριο, ΚΤΕΟ, αποδείξεις', child: AttBlock.of(app, car))
      else if (tab == 'km')
        Panel(
          title: '📍 Χιλιόμετρα',
          child: log.isEmpty
              ? const EmptyNote('Δεν υπάρχουν καταχωρημένα χιλιόμετρα.')
              : HfTable(
                  headers: const ['Ημερομηνία', 'Χλμ', '', ''],
                  right: const {1, 2, 3},
                  rows: [
                    for (var i = 0; i < log.length; i++)
                      [
                        Text(shortDate(strOf(log[i]['date']))),
                        Text(int0(numOf(log[i]['km'])), style: const TextStyle(fontWeight: FontWeight.w800)),
                        Text(i + 1 < log.length ? '+${int0(numOf(log[i]['km']) - numOf(log[i + 1]['km']))}' : '', style: TextStyle(color: c.ink3)),
                        if (db.isLocked(log[i])) const SizedBox() else IconButton(
                          tooltip: 'Διαγραφή',
                          onPressed: () async {
                            if (!await confirmBox(context, 'Να διαγραφεί αυτή η μέτρηση;', ok: 'Διαγραφή', danger: true)) return;
                            db.deleteKm(car, strOf(log[i]['date']));
                            app.changed();
                          },
                          icon: const Icon(Icons.delete_outline_rounded),
                        ),
                      ],
                  ],
                ),
        )
      else
        Panel(
          title: '🔧 Σέρβις και επισκευές',
          child: sv.isEmpty
              ? const EmptyNote('Δεν υπάρχουν ακόμα σέρβις.')
              : HfTable(
                  minWidth: 560,
                  headers: const ['Ημερομηνία', 'Χλμ', 'Εργασίες', 'Επόμενο'],
                  right: const {1, 3},
                  onTap: (i) => openService(context, app, car, sv[i]),
                  rows: [
                    for (final s in sv)
                      [
                        Text(shortDate(strOf(s['date']))),
                        Text(truthy(s['km']) ? int0(numOf(s['km'])) : ''),
                        Text.rich(TextSpan(children: [TextSpan(text: strOf(s['work'])), if (truthy(s['cost'])) TextSpan(text: ' (${eur(numOf(s['cost']))})', style: TextStyle(color: c.ink3))])),
                        Text(truthy(s['nextKm']) ? int0(numOf(s['nextKm'])) : ''),
                      ],
                  ],
                ),
        ),
    ]);
  }
}
