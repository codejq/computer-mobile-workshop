import 'dart:convert';
import 'dart:math';

double _d(Object? v) => (v as num?)?.toDouble() ?? 0;
int _i(Object? v) => (v as num?)?.toInt() ?? 0;
DateTime? _dt(Object? v) => v == null || (v as String).isEmpty ? null : DateTime.tryParse(v);
String? _s(String? v) => (v ?? '').trim().isEmpty ? null : v!.trim();
List<String> _list(Object? v) =>
    [for (final x in ((v as String?) ?? '').split(',')) if (x.trim().isNotEmpty) x.trim()];

/// What a line on the price list or a job card is: a spare part (a screen,
/// a battery, a charging port, kept in stock), labour (a repair or service
/// the workshop does, priced by the job or by the hour), a device for sale
/// (a phone, a laptop, new or used, each unit with its IMEI or serial), an
/// accessory (a charger, a case, a screen protector) or another charge.
const itemKinds = ['part', 'labour', 'device', 'accessory', 'other'];

/// An item on the price list. Each can carry a warranty in days, printed on
/// the invoice.
class Product {
  int? id;
  String name;

  /// The part number, the shop's own code or the barcode on the box.
  String? barcode;
  String? category;

  /// part, labour, device, accessory or other.
  String kind;
  String? brand;
  double price;
  double cost;
  double stock;
  String? unit;
  double lowStock;
  bool trackStock;

  /// Standard time of a repair, in hours (0 = priced by the job).
  double hours;

  /// Warranty given on this part, repair or device, in days (0 = none).
  int warrantyDays;

  /// The models a part or an accessory fits, e.g. "iPhone 13, iPhone 13 Pro".
  String? compat;

  /// new or used (devices for sale).
  String condition;

  /// Each unit in stock has its own IMEI or serial number (phones, laptops).
  bool serialized;

  Product({
    this.id,
    required this.name,
    this.barcode,
    this.category,
    this.kind = 'part',
    this.brand,
    this.price = 0,
    this.cost = 0,
    this.stock = 0,
    this.unit,
    this.lowStock = 0,
    this.trackStock = false,
    this.hours = 0,
    this.warrantyDays = 0,
    this.compat,
    this.condition = 'new',
    this.serialized = false,
  });

  bool get isLow => trackStock && stock <= lowStock;
  bool get isPart => kind == 'part';
  bool get isLabour => kind == 'labour';
  bool get isDevice => kind == 'device';
  bool get used => condition == 'used';

  factory Product.fromMap(Map<String, Object?> m) => Product(
        id: m['id'] as int?,
        name: m['name'] as String,
        barcode: m['barcode'] as String?,
        category: m['category'] as String?,
        kind: (m['kind'] as String?) ?? 'part',
        brand: m['brand'] as String?,
        price: _d(m['price']),
        cost: _d(m['cost']),
        stock: _d(m['stock']),
        unit: m['unit'] as String?,
        lowStock: _d(m['low_stock']),
        trackStock: (m['track_stock'] as int? ?? 0) == 1,
        hours: _d(m['hours']),
        warrantyDays: _i(m['warranty_days']),
        compat: m['compat'] as String?,
        condition: (m['condition'] as String?) ?? 'new',
        serialized: (m['serialized'] as int? ?? 0) == 1,
      );

  Map<String, Object?> toMap() => {
        'name': name,
        'barcode': (barcode ?? '').isEmpty ? null : barcode,
        'category': (category ?? '').isEmpty ? null : category,
        'kind': kind,
        'brand': _s(brand),
        'price': price,
        'cost': cost,
        'stock': stock,
        'unit': unit,
        'low_stock': lowStock,
        'track_stock': trackStock ? 1 : 0,
        'hours': hours,
        'warranty_days': warrantyDays,
        'compat': _s(compat),
        'condition': condition,
        'serialized': serialized ? 1 : 0,
      };
}

/// A customer (kind 'C') or a supplier ('S').
class Party {
  int? id;
  String kind;
  String name;
  String? phone;
  String? email;

  /// Where to collect and return the device.
  String? address;

  /// Notes, e.g. "call before any extra work".
  String? note;

  /// Positive: the customer owes the shop (we owe a supplier). Negative:
  /// prepaid or trade-in credit the customer can spend on invoices.
  double balance;

  /// Customer number, given automatically.
  String? code;

  /// Commercial registration and VAT numbers, for a business customer
  /// (a company's IT department, a school, a mobile shop sending repairs).
  String? crNo;
  String? vatNo;

  /// Who to deal with at a business.
  String? contact;

  /// A standing discount on every invoice, in percent (0 = none).
  double discountPct;

  /// National ID or iqama number, asked when the shop buys a used device
  /// from this person.
  String? idNo;

  Party({
    this.id,
    required this.kind,
    required this.name,
    this.phone,
    this.email,
    this.address,
    this.note,
    this.balance = 0,
    this.code,
    this.crNo,
    this.vatNo,
    this.contact,
    this.discountPct = 0,
    this.idNo,
  });

