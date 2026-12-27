import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:repair_workshop/app_state.dart';
import 'package:repair_workshop/db.dart';
import 'package:repair_workshop/models.dart';
import 'package:repair_workshop/receipt.dart';
import 'package:repair_workshop/reports_data.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Every report runs its SQL against a real SQLite file with a little data.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final now = DateTime.now();
  final from = DateTime(now.year, now.month);
  final to = DateTime(now.year, now.month + 1);

  setUpAll(() async {
    await initializeDateFormatting();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final f = File(await Db.path());
    if (f.existsSync()) f.deleteSync();
    await app.set('lang', 'en');

    await Db.saveProduct(Product(name: 'Battery replacement', category: 'Phone repairs', kind: 'labour', price: 150));
    await Db.saveProduct(Product(name: 'Galaxy S22 battery', kind: 'part', price: 10, cost: 6, stock: 2, lowStock: 5, trackStock: true));
    final ali = await Db.saveParty(Party(kind: 'C', name: 'Ali', phone: '0500000000'));
    final supplier = await Db.saveParty(Party(kind: 'S', name: 'Gulf Mobile Parts'));
    final staff = await Db.saveStaff(Staff(name: 'Sara', role: 'tech', commission: 10, salary: 3000));
    final car = await Db.saveGadget(Gadget(partyId: ali, serial: '490154203237518', brand: 'Samsung', model: 'Galaxy S22'));
    final day = DateTime(now.year, now.month, 1, 10);
    final job = Job(
      date: day,
      partyId: ali,
      gadgetId: car,
      techId: staff,
      promisedAt: day.add(const Duration(days: 2)),
      items: [JobItem(name: 'Battery replacement', kind: 'labour', qty: 2, price: 30, staffId: staff, commissionPct: 10)],
    );
    final jobId = await Db.saveJob(job);
    // Tax inclusive at 15 %: 115 total of which 15 tax; Ali pays 100 and owes 15.
    await Db.saveSale(Sale(
      date: day,
      partyId: ali,
      staffId: staff,
      subtotal: 115,
      tax: 15,
      total: 115,
      paid: 100,
      method: 'card',
      jobId: jobId,
      gadgetId: car,
      items: [
        SaleItem(productId: 1, name: 'Battery replacement', qty: 10, price: 6, cost: 0, kind: 'labour', staffId: staff, commissionPct: 10),
        SaleItem(productId: 1, name: 'Battery replacement', qty: 3, price: 12, cost: 0, kind: 'labour'),
        SaleItem(productId: 2, name: 'Galaxy S22 battery', qty: 1, price: 14, cost: 6, kind: 'part', warrantyDays: 6),
        SaleItem(name: 'Pickup and delivery', qty: 1, price: 5, cost: 0, kind: 'other'),
      ],
    ));
    await Db.setJobStatus(jobId, 'ready');
    final voided = await Db.saveSale(Sale(date: day, subtotal: 10, total: 10, paid: 10, items: [
      SaleItem(productId: 2, name: 'Galaxy S22 battery', qty: 1, price: 10, cost: 6, kind: 'part'),
    ]));
    await Db.voidSale(voided);
    await Db.topUp(ali, 50, 10);
    await Db.saveAppointment(Appointment(start: day, name: 'Ali', kind: 'service', status: 'done', staffId: staff));
    await Db.saveExpense(Expense(date: day, category: 'Rent', amount: 50, note: 'Workshop'));
    await Db.savePurchase(
        Purchase(date: day, partyId: supplier, total: 40, paid: 30, items: [PurchaseItem(productId: 2, name: 'Galaxy S22 battery', qty: 1, cost: 4)]),
        updateCost: false);
  });

  Map<String, String> rows(List<Section> sections) => {
        for (final s in sections)
          for (final r in s.$2) '${s.$1}/${r.$1}': r.$2,
      };

  test('every report builds, with a PDF', () async {
    for (final kind in ['financial_summary', ...reportKinds]) {
      final s = await reportSections(kind, from, to);
      expect(s, isNotEmpty, reason: kind);
      final pdf = await reportPdf(reportTitle(kind, from, to), s);
      expect(latin1.decode(pdf.sublist(0, 5)), '%PDF-', reason: kind);
    }
  });

  test('sales report leaves out voided invoices', () async {
    final r = rows(await reportSections('sales_report', from, to));
    expect(r['${tr('sales')}/${tr('invoices_count')}'], '1');
    expect(r['${tr('sales')}/${tr('due')}'], contains('15'));
    expect(r.keys, contains('${tr('by_method')}/${tr('card')} (1)'));
    expect(r.keys, contains('${tr('by_customer')}/Ali (1)'));
    expect(r['${tr('voided')}/${tr('invoices_count')}'], '1');
  });

  test('job cards, work, techs and devices', () async {
    final j = rows(await reportSections('jobs_report', from, to));
    expect(j['${tr('jobs_report')}/${tr('jobs_opened')}'], '1');
    expect(j['${tr('jobs_report')}/${tr('job_invoices')}'], contains('1'));
    expect(j.keys.any((k) => k.startsWith('${tr('not_collected')}/#') && k.contains('490154203237518')), isTrue);
    final w = rows(await reportSections('work_report', from, to));
    expect(w.keys.any((k) => k.startsWith('${tr('work_report')}/${tr('kind_labour')} (2)')), isTrue);
    expect(w.keys.any((k) => k.startsWith('${tr('top_parts')}/Galaxy S22 battery')), isTrue);
    final m = rows(await reportSections('techs_report', from, to));
    expect(m.keys.any((k) => k.startsWith('${tr('labour_by_tech')}/Sara')), isTrue);
    expect(m.keys.any((k) => k.startsWith('${tr('jobs_by_tech')}/Sara')), isTrue);
    final v = rows(await reportSections('gadgets_report', from, to));
    expect(v['${tr('gadgets')}/${tr('gadgets_served')}'], '1');
    expect(v.keys.any((k) => k.startsWith('${tr('by_make')}/Samsung')), isTrue);
    expect(v.keys.any((k) => k.startsWith('${tr('top_gadgets')}/') && k.contains('490154203237518')), isTrue);
    final c = rows(await reportSections('clients_report', from, to));
    expect(c['${tr('clients')}/${tr('topups')}'], contains('50'));
    expect(c['${tr('clients')}/${tr('bonus_given')}'], contains('10'));
  });

  test('tax, balances, expenses, purchases and stock', () async {
    final tax = rows(await reportSections('tax_report', from, to));
    expect(tax.values, contains(contains('15')));
    // Ali owed 15 and then prepaid 60: no longer a receivable.
    final recv = rows(await reportSections('receivables', from, to));
    expect(recv.keys.any((k) => k.contains('Ali')), isFalse);
    final pay = rows(await reportSections('payables', from, to));
    expect(pay.keys.any((k) => k.contains('Gulf Mobile Parts')), isTrue);
    final exp = rows(await reportSections('expense_report', from, to));
    expect(exp.keys.any((k) => k.contains('/Rent (1)')), isTrue);
    final pur = rows(await reportSections('purchase_report', from, to));
    expect(pur.keys.any((k) => k.contains('Gulf Mobile Parts (1)')), isTrue);
    final inv = rows(await reportSections('inventory_report', from, to));
    expect(inv.keys.any((k) => k.endsWith('/Galaxy S22 battery')), isTrue, reason: 'low stock');
  });
}
