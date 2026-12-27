import 'app_state.dart';
import 'db.dart';
import 'device.dart';
import 'models.dart';
import 'server/shop_server.dart';

/// A Saudi VAT registration number: 15 digits that start and end with 3.
bool validSaudiVat(String? v) => RegExp(r'^3\d{13}3$').hasMatch((v ?? '').trim());

DateTime _at(DateTime day, String hhmm) {
  final parts = hhmm.split(':');
  final h = int.tryParse(parts.first) ?? 0;
  final m = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
  return DateTime(day.year, day.month, day.day, h, m);
}

/// Whether [start]..[start]+[minutes] falls on the staff member's working day and hours.
bool withinHours(Staff s, DateTime start, int minutes) {
  if (!s.days.contains(start.weekday)) return false;
  final from = _at(start, s.from);
  var to = _at(start, s.to);
  if (!to.isAfter(from)) to = to.add(const Duration(days: 1)); // hours past midnight
  final end = start.add(Duration(minutes: minutes));
  return !start.isBefore(from) && !end.isAfter(to);
}

/// When a device checked in at [from] is promised: the turnaround in Settings
/// (urgent or normal), rounded up to the next full hour.
DateTime promisedAt(DateTime from, {bool urgent = false}) {
  final t = from.add(Duration(hours: urgent ? app.urgentHours : app.readyHours));
  final hour = DateTime(t.year, t.month, t.day, t.hour);
  return hour == t ? t : hour.add(const Duration(hours: 1));
}

/// The staff member who opens a job card when nobody chooses: the main one.
Future<Staff?> defaultStaff() async {
  final list = await Db.staff();
  if (list.isEmpty) return null;
  return list.where((d) => d.id == app.mainStaffId).firstOrNull ?? list.first;
}

/// "Part", "Repair", "Device", "Accessory" or "Other" in the app's language.
String kindName(String? k) => k == null ? '' : tr('kind_$k');

/// A repair line's price: by the job, or its hours at the shop's hourly rate.
double labourPrice(Product p) => p.price > 0 ? p.price : r2(p.hours * app.labourRate);

/// A new job card line from the price list.
JobItem lineFrom(Product p, {double qty = 1, Staff? staff}) => JobItem(
      productId: p.id,
      name: p.name,
      kind: p.kind,
      qty: p.isLabour && p.hours > 0 && p.price <= 0 ? p.hours : qty,
      price: p.isLabour && p.price <= 0 ? app.labourRate : p.price,
      cost: p.cost,
      note: p.isPart && (p.barcode ?? '').isNotEmpty ? p.barcode : null,
      staffId: p.isLabour ? staff?.id : null,
      staffName: p.isLabour ? staff?.name : null,
      commissionPct: p.isLabour ? staff?.commission ?? 0 : 0,
      warrantyDays: p.warrantyDays,
    );

/// The warranty of a line as text: "90 days", "6 months" or "1 year".
String warrantyText(int days, {String Function(String)? t}) {
  final tt = t ?? tr;
  if (days <= 0) return '';
  if (days % 365 == 0) return '${days ~/ 365} ${tt(days == 365 ? 'year' : 'years')}';
  if (days % 30 == 0 && days >= 60) return '${days ~/ 30} ${tt('months')}';
  return '$days ${tt('days')}';
}

/// A job card message from the shop's own wording in Settings or the
/// built-in one. Fields: {name} {job} {serial} {device} {store} {total}
/// {due} {estimate} {shelf} {date} {code}.
String jobMessage(Job j, {String key = 'ready_msg', double? due}) {
  final template = app.get(key).isEmpty ? tr(key) : app.get(key);
  final (_, total) = app.applyTax(j.approvedTotal);
  final (_, estimate) = app.applyTax(j.estimate);
  return template
      .replaceAll('{name}', j.partyName ?? '')
      .replaceAll('{job}', j.ticket)
      .replaceAll('{serial}', j.serial ?? '')
      .replaceAll('{device}', j.gadgetTitle ?? '')
      .replaceAll('{store}', app.storeName.isEmpty ? tr('app') : app.storeName)
      .replaceAll('{total}', app.money(j.warranty ? 0 : total))
      .replaceAll('{estimate}', app.money(estimate))
      .replaceAll('{due}', app.money(due ?? (j.warranty ? 0 : total)))
      .replaceAll('{shelf}', j.shelf ?? '')
      .replaceAll('{code}', j.trackCode ?? '')
      .replaceAll('{date}', j.promisedAt == null ? '' : app.dateTime(j.promisedAt!))
      .replaceAll(RegExp(r' {2,}'), ' ')
      .trim();
}

/// The estimate as plain text, line by line, for WhatsApp: the customer
/// answers with the lines they approve.
String estimateText(Job j) {
  final b = StringBuffer(jobMessage(j, key: 'estimate_msg'));
  b.writeln();
  for (var i = 0; i < j.items.length; i++) {
    final it = j.items[i];
    b.writeln('${i + 1}. ${it.name}: ${app.number(it.qty)} × ${app.money(it.price)} = ${app.money(it.total)}');
  }
  final (tax, total) = app.applyTax(j.estimate);
  if (tax > 0) b.writeln('${tr('tax')}: ${app.money(tax)}');
  b.writeln('${tr('total')}: ${app.money(total)}');
  return b.toString().trim();
}

/// The next-maintenance reminder for a device.
String serviceDueMessage(Gadget v) {
  final template = app.get('service_due_msg').isEmpty ? tr('service_due_msg') : app.get('service_due_msg');
  return template
      .replaceAll('{name}', v.partyName ?? '')
      .replaceAll('{serial}', v.serial)
      .replaceAll('{device}', v.title)
      .replaceAll('{store}', app.storeName.isEmpty ? tr('app') : app.storeName)
      .replaceAll('{date}', v.nextServiceDate == null ? '' : app.date(v.nextServiceDate!))
      .replaceAll(RegExp(r' {2,}'), ' ')
      .trim();
}

/// The link a customer opens to follow a repair and answer the quote: on
/// the shop server, so it works on the shop's Wi-Fi (or on the address the
/// shop forwards to it in Settings). Null when no server runs.
Future<String?> trackUrl(Job j) async {
  final code = j.trackCode;
  if (code == null || code.isEmpty) return null;
  var base = app.trackBase.trim();
  if (base.isEmpty) {
    if (Db.remote && Device.serverUrl.isNotEmpty) {
      base = Device.serverUrl;
    } else if (ShopServer.running) {
      final a = await ShopServer.addresses();
      if (a.isEmpty) return null;
      base = 'http://${a.first}:${ShopServer.port}';
    } else {
      return null;
    }
  }
  if (!base.startsWith('http')) base = 'http://$base';
  while (base.endsWith('/')) {
    base = base.substring(0, base.length - 1);
  }
  return '$base/t/$code';
}

/// The tracking message: the code, and the link when there is one.
String trackMessage(Job j, String? url) {
  final b = StringBuffer(jobMessage(j, key: 'track_msg'));
  if (url != null) b.write('\n$url');
  return b.toString();
}