  bool get isClient => kind == 'C';
  bool get isBusiness => (crNo ?? '').isNotEmpty || (vatNo ?? '').isNotEmpty;

  /// Prepaid money the customer can spend on invoices.
  double get credit => balance < 0 ? -balance : 0;

  factory Party.fromMap(Map<String, Object?> m) => Party(
        id: m['id'] as int?,
        kind: m['kind'] as String,
        name: m['name'] as String,
        phone: m['phone'] as String?,
        email: m['email'] as String?,
        address: m['address'] as String?,
        note: m['note'] as String?,
        balance: _d(m['balance']),
        code: m['code'] as String?,
        crNo: m['cr_no'] as String?,
        vatNo: m['vat_no'] as String?,
        contact: m['contact'] as String?,
        discountPct: _d(m['discount_pct']),
        idNo: m['id_no'] as String?,
      );

  Map<String, Object?> toMap() => {
        'kind': kind,
        'name': name,
        'phone': phone,
        'email': email,
        'address': address,
        'note': note,
        'balance': balance,
        'code': _s(code),
        'cr_no': _s(crNo),
        'vat_no': _s(vatNo),
        'contact': _s(contact),
        'discount_pct': discountPct,
        'id_no': _s(idNo),
      };
}

/// A customer's device brought in for repair: a phone, a tablet, a laptop,
/// a desktop, a console. Found by its IMEI or serial number.
class Gadget {
  int? id;
  int? partyId;
  String? partyName;
  String? partyPhone;

  /// The IMEI of a phone, or the serial number of anything else.
  String serial;

  /// A phone's second IMEI (dual SIM).
  String? imei2;

  /// phone, tablet, laptop, desktop, watch, console, printer or other.
  String type;
  String? brand;
  String? model;
  String? color;

  /// Storage and memory, e.g. "256 GB" or "16 GB RAM / 512 GB SSD".
  String? storage;

  /// The screen lock (PIN or pattern) the customer gave for testing.
  String? passcode;

  /// When its next maintenance is due, e.g. a laptop's cleaning.
  DateTime? nextServiceDate;
  String? note;

  Gadget({
    this.id,
    this.partyId,
    this.partyName,
    this.partyPhone,
    this.serial = '',
    this.imei2,
    this.type = 'phone',
    this.brand,
    this.model,
    this.color,
    this.storage,
    this.passcode,
    this.nextServiceDate,
    this.note,
  });

  static const types = ['phone', 'tablet', 'laptop', 'desktop', 'watch', 'console', 'printer', 'other'];

  /// "Apple iPhone 13 128 GB".
  String get title => [brand, model, storage].where((x) => (x ?? '').isNotEmpty).join(' ');

  /// "Apple iPhone 13 128 GB · 356938035643809".
  String get label => [title, serial].where((x) => x.isNotEmpty).join(' · ');

  /// Phones, tablets and watches have IMEIs; the rest have serial numbers.
  bool get hasImei => type == 'phone' || type == 'tablet' || type == 'watch';

  /// Its next maintenance is due by [now].
  bool serviceDue([DateTime? now]) => nextServiceDate != null && !nextServiceDate!.isAfter(now ?? DateTime.now());

  /// Serials and IMEIs are compared without spaces, dashes, slashes or case.
  static String serialKey(String p) => p.toUpperCase().replaceAll(RegExp(r'[\s\-_./]'), '');

  factory Gadget.fromMap(Map<String, Object?> m) => Gadget(
        id: m['id'] as int?,
        partyId: m['party_id'] as int?,
        partyName: m['party_name'] as String?,
        partyPhone: m['party_phone'] as String?,
        serial: (m['serial'] as String?) ?? '',
        imei2: m['imei2'] as String?,
        type: (m['type'] as String?) ?? 'phone',
        brand: m['brand'] as String?,
        model: m['model'] as String?,
        color: m['color'] as String?,
        storage: m['storage'] as String?,
        passcode: m['passcode'] as String?,
        nextServiceDate: _dt(m['next_date']),
        note: m['note'] as String?,
      );

  Map<String, Object?> toMap() => {
        'party_id': partyId,
        'serial': serial.trim(),
        'serial_key': serialKey(serial),
        'imei2': _s(imei2),
        'type': type,
        'brand': _s(brand),
        'model': _s(model),
        'color': _s(color),
        'storage': _s(storage),
        'passcode': _s(passcode),
        'next_date': nextServiceDate?.toIso8601String(),
        'note': _s(note),
      };
}

/// Valid IMEI: 15 digits with a correct Luhn check digit.
bool validImei(String? v) {
  final s = (v ?? '').replaceAll(RegExp(r'[\s\-]'), '');
  if (!RegExp(r'^\d{15}$').hasMatch(s)) return false;
  var sum = 0;
  for (var i = 0; i < 15; i++) {
    var d = int.parse(s[i]);
    if (i.isOdd) {
      d *= 2;
      if (d > 9) d -= 9;
    }
    sum += d;
  }
  return sum % 10 == 0;
}

