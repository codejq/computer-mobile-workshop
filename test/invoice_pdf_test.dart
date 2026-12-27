import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:repair_workshop/app_state.dart';
import 'package:repair_workshop/db.dart';
import 'package:repair_workshop/escpos.dart';
import 'package:repair_workshop/models.dart';
import 'package:repair_workshop/receipt.dart';
import 'package:repair_workshop/workshop.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // In the app, Flutter's localizations load the date formats.
  setUpAll(() async {
    await initializeDateFormatting();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    Db.overridePath = '${Directory.systemTemp.createTempSync('pdf').path}/pdf.db';
  });

  // No customer id: the PDF is built without touching the database.
  Sale sale(int lines) => Sale(
        id: 42,
        date: DateTime(2026, 12, 7, 10, 30),
        partyName: 'Huda Al-Harbi',
        partyPhone: '0551234567',
        subtotal: 100,
        discount: 5,
        tax: 14.25,
        total: 109.25,
        paid: 50,
        method: 'cash',
        note: 'Back up the photos before the next visit',
        jobId: 7,
        serial: '356938035643809',
        gadgetTitle: 'Apple iPhone 13 128 GB',
        items: [
          for (var i = 0; i < lines; i++)
            SaleItem(
                name: 'Item ${i + 1} — شاشة',
                qty: 2,
                price: 10,
                cost: 0,
                kind: i.isEven ? 'part' : 'labour',
                note: i.isEven ? 'SCR-IP13' : null,
                warrantyDays: i.isEven ? 90 : 0),
          SaleItem(name: 'Pickup and delivery', qty: 1, price: 5, cost: 0, kind: 'other'),
        ],
      );

  Job job() => Job(
        id: 7,
        date: DateTime(2026, 12, 7, 9),
        partyName: 'Huda Al-Harbi',
        serial: '356938035643809',
        gadgetTitle: 'Apple iPhone 13 128 GB',
        gadgetType: 'phone',
        shelf: 'B3',
        accessories: ['case', 'sim'],
        battery: 81,
        trackCode: 'K7M2Q9XA',
        urgent: true,
        promisedAt: DateTime(2026, 12, 7, 17),
        complaint: 'Broken screen',
        inspection: {'display': 'fault', 'touch': 'fault', 'battery': 'ok'},
        items: [
          JobItem(name: 'iPhone 13 screen (OLED)', kind: 'part', qty: 1, price: 650, warrantyDays: 90),
          JobItem(name: 'Screen replacement (labour)', kind: 'labour', qty: 1, price: 80),
          JobItem(name: 'Tempered glass', kind: 'labour', qty: 1, price: 25, approved: false),
        ],
      );

  bool isPdf(List<int> b) => latin1.decode(b.sublist(0, 5)) == '%PDF-';

  // The receipt paper is unset in tests, so this is the 80 mm roll.
  test('A4 invoice, the receipt, the intake receipt and the device label all build', () async {
    expect(isPdf(await invoiceA4Pdf(sale(3))), isTrue);
    expect(isPdf(await receiptPdf(sale(3))), isTrue);
    expect(isPdf(await receiptPdf(sale(3), copies: 2)), isTrue);
    expect(isPdf(await deviceLabelPdf(job())), isTrue);
    expect(isPdf(await intakeReceiptPdf(job(), track: 'http://192.168.1.10:8787/t/K7M2Q9XA')), isTrue);
  });

  test('labels and the 58 mm roll build too', () async {
    await app.set('tag_paper', 'label');
    expect(isPdf(await deviceLabelPdf(job())), isTrue);
    await app.set('paper', '58');
    expect(isPdf(await receiptPdf(sale(2))), isTrue);
    await app.set('paper', '80');
    await app.set('tag_paper', 'roll');
  });

  test('a line reads item, part number and warranty', () {
    final t = itemText(
        SaleItem(name: 'iPhone 12 battery', qty: 1, price: 180, cost: 0, kind: 'part', note: 'BAT-IP12', warrantyDays: 180));
    expect(t, contains('iPhone 12 battery'));
    expect(t, contains('BAT-IP12'));
    expect(t, contains(warrantyText(180)));
    expect(itemText(SaleItem(name: 'Diagnosis', qty: 1, price: 100, cost: 0)), 'Diagnosis');
    expect(jobCode(42), 'JOB42');
    expect(invoiceCode(42), 'INV42');
  });

  // 120 lines need several pages: MultiPage throws if a row cannot be placed.
  test('A long A4 invoice builds', () async {
    final many = await invoiceA4Pdf(sale(120));
    expect(isPdf(many), isTrue);
    expect(many.length, greaterThan((await invoiceA4Pdf(sale(3))).length));
  });

  test('ESC/POS raster: black pixels become bits, in bands', () {
    // A 16 x 2 image: the first pixel black, the rest white.
    final rgba = List<int>.filled(16 * 2 * 4, 255);
    rgba[0] = rgba[1] = rgba[2] = 0;
    final out = EscPos.raster(Uint8List.fromList(rgba), 16, 2, 16);
    expect(out.sublist(0, 4), [0x1D, 0x76, 0x30, 0x00]);
    expect(out[4], 2, reason: '2 bytes a row');
    expect(out[6], 2, reason: '2 rows');
    expect(out[8], 0x80, reason: 'first pixel black');
    expect(out.sublist(9).every((b) => b == 0), isTrue);
  });
}