/// One line of an invoice: a part, a repair, a device, an accessory or
/// another charge.
class SaleItem {
  int? productId;
  String name;
  double qty;
  double price;
  double cost;

  /// part, labour, device, accessory or other; null for a line typed in.
  String? kind;

  /// The part number, or the IMEI or serial of a device sold.
  String? note;

  /// Who did the work (optional), the staff member's commission rate at the
  /// time of the sale, and their name for display.
  int? staffId;
  double commissionPct;
  String? staffName;

  /// Warranty on this line, in days (0 = none).
  int warrantyDays;

  /// The device unit sold on this line (its IMEI), for phones and laptops in stock.
  int? unitId;

  SaleItem({
    this.productId,
    required this.name,
    required this.qty,
    required this.price,
    required this.cost,
    this.kind,
    this.note,
    this.staffId,
    this.commissionPct = 0,
    this.staffName,
    this.warrantyDays = 0,
    this.unitId,
  });

  double get total => qty * price;
  bool get hasWarranty => warrantyDays > 0;

  factory SaleItem.fromMap(Map<String, Object?> m) => SaleItem(
        productId: m['product_id'] as int?,
        name: m['name'] as String,
        qty: _d(m['qty']),
        price: _d(m['price']),
        cost: _d(m['cost']),
        kind: m['kind'] as String?,
        note: m['note'] as String?,
        staffId: m['staff_id'] as int?,
        commissionPct: _d(m['commission_pct']),
        staffName: m['staff_name'] as String?,
        warrantyDays: _i(m['warranty_days']),
        unitId: m['unit_id'] as int?,
      );

  Map<String, Object?> toMap() => {
        'product_id': productId,
        'name': name,
        'qty': qty,
        'price': price,
        'cost': cost,
        'kind': kind,
        'note': _s(note),
        'staff_id': staffId,
        'commission_pct': commissionPct,
        'warranty_days': warrantyDays,
        'unit_id': unitId,
      };
}

/// An invoice: the bill for a job card, or a counter sale of devices,
/// accessories and parts. Once saved it is not changed (a Saudi Phase 2
/// invoice is signed); it is cancelled with a credit note instead.
class Sale {
  int? id;
  DateTime date;
  int? partyId;
  String? partyName;
  String? partyPhone;
  double subtotal;
  double discount;
  double service;
  double tax;
  double total;
  double paid;

  /// cash, card, transfer, credit (pay later) or wallet (prepaid credit).
  String method;
  String? note;
  bool voided;
  List<SaleItem> items;

  /// The staff member who made the invoice.
  int? staffId;
  String? staffName;

  /// The job card it bills and the customer's device, with its serial.
  int? jobId;
  int? gadgetId;
  String? serial;
  String? gadgetTitle;

  Sale({
    this.id,
    required this.date,
    this.partyId,
    this.partyName,
    this.partyPhone,
    required this.subtotal,
    this.discount = 0,
    this.service = 0,
    this.tax = 0,
    required this.total,
    required this.paid,
    this.method = 'cash',
    this.note,
    this.voided = false,
    this.items = const [],
    this.staffId,
    this.staffName,
    this.jobId,
    this.gadgetId,
    this.serial,
    this.gadgetTitle,
  });

  /// What the customer still owes on this invoice.
  double get due => total - paid;

  /// The invoice number as printed.
  String get ticket => ticketOf(id);

  factory Sale.fromMap(Map<String, Object?> m, List<SaleItem> items) => Sale(
        id: m['id'] as int?,
        date: DateTime.parse(m['date'] as String),
        partyId: m['party_id'] as int?,
        partyName: m['party_name'] as String?,
        partyPhone: m['party_phone'] as String?,
        subtotal: _d(m['subtotal']),
        discount: _d(m['discount']),
        service: _d(m['service']),
        tax: _d(m['tax']),
        total: _d(m['total']),
        paid: _d(m['paid']),
        method: (m['method'] as String?) ?? 'cash',
        note: m['note'] as String?,
        voided: (m['voided'] as int? ?? 0) == 1,
        items: items,
        staffId: m['staff_id'] as int?,
        staffName: m['staff_name'] as String?,
        jobId: m['job_id'] as int?,
        gadgetId: m['gadget_id'] as int?,
        serial: m['serial'] as String?,
        gadgetTitle: gadgetTitleOf(m),
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'date': date.toIso8601String(),
        'party_id': partyId,
        'subtotal': subtotal,
        'discount': discount,
        'service': service,
        'tax': tax,
        'total': total,
        'paid': paid,
        'method': method,
        'note': note,
        'staff_id': staffId,
        'job_id': jobId,
        'gadget_id': gadgetId,
      };
}

/// "Apple iPhone 13 128 GB" from a row joined with gadgets.
String? gadgetTitleOf(Map<String, Object?> m) {
  final t = [m['brand'], m['model'], m['storage']].whereType<String>().where((x) => x.isNotEmpty).join(' ');
  return t.isEmpty ? null : t;
}

/// A job card or invoice number as printed: five digits, e.g. 00042.
String ticketOf(int? id) => '${id ?? 0}'.padLeft(5, '0');

/// Every point that can be tested when a device comes in.
const inspectionPoints = [
  'power',
  'display',
  'touch',
  'front_camera',
  'rear_camera',
  'speaker',
  'earpiece',
  'microphone',
  'charging',
  'battery',
  'buttons',
  'biometrics',
  'wifi',
  'bluetooth',
  'cellular',
  'keyboard',
  'trackpad',
  'ports',
  'fan',
  'hinge',
  'drive',
  'body',
];

/// The points tested on a device of [type], in the usual order.
List<String> inspectionPointsFor(String? type) => switch (type) {
      'laptop' => const [
          'power', 'display', 'keyboard', 'trackpad', 'front_camera', 'speaker', 'microphone', 'charging',
          'battery', 'ports', 'wifi', 'bluetooth', 'fan', 'hinge', 'drive', 'body'
        ],
      'desktop' => const ['power', 'display', 'ports', 'fan', 'drive', 'wifi', 'bluetooth', 'speaker', 'body'],
      'console' || 'printer' => const ['power', 'display', 'ports', 'fan', 'drive', 'wifi', 'buttons', 'body'],
      'watch' => const ['power', 'display', 'touch', 'charging', 'battery', 'buttons', 'bluetooth', 'body'],
      'tablet' => const [
          'power', 'display', 'touch', 'front_camera', 'rear_camera', 'speaker', 'microphone', 'charging',
          'battery', 'buttons', 'biometrics', 'wifi', 'bluetooth', 'body'
        ],
      'other' => inspectionPoints,
      _ => const [
          'power', 'display', 'touch', 'front_camera', 'rear_camera', 'speaker', 'earpiece', 'microphone',
          'charging', 'battery', 'buttons', 'biometrics', 'wifi', 'bluetooth', 'cellular', 'body'
        ],
    };

/// How an inspection point was found: ok, fault, or na (could not be tested).
const inspectionStates = ['ok', 'fault', 'na'];

/// What the customer left with the device, ticked at check-in.
const accessoryItems = ['charger', 'cable', 'case', 'sim', 'sd_card', 'stylus', 'box', 'bag'];

/// One line of a job card: a part, a repair or another charge, with the
/// technician who did it and whether the customer approved it.
class JobItem {
  int? id;
  int? productId;
  String name;

  /// part, labour, device, accessory or other.
  String kind;
  double qty;
  double price;
  double cost;

  /// Part number, or a note.
  String? note;
  int? staffId;
  String? staffName;
  double commissionPct;
  int warrantyDays;

  /// Approved by the customer: only approved lines are done and invoiced.
  bool approved;

  JobItem({
    this.id,
    this.productId,
    required this.name,
    this.kind = 'part',
    this.qty = 1,
    this.price = 0,
    this.cost = 0,
    this.note,
    this.staffId,
    this.staffName,
    this.commissionPct = 0,
    this.warrantyDays = 0,
    this.approved = true,
  });

  double get total => qty * price;

  /// A copy, e.g. to edit without changing the original until saved.
  JobItem copy() => JobItem.fromMap({...toMap(), 'id': id, 'staff_name': staffName});

  SaleItem toSaleItem() => SaleItem(
        productId: productId,
        name: name,
        qty: qty,
        price: price,
        cost: cost,
        kind: kind,
        note: note,
        staffId: staffId,
        commissionPct: commissionPct,
        staffName: staffName,
        warrantyDays: warrantyDays,
      );

  factory JobItem.fromMap(Map<String, Object?> m) => JobItem(
        id: m['id'] as int?,
        productId: m['product_id'] as int?,
        name: m['name'] as String,
        kind: (m['kind'] as String?) ?? 'part',
        qty: _d(m['qty']),
        price: _d(m['price']),
        cost: _d(m['cost']),
        note: m['note'] as String?,
        staffId: m['staff_id'] as int?,
        staffName: m['staff_name'] as String?,
        commissionPct: _d(m['commission_pct']),
        warrantyDays: _i(m['warranty_days']),
        approved: (m['approved'] as int? ?? 1) == 1,
      );

  Map<String, Object?> toMap() => {
        'product_id': productId,
        'name': name,
        'kind': kind,
        'qty': qty,
        'price': price,
        'cost': cost,
        'note': _s(note),
        'staff_id': staffId,
        'commission_pct': commissionPct,
        'warranty_days': warrantyDays,
        'approved': approved ? 1 : 0,
      };
}

/// A short code a customer types or scans to follow a repair (no 0/O or 1/I).
String newTrackCode([Random? r]) {
  const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  final rnd = r ?? Random.secure();
  return List.generate(8, (_) => chars[rnd.nextInt(chars.length)]).join();
}

/// A job card (repair ticket): a device in the workshop, from check-in
/// through testing, diagnosis, the customer's approval of the quote, the
/// repair and the final test, to the invoice and the hand-over.
class Job {
  int? id;
  DateTime date;
  int? partyId;
  String? partyName;
  String? partyPhone;
  int? gadgetId;
  String? serial;
  String? gadgetTitle;

  /// The device's type (phone, laptop...), from the device.
  String? gadgetType;

  /// Battery health at check-in, in percent (0 = not known).
  int battery;

  /// What the customer says is wrong, and what the technician found.
  String? complaint;
  String? diagnosis;

  /// Tests at check-in: point -> ok / fault / na.
  Map<String, String> inspection;

  /// Scratches, cracks, dents and missing screws, noted at check-in.
  String? condition;

  /// What was left with the device: charger, case, SIM...
  List<String> accessories;

  /// The device turned on at check-in.
  bool powersOn;

  /// Signs of liquid damage at check-in.
  bool waterDamage;

  /// The customer agreed that data may be lost in the repair (or has a backup).
  bool dataConsent;

  /// received, diagnosis, approval, repair, parts, ready or delivered.
  String status;

  /// Where the device waits, e.g. "Shelf B3".
  String? shelf;

  /// Who took the device in, and the technician on it.
  int? staffId;
  String? staffName;
  int? techId;
  String? techName;

  DateTime? promisedAt;
  DateTime? approvedAt;
  DateTime? readyAt;
  DateTime? deliveredAt;

  /// Done first.
  bool urgent;

  /// The device can't be repaired: it goes back to the customer as it came,
  /// with the check fee only (if any).
  bool unrepairable;

  /// A comeback under warranty of an earlier job card: billed at no charge.
  int? warrantyOf;

  /// The invoice made from it.
  int? saleId;
  bool voided;
  String? note;

  /// When the device's next maintenance is due, set at hand-over.
  DateTime? nextServiceDate;

  /// The code the customer uses to follow the repair on the shop's Wi-Fi.
  String? trackCode;

  List<JobItem> items;

  Job({
    this.id,
    required this.date,
    this.partyId,
    this.partyName,
    this.partyPhone,
    this.gadgetId,
    this.serial,
    this.gadgetTitle,
    this.gadgetType,
    this.battery = 0,
    this.complaint,
    this.diagnosis,
    Map<String, String>? inspection,
    this.condition,
    List<String>? accessories,
    this.powersOn = true,
    this.waterDamage = false,
    this.dataConsent = false,
    this.status = 'received',
    this.shelf,
    this.staffId,
    this.staffName,
    this.techId,
    this.techName,
    this.promisedAt,
    this.approvedAt,
    this.readyAt,
    this.deliveredAt,
    this.urgent = false,
    this.unrepairable = false,
    this.warrantyOf,
    this.saleId,
    this.voided = false,
    this.note,
    this.nextServiceDate,
    this.trackCode,
    List<JobItem>? items,
  })  : inspection = inspection ?? {},
        accessories = accessories ?? [],
        items = items ?? [];

  /// The steps of a job card, in order. "parts" (waiting for parts) sits
  /// beside "repair" and is not a step of its own on the progress bar.
  static const statuses = ['received', 'diagnosis', 'approval', 'repair', 'parts', 'ready', 'delivered'];

  /// The steps shown on the progress bar.
  static const steps = ['received', 'diagnosis', 'approval', 'repair', 'ready', 'delivered'];

  /// In the workshop.
  bool get open => !voided && status != 'delivered';

  /// Still being worked on (not ready yet).
  bool get inWork => open && status != 'ready';

  bool isLate([DateTime? now]) => inWork && promisedAt != null && promisedAt!.isBefore(now ?? DateTime.now());

  bool get invoiced => saleId != null;
  bool get warranty => warrantyOf != null;

  /// Lines the customer approved: done and billed.
  List<JobItem> get approvedItems => [for (final i in items) if (i.approved) i];

  /// The quote: every line, approved or not.
  double get estimate => items.fold(0.0, (a, i) => a + i.total);

  /// What is billed: approved lines only.
  double get approvedTotal => approvedItems.fold(0.0, (a, i) => a + i.total);

  double get partsTotal => approvedItems.where((i) => i.kind == 'part').fold(0.0, (a, i) => a + i.total);
  double get labourTotal => approvedItems.where((i) => i.kind == 'labour').fold(0.0, (a, i) => a + i.total);

  /// Lines the customer declined.
  bool get hasDeclined => items.any((i) => !i.approved);

  /// The points tested on this device.
  List<String> get points => inspectionPointsFor(gadgetType);

  /// Points found faulty.
  List<String> get findings => [for (final p in inspectionPoints) if (inspection[p] == 'fault') p];

  /// The next step on the board, or null when there is none.
  String? get nextStatus => switch (open ? status : '') {
        'received' => 'diagnosis',
        'diagnosis' => 'approval',
        'approval' => 'repair',
        'parts' => 'repair',
        'repair' => 'ready',
        'ready' => 'delivered',
        _ => null,
      };

  String get ticket => ticketOf(id);

  static Map<String, String> decodeInspection(String? s) {
    if (s == null || s.isEmpty) return {};
    try {
      return (jsonDecode(s) as Map).map((k, v) => MapEntry('$k', '$v'));
    } catch (_) {
      return {};
    }
  }

  factory Job.fromMap(Map<String, Object?> m, [List<JobItem>? items]) => Job(
        id: m['id'] as int?,
        date: DateTime.parse(m['date'] as String),
        partyId: m['party_id'] as int?,
        partyName: m['party_name'] as String?,
        partyPhone: m['party_phone'] as String?,
        gadgetId: m['gadget_id'] as int?,
        serial: m['serial'] as String?,
        gadgetTitle: gadgetTitleOf(m),
        gadgetType: m['gadget_type'] as String?,
        battery: _i(m['battery']),
        complaint: m['complaint'] as String?,
        diagnosis: m['diagnosis'] as String?,
        inspection: decodeInspection(m['inspection'] as String?),
        condition: m['condition'] as String?,
        accessories: _list(m['accessories']),
        powersOn: (m['powers_on'] as int? ?? 1) == 1,
        waterDamage: (m['water_damage'] as int? ?? 0) == 1,
        dataConsent: (m['data_consent'] as int? ?? 0) == 1,
        status: (m['status'] as String?) ?? 'received',
        shelf: m['shelf'] as String?,
        staffId: m['staff_id'] as int?,
        staffName: m['staff_name'] as String?,
        techId: m['tech_id'] as int?,
        techName: m['tech_name'] as String?,
        promisedAt: _dt(m['promised_at']),
        approvedAt: _dt(m['approved_at']),
        readyAt: _dt(m['ready_at']),
        deliveredAt: _dt(m['delivered_at']),
        urgent: (m['urgent'] as int? ?? 0) == 1,
        unrepairable: (m['unrepairable'] as int? ?? 0) == 1,
        warrantyOf: m['warranty_of'] as int?,
        saleId: m['sale_id'] as int?,
        voided: (m['voided'] as int? ?? 0) == 1,
        note: m['note'] as String?,
        nextServiceDate: _dt(m['next_date']),
        trackCode: m['track_code'] as String?,
        items: items,
      );

  Map<String, Object?> toMap() => {
        'date': date.toIso8601String(),
        'party_id': partyId,
        'gadget_id': gadgetId,
        'battery': battery,
        'complaint': _s(complaint),
        'diagnosis': _s(diagnosis),
        'inspection': inspection.isEmpty ? null : jsonEncode(inspection),
        'condition': _s(condition),
        'accessories': accessories.isEmpty ? null : accessories.join(','),
        'powers_on': powersOn ? 1 : 0,
        'water_damage': waterDamage ? 1 : 0,
        'data_consent': dataConsent ? 1 : 0,
        'status': status,
        'shelf': _s(shelf),
        'staff_id': staffId,
        'tech_id': techId,
        'promised_at': promisedAt?.toIso8601String(),
        'approved_at': approvedAt?.toIso8601String(),
        'ready_at': readyAt?.toIso8601String(),
        'delivered_at': deliveredAt?.toIso8601String(),
        'urgent': urgent ? 1 : 0,
        'unrepairable': unrepairable ? 1 : 0,
        'warranty_of': warrantyOf,
        'sale_id': saleId,
        'voided': voided ? 1 : 0,
        'note': _s(note),
        'next_date': nextServiceDate?.toIso8601String(),
        'track_code': trackCode,
      };
}

/// One phone, laptop or other device in stock for sale, with its own IMEI or
/// serial: bought new from a supplier, or bought used from a customer.
class StockUnit {
  int? id;
  int? productId;
  String? productName;
  String serial;
  String? imei2;

  /// new or used.
  String condition;

  /// A used device's grade: A (like new), B (light marks) or C (worn).
  String? grade;

  /// Battery health in percent (0 = not known).
  int battery;
  String? color;
  double cost;

  /// stock, sold or reserved.
  String status;

  /// purchase (from a supplier) or tradein (bought from a customer).
  String source;

  /// Who it was bought from, and their ID number for a used device.
  int? partyId;
  String? partyName;
  DateTime dateIn;
  int? saleId;
  DateTime? soldAt;
  String? note;

  StockUnit({
    this.id,
    this.productId,
    this.productName,
    required this.serial,
    this.imei2,
    this.condition = 'new',
    this.grade,
    this.battery = 0,
    this.color,
    this.cost = 0,
    this.status = 'stock',
    this.source = 'purchase',
    this.partyId,
    this.partyName,
    DateTime? dateIn,
    this.saleId,
    this.soldAt,
    this.note,
  }) : dateIn = dateIn ?? DateTime.now();

  static const grades = ['A', 'B', 'C'];

  bool get inStock => status == 'stock';

  factory StockUnit.fromMap(Map<String, Object?> m) => StockUnit(
        id: m['id'] as int?,
        productId: m['product_id'] as int?,
        productName: m['product_name'] as String?,
        serial: (m['serial'] as String?) ?? '',
        imei2: m['imei2'] as String?,
        condition: (m['condition'] as String?) ?? 'new',
        grade: m['grade'] as String?,
        battery: _i(m['battery']),
        color: m['color'] as String?,
        cost: _d(m['cost']),
        status: (m['status'] as String?) ?? 'stock',
        source: (m['source'] as String?) ?? 'purchase',
        partyId: m['party_id'] as int?,
        partyName: m['party_name'] as String?,
        dateIn: _dt(m['date_in']) ?? DateTime.now(),
        saleId: m['sale_id'] as int?,
        soldAt: _dt(m['sold_at']),
        note: m['note'] as String?,
      );

  Map<String, Object?> toMap() => {
        'product_id': productId,
        'serial': serial.trim(),
        'serial_key': Gadget.serialKey(serial),
        'imei2': _s(imei2),
        'condition': condition,
        'grade': _s(grade),
        'battery': battery,
        'color': _s(color),
        'cost': cost,
        'status': status,
        'source': source,
        'party_id': partyId,
        'date_in': dateIn.toIso8601String(),
        'sale_id': saleId,
        'sold_at': soldAt?.toIso8601String(),
        'note': _s(note),
      };
}

class PurchaseItem {
  int? productId;
  String name;
  double qty;
  double cost;

  /// The IMEIs or serials of the devices bought on this line, one unit each.
  List<String> serials;

  PurchaseItem({this.productId, required this.name, required this.qty, required this.cost, List<String>? serials})
      : serials = serials ?? [];

  double get total => qty * cost;

  factory PurchaseItem.fromMap(Map<String, Object?> m) => PurchaseItem(
      productId: m['product_id'] as int?,
      name: m['name'] as String,
      qty: _d(m['qty']),
      cost: _d(m['cost']),
      serials: _list(m['serials']));

  Map<String, Object?> toMap() => {
        'product_id': productId,
        'name': name,
        'qty': qty,
        'cost': cost,
        'serials': serials.isEmpty ? null : serials.join(','),
      };
}

/// A bill from a supplier: spare parts, accessories, devices for sale.
class Purchase {
  int? id;
  DateTime date;
  int? partyId;
  String? partyName;
  double total;
  double paid;
  String? note;
  List<PurchaseItem> items;

  Purchase({
    this.id,
    required this.date,
    this.partyId,
    this.partyName,
    required this.total,
    required this.paid,
    this.note,
    this.items = const [],
  });

  factory Purchase.fromMap(Map<String, Object?> m, List<PurchaseItem> items) => Purchase(
        id: m['id'] as int?,
        date: DateTime.parse(m['date'] as String),
        partyId: m['party_id'] as int?,
        partyName: m['party_name'] as String?,
        total: _d(m['total']),
        paid: _d(m['paid']),
        note: m['note'] as String?,
        items: items,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'date': date.toIso8601String(),
        'party_id': partyId,
        'total': total,
        'paid': paid,
        'note': note,
      };
}

/// A running cost: rent, electricity, salaries, tools, soldering supplies.
class Expense {
  int? id;
  DateTime date;
  String? category;
  double amount;
  String? note;

  Expense({this.id, required this.date, this.category, required this.amount, this.note});

  factory Expense.fromMap(Map<String, Object?> m) => Expense(
        id: m['id'] as int?,
        date: DateTime.parse(m['date'] as String),
        category: m['category'] as String?,
        amount: _d(m['amount']),
        note: m['note'] as String?,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'date': date.toIso8601String(),
        'category': category,
        'amount': amount,
        'note': note,
      };
}

class Report {
  final int count;
  final double sales, tax, discount, collected, cogs, gross, expenses, purchases;
  final double receivable, payable, stockCost, stockValue;
  final List<(String, double, double)> top;
  final List<(String, double)> expenseByCategory;

  const Report({
    required this.count,
    required this.sales,
    required this.tax,
    required this.discount,
    required this.collected,
    required this.cogs,
    required this.gross,
    required this.expenses,
    required this.purchases,
    required this.receivable,
    required this.payable,
    required this.stockCost,
    required this.stockValue,
    required this.top,
    required this.expenseByCategory,
  });

  double get net => gross - expenses;
}

/// A member of the workshop's staff: who takes devices in, repairs them or
/// delivers them. Staff may earn a commission on the lines they do.
class Staff {
  int? id;
  String name;
  String? phone;
  double commission;
  bool active;

  /// manager, advisor (front desk), tech (hardware), software, board
  /// (board-level and micro-soldering), cashier, driver or other.
  String role;

  /// Monthly salary, shown in the staff report.
  double salary;

  /// Working days (DateTime.monday..sunday) and hours ('HH:mm').
  List<int> days;
  String from;
  String to;

  Staff({
    this.id,
    required this.name,
    this.phone,
    this.commission = 0,
    this.active = true,
    this.role = 'tech',
    this.salary = 0,
    List<int>? days,
    this.from = '08:00',
    this.to = '20:00',
  }) : days = days ?? const [1, 2, 3, 4, 6, 7];

  bool get isDriver => role == 'driver';

  /// Repairs devices: a hardware, software or board-level technician.
  bool get isTechnician => role == 'tech' || role == 'software' || role == 'board';

  static const roles = ['manager', 'advisor', 'tech', 'software', 'board', 'cashier', 'driver', 'other'];

  factory Staff.fromMap(Map<String, Object?> m) => Staff(
        id: m['id'] as int?,
        name: m['name'] as String,
        phone: m['phone'] as String?,
        commission: _d(m['commission']),
        active: (m['active'] as int? ?? 1) == 1,
        role: m['role'] as String? ?? 'tech',
        salary: _d(m['salary']),
        days: [
          for (final p in ((m['days'] as String?) ?? '1,2,3,4,6,7').split(','))
            if (int.tryParse(p) != null) int.parse(p)
        ],
        from: m['hours_from'] as String? ?? '08:00',
        to: m['hours_to'] as String? ?? '20:00',
      );

  Map<String, Object?> toMap() => {
        'name': name,
        'phone': phone,
        'commission': commission,
        'active': active ? 1 : 0,
        'role': role,
        'salary': salary,
        'days': days.join(','),
        'hours_from': from,
        'hours_to': to,
      };
}

/// A booking: a customer coming in with a device at a time, or a device
/// collected from or returned to the customer's address by a driver.
class Appointment {
  int? id;
  DateTime start;
  int minutes;
  int? partyId;
  String name;
  String? phone;
  String? email;

  /// Where to collect or return the device.
  String? address;
  int? staffId;
  String? staffName;

  /// The device, and the job card opened from it (or returned with it).
  int? gadgetId;
  String? serial;
  int? jobId;

  /// booked, confirmed, done, cancelled or no_show.
  String status;

  /// What it is booked for, e.g. "screen replacement".
  String? note;
  bool reminded;

  /// service (the customer brings the device), pickup or delivery.
  String kind;

  Appointment({
    this.id,
    required this.start,
    this.minutes = 60,
    this.partyId,
    required this.name,
    this.phone,
    this.email,
    this.address,
    this.staffId,
    this.staffName,
    this.gadgetId,
    this.serial,
    this.jobId,
    this.status = 'booked',
    this.note,
    this.reminded = false,
    this.kind = 'service',
  });

  DateTime get end => start.add(Duration(minutes: minutes));

  /// Still to happen.
  bool get open => status == 'booked' || status == 'confirmed';

  /// A driver goes out for it.
  bool get trip => kind != 'service';

  static const statuses = ['booked', 'confirmed', 'done', 'cancelled', 'no_show'];
  static const kinds = ['service', 'pickup', 'delivery'];

  factory Appointment.fromMap(Map<String, Object?> m) => Appointment(
        id: m['id'] as int?,
        start: DateTime.parse(m['start'] as String),
        minutes: m['minutes'] as int? ?? 60,
        partyId: m['party_id'] as int?,
        name: m['name'] as String? ?? '',
        phone: m['phone'] as String?,
        email: m['email'] as String?,
        address: m['address'] as String?,
        staffId: m['staff_id'] as int?,
        staffName: m['staff_name'] as String?,
        gadgetId: m['gadget_id'] as int?,
        serial: m['serial'] as String?,
        jobId: m['job_id'] as int?,
        status: m['status'] as String? ?? 'booked',
        note: m['note'] as String?,
        reminded: (m['reminded'] as int? ?? 0) == 1,
        kind: m['kind'] as String? ?? 'service',
      );

  Map<String, Object?> toMap() => {
        'start': start.toIso8601String(),
        'minutes': minutes,
        'party_id': partyId,
        'name': name,
        'phone': phone,
        'email': email,
        'address': _s(address),
        'staff_id': staffId,
        'gadget_id': gadgetId,
        'job_id': jobId,
        'status': status,
        'note': note,
        'reminded': reminded ? 1 : 0,
        'kind': kind,
      };
}

/// One staff member's work in a period: lines, net sales and commission.
class StaffCommission {
  final int staffId;
  final String name;
  final double services, net, commission;
  const StaffCommission(this.staffId, this.name, this.services, this.net, this.commission);
}

/// The counts on the job board and the home screen.
class BoardCounts {
  final int received, approval, repair, ready, late, bookingsToday;
  final double revenueToday;
  const BoardCounts(this.received, this.approval, this.repair, this.ready, this.late, this.bookingsToday, this.revenueToday);

  /// Devices in the workshop.
  int get inShop => received + approval + repair + ready;
}
