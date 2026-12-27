import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_state.dart';
import '../db.dart';
import '../models.dart';
import '../print_docs.dart';
import '../send.dart';
import '../widgets.dart';
import '../workshop.dart';
import 'clients.dart';
import 'invoice.dart';
import 'job_form.dart';
import 'jobs.dart';
import 'scanner.dart';

/// Brands most shops in the region see, offered as you type.
const commonBrands = [
  'Apple', 'Samsung', 'Huawei', 'Xiaomi', 'Redmi', 'Oppo', 'Vivo', 'Realme', 'OnePlus', 'Honor', 'Google',
  'Nokia', 'Motorola', 'Infinix', 'Tecno', 'Nothing', 'Lenovo', 'HP', 'Dell', 'Asus', 'Acer', 'MSI',
  'Microsoft', 'Toshiba', 'Sony', 'PlayStation', 'Xbox', 'Nintendo', 'Canon', 'Epson', 'Brother', 'Garmin',
];

/// The icon of each kind of device.
const gadgetIcons = {
  'phone': Icons.smartphone_rounded,
  'tablet': Icons.tablet_android_rounded,
  'laptop': Icons.laptop_chromebook_rounded,
  'desktop': Icons.desktop_windows_rounded,
  'watch': Icons.watch_rounded,
  'console': Icons.sports_esports_rounded,
  'printer': Icons.print_rounded,
  'other': Icons.devices_other_rounded,
};

/// A card line for a device: brand and model, colour, owner.
String gadgetLine(Gadget v, {bool owner = true}) => [
      v.title,
      if ((v.color ?? '').isNotEmpty) v.color!,
      if (owner && (v.partyName ?? '').isNotEmpty) v.partyName!,
    ].where((x) => x.isNotEmpty).join('  ·  ');

/// The device's IMEI or serial in a box, like the label on the device.
class SerialChip extends StatelessWidget {
  const SerialChip(this.serial, {super.key, this.big = false, this.type});
  final String serial;
  final bool big;
  final String? type;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: big ? 10 : 7, vertical: big ? 4 : 2),
      decoration: BoxDecoration(
        color: cs.primary.withValues(alpha: 0.07),
        border: Border.all(color: cs.primary.withValues(alpha: 0.45), width: big ? 1.6 : 1.2),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(gadgetIcons[type] ?? Icons.qr_code_2_rounded, size: big ? 20 : 14, color: cs.primary),
        SizedBox(width: big ? 6 : 4),
        Text(serial.isEmpty ? '—' : _short(serial, big),
            textDirection: TextDirection.ltr,
            style: TextStyle(
                color: cs.onSurface,
                fontWeight: FontWeight.bold,
                fontSize: big ? 17 : 12,
                letterSpacing: 0.6,
                fontFamily: 'Cairo')),
      ]),
    );
  }

  /// Long IMEIs show their last digits in lists, like shops read them out.
  static String _short(String s, bool big) => big || s.length <= 9 ? s : '…${s.substring(s.length - 6)}';
}

/// Chooses one of a customer's devices (or any device), or adds a new one.
Future<Gadget?> pickGadget(BuildContext context, {Party? owner}) {
  return showModalBottomSheet<Gadget>(
    context: context,
    isScrollControlled: true,
    builder: (_) => FractionallySizedBox(heightFactor: 0.85, child: _GadgetPicker(owner: owner)),
  );
}

class _GadgetPicker extends StatefulWidget {
  const _GadgetPicker({this.owner});
  final Party? owner;

  @override
  State<_GadgetPicker> createState() => _GadgetPickerState();
}

class _GadgetPickerState extends State<_GadgetPicker> {
  final _q = TextEditingController();
  List<Gadget> _items = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final q = _q.text.trim();
    // A customer's devices first; typing searches every device.
    final items = await Db.gadgets(q: q, partyId: q.isEmpty ? widget.owner?.id : null, limit: 200);
    if (mounted) setState(() => _items = items);
  }

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Padding(
        padding: const EdgeInsets.all(12),
        child: Row(children: [
          Expanded(
            child: TextField(
              controller: _q,
              autofocus: widget.owner == null,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search_rounded),
                hintText: tr('search_gadget'),
                suffixIcon: hasCameraScan
                    ? IconButton(
                        icon: const Icon(Icons.qr_code_scanner_rounded),
                        onPressed: () async {
                          final c = await scanBarcode(context);
                          if (c != null) {
                            _q.text = c;
                            _load();
                          }
                        },
                      )
                    : null,
              ),
              onChanged: (_) => _load(),
            ),
          ),
          const SizedBox(width: 8),
          IconButton.filledTonal(
            tooltip: tr('new_gadget'),
            icon: const Icon(Icons.add_rounded),
            onPressed: () async {
              final v = await Navigator.push<Gadget>(
                context,
                MaterialPageRoute(
                  builder: (_) => GadgetForm(
                    gadget: Gadget(
                        serial: _q.text.trim(),
                        partyId: widget.owner?.id,
                        partyName: widget.owner?.name,
                        partyPhone: widget.owner?.phone),
                  ),
                ),
              );
              if (v != null && context.mounted) Navigator.pop(context, v);
            },
          ),
        ]),
      ),
      Expanded(
        child: _items.isEmpty
            ? Empty(icon: Icons.devices_rounded, message: tr('no_gadgets'))
            : ListView(children: [
                for (final v in _items)
                  ListTile(
                    leading: Icon(gadgetIcons[v.type], size: 30),
                    title: Text(v.title.isEmpty ? v.serial : v.title),
                    subtitle: Text([
                      if (v.serial.isNotEmpty) v.serial,
                      if ((v.partyName ?? '').isNotEmpty) v.partyName!,
                    ].join('  ·  ')),
                    onTap: () => Navigator.pop(context, v),
                  ),
              ]),
      ),
    ]);
  }
}

class GadgetsScreen extends StatefulWidget {
  const GadgetsScreen({super.key, this.dueOnly = false});
  final bool dueOnly;

  @override
  State<GadgetsScreen> createState() => _GadgetsScreenState();
}

class _GadgetsScreenState extends State<GadgetsScreen> {
  final _q = TextEditingController();
  List<Gadget>? _items;
  late bool _due = widget.dueOnly;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final items = _due ? await Db.serviceDue() : await Db.gadgets(q: _q.text.trim());
    if (mounted) setState(() => _items = items);
  }

  Future<void> _open(Gadget v) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => GadgetScreen(id: v.id!)));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: BlueBar(title: Text(tr(_due ? 'service_due' : 'gadgets'))),
      floatingActionButton: FloatingActionButton(
        tooltip: tr('new_gadget'),
        onPressed: () async {
          final v = await Navigator.push<Gadget>(context, MaterialPageRoute(builder: (_) => const GadgetForm()));
          if (v != null) _open(v);
        },
        child: const Icon(Icons.add_rounded),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: TextField(
            controller: _q,
            enabled: !_due,
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search_rounded),
              hintText: tr('search_gadget'),
              suffixIcon: hasCameraScan && !_due
                  ? IconButton(
                      icon: const Icon(Icons.qr_code_scanner_rounded),
                      onPressed: () async {
                        final c = await scanBarcode(context);
                        if (c != null) {
                          _q.text = c;
                          _load();
                        }
                      },
                    )
                  : null,
            ),
            onChanged: (_) => _load(),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: FilterChip(
              avatar: const Icon(Icons.event_repeat_rounded, size: 18),
              label: Text(tr('service_due')),
              selected: _due,
              onSelected: (v) {
                setState(() => _due = v);
                _load();
              },
            ),
          ),
        ),
        Expanded(
          child: items == null
              ? const Center(child: CircularProgressIndicator())
              : items.isEmpty
                  ? Empty(icon: Icons.devices_rounded, message: tr(_due ? 'no_service_due' : 'no_gadgets'))
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(8, 4, 8, 88),
                      itemCount: items.length,
                      itemBuilder: (_, i) {
                        final v = items[i];
                        final due = v.serviceDue();
                        return Card(
                          child: ListTile(
                            onTap: () => _open(v),
                            leading: CircleAvatar(
                              backgroundColor: cs.primary.withValues(alpha: 0.10),
                              child: Icon(gadgetIcons[v.type], color: cs.primary),
                            ),
                            title: Text(v.title.isEmpty ? '-' : v.title, style: const TextStyle(fontWeight: FontWeight.w600)),
                            subtitle: Text([
                              if (v.serial.isNotEmpty) v.serial,
                              if ((v.partyName ?? '').isNotEmpty) v.partyName!,
                              if (due) tr('service_due'),
                            ].join('  ·  ')),
                            trailing: due && (v.partyPhone ?? '').isNotEmpty
                                ? IconButton(
                                    tooltip: tr('send_service_reminder'),
                                    icon: const Icon(Icons.chat_rounded, color: Color(0xFF25D366)),
                                    onPressed: () => whatsapp(v.partyPhone!, serviceDueMessage(v)),
                                  )
                                : Icon(Icons.chevron_right_rounded, color: cs.outline),
                          ),
                        );
                      },
                    ),
        ),
      ]),
    );
  }
}

/// Adds or edits a customer's device.
class GadgetForm extends StatefulWidget {
  const GadgetForm({super.key, this.gadget});
  final Gadget? gadget;

  @override
  State<GadgetForm> createState() => _GadgetFormState();
}

class _GadgetFormState extends State<GadgetForm> {
  final _form = GlobalKey<FormState>();
  late final Gadget v = widget.gadget ?? Gadget();
  late final _serial = TextEditingController(text: v.serial);
  late final _imei2 = TextEditingController(text: v.imei2 ?? '');
  late final _brand = TextEditingController(text: v.brand ?? '');
  late final _model = TextEditingController(text: v.model ?? '');
  late final _storage = TextEditingController(text: v.storage ?? '');
  late final _color = TextEditingController(text: v.color ?? '');
  late final _passcode = TextEditingController(text: v.passcode ?? '');
  late final _note = TextEditingController(text: v.note ?? '');
  late String _type = v.type;
  late DateTime? _nextDate = v.nextServiceDate;
  late Party? _owner =
      v.partyId == null ? null : Party(id: v.partyId, kind: 'C', name: v.partyName ?? '', phone: v.partyPhone);

  bool get _imei => _type == 'phone' || _type == 'tablet' || _type == 'watch';

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    if (_serial.text.trim().isNotEmpty) {
      final other = await Db.gadgetBySerial(_serial.text, except: v.id);
      if (other != null && mounted) {
        final use = await confirm(context,
            tr('serial_exists').replaceAll('{owner}', other.partyName ?? '-').replaceAll('{device}', other.title));
        if (use && mounted) Navigator.pop(context, other);
        return;
      }
    }
    v
      ..serial = _serial.text.trim().toUpperCase()
      ..imei2 = _imei2.text.trim()
      ..type = _type
      ..brand = _brand.text.trim()
      ..model = _model.text.trim()
      ..storage = _storage.text.trim()
      ..color = _color.text.trim()
      ..passcode = _passcode.text.trim()
      ..nextServiceDate = _nextDate
      ..note = _note.text.trim()
      ..partyId = _owner?.id
      ..partyName = _owner?.name
      ..partyPhone = _owner?.phone;
    await Db.saveGadget(v);
    if (mounted) Navigator.pop(context, v);
  }

  Future<void> _delete() async {
    if (!await confirm(context, tr('confirm_delete'))) return;
    await Db.deleteGadget(v.id!);
    if (mounted) Navigator.pop(context);
  }

  String? _checkImei(String? x) {
    final t = (x ?? '').replaceAll(RegExp(r'[\s\-]'), '');
    if (t.isEmpty || !_imei || !RegExp(r'^\d+$').hasMatch(t)) return null;
    return validImei(t) ? null : tr('bad_imei');
  }

  Widget _scanField(TextEditingController c, String label, {bool autofocus = false}) => TextFormField(
        controller: c,
        autofocus: autofocus,
        textCapitalization: TextCapitalization.characters,
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: const Icon(Icons.qr_code_2_rounded),
          helperText: c == _serial && _imei ? tr('imei_hint') : null,
          suffixIcon: hasCameraScan
              ? IconButton(
                  icon: const Icon(Icons.qr_code_scanner_rounded),
                  onPressed: () async {
                    final s = await scanBarcode(context);
                    if (s != null) setState(() => c.text = s.trim());
                  },
                )
              : null,
        ),
        validator: _checkImei,
      );

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 12, width: 12);
    return Scaffold(
      appBar: BlueBar(
        title: Text(tr(v.id == null ? 'new_gadget' : 'edit_gadget')),
        actions: [if (v.id != null) IconButton(icon: const Icon(Icons.delete_outline_rounded), onPressed: _delete)],
      ),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          Card(
            margin: EdgeInsets.zero,
            child: ListTile(
              leading: const Icon(Icons.person_rounded),
              title: Text(_owner?.name ?? tr('choose_client')),
              subtitle: Text(tr('owner')),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () async {
                final p = await pickClient(context);
                if (p != null && p.id != null) setState(() => _owner = p);
              },
            ),
          ),
          gap,
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final t in Gadget.types)
              ChoiceChip(
                avatar: Icon(gadgetIcons[t], size: 18),
                label: Text(tr('gt_$t')),
                selected: _type == t,
                onSelected: (_) => setState(() => _type = t),
              ),
          ]),
          gap,
          Row(children: [
            Expanded(
              child: Autocomplete<String>(
                initialValue: TextEditingValue(text: _brand.text),
                optionsBuilder: (x) => x.text.isEmpty
                    ? const []
                    : commonBrands.where((m) => m.toLowerCase().startsWith(x.text.toLowerCase())),
                onSelected: (x) => _brand.text = x,
                fieldViewBuilder: (context, ctl, focus, onSubmit) => TextFormField(
                  controller: ctl,
                  focusNode: focus,
                  decoration: InputDecoration(labelText: tr('brand')),
                  onChanged: (x) => _brand.text = x,
                ),
              ),
            ),
            gap,
            Expanded(
                child: TextFormField(
                    controller: _model,
                    decoration: InputDecoration(labelText: tr('model'), hintText: _imei ? 'iPhone 13' : 'ThinkPad T14'))),
          ]),
          gap,
          _scanField(_serial, tr(_imei ? 'imei' : 'serial_no'), autofocus: v.id == null && v.serial.isEmpty),
          if (_type == 'phone') ...[gap, _scanField(_imei2, tr('imei2'))],
          gap,
          Row(children: [
            Expanded(
                child: TextFormField(
                    controller: _storage,
                    decoration: InputDecoration(labelText: tr('storage'), hintText: _imei ? '128 GB' : '16 GB / 512 GB'))),
            gap,
            Expanded(child: TextFormField(controller: _color, decoration: InputDecoration(labelText: tr('color')))),
          ]),
          gap,
          TextFormField(
            controller: _passcode,
            decoration: InputDecoration(
              labelText: tr('passcode'),
              helperText: tr('passcode_hint'),
              prefixIcon: const Icon(Icons.lock_open_rounded),
            ),
          ),
          gap,
          Text(tr('next_service'), style: TextStyle(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            icon: const Icon(Icons.event_rounded),
            label: Text(_nextDate == null ? tr('date') : app.date(_nextDate!)),
            onPressed: () async {
              final d = await showDatePicker(
                context: context,
                initialDate: _nextDate ?? DateTime.now().add(Duration(days: 30 * app.serviceMonths)),
                firstDate: DateTime.now().subtract(const Duration(days: 365)),
                lastDate: DateTime.now().add(const Duration(days: 3 * 365)),
              );
              setState(() => _nextDate = d);
            },
          ),
          gap,
          TextFormField(controller: _note, maxLines: 2, decoration: InputDecoration(labelText: tr('note'))),
          const SizedBox(height: 24),
          FilledButton.icon(onPressed: _save, icon: const Icon(Icons.check_rounded), label: Text(tr('save'))),
        ]),
      ),
    );
  }
}

/// One device: its details, open job card, repair history and warranty.
class GadgetScreen extends StatefulWidget {
  const GadgetScreen({super.key, required this.id});
  final int id;

  @override
  State<GadgetScreen> createState() => _GadgetScreenState();
}

class _GadgetScreenState extends State<GadgetScreen> {
  Gadget? _v;
  List<Job> _jobs = [];
  List<Sale> _sales = [];
  List<(SaleItem, DateTime, DateTime)> _warranty = [];
  bool _showCode = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final v = await Db.gadget(widget.id);
    if (v == null) return;
    final jobs = await Db.jobs(gadgetId: v.id, limit: 200);
    final sales = await Db.sales(DateTime(2000), DateTime.now().add(const Duration(days: 1)), gadgetId: v.id);
    final w = await Db.warrantyLines(v.id!);
    if (mounted) {
      setState(() {
        _v = v;
        _jobs = jobs;
        _sales = sales.where((s) => !s.voided).toList();
        _warranty = w;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = _v;
    final cs = Theme.of(context).colorScheme;
    if (v == null) return Scaffold(appBar: BlueBar(), body: const Center(child: CircularProgressIndicator()));
    final open = _jobs.where((j) => j.open).toList();
    final spent = _sales.fold(0.0, (a, s) => a + s.total);
    return Scaffold(
      appBar: BlueBar(
        title: Text(v.title.isEmpty ? v.serial : v.title),
        actions: [
          IconButton(
            tooltip: tr('edit'),
            icon: const Icon(Icons.edit_rounded),
            onPressed: () async {
              await Navigator.push(context, MaterialPageRoute(builder: (_) => GadgetForm(gadget: v)));
              _load();
            },
          ),
          IconButton(
            tooltip: tr('service_history'),
            icon: const Icon(Icons.print_rounded),
            onPressed: () => printHistory(v),
          ),
        ],
      ),
      floatingActionButton: open.isNotEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: () async {
                final owner = v.partyId == null ? null : await Db.party(v.partyId!);
                if (!context.mounted) return;
                await Navigator.push(context, MaterialPageRoute(builder: (_) => JobForm(customer: owner, gadget: v)));
                _load();
              },
              icon: const Icon(Icons.phonelink_setup_rounded),
              label: Text(tr('new_job')),
            ),
      body: ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 96), children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                CircleAvatar(
                  radius: 26,
                  backgroundColor: cs.primary.withValues(alpha: 0.10),
                  child: Icon(gadgetIcons[v.type], color: cs.primary, size: 30),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(v.title.isEmpty ? '-' : v.title,
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                    Text(tr('gt_${v.type}'), style: TextStyle(color: cs.outline)),
                  ]),
                ),
              ]),
              const SizedBox(height: 12),
              if (v.serial.isNotEmpty) KV(tr(v.hasImei ? 'imei' : 'serial_no'), v.serial),
              if ((v.imei2 ?? '').isNotEmpty) KV(tr('imei2'), v.imei2!),
              if ((v.color ?? '').isNotEmpty) KV(tr('color'), v.color!),
              if ((v.passcode ?? '').isNotEmpty)
                InkWell(
                  onTap: () => setState(() => _showCode = !_showCode),
                  child: KV(tr('passcode'), _showCode ? v.passcode! : '••••  (${tr('tap_to_show')})'),
                ),
              if (v.nextServiceDate != null)
                KV(tr('next_service'), app.date(v.nextServiceDate!),
                    color: v.serviceDue() ? cs.error : null, bold: v.serviceDue()),
              KV(tr('total_spent'), app.money(spent)),
              if ((v.note ?? '').isNotEmpty) KV(tr('note'), v.note!),
            ]),
          ),
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.person_rounded),
            title: Text(v.partyName ?? tr('no_owner')),
            subtitle: Text(v.partyPhone ?? ''),
            trailing: (v.partyPhone ?? '').isEmpty
                ? null
                : Row(mainAxisSize: MainAxisSize.min, children: [
                    IconButton(
                      icon: const Icon(Icons.call_rounded),
                      onPressed: () => launchUrl(Uri(scheme: 'tel', path: v.partyPhone)),
                    ),
                    if (v.serviceDue())
                      IconButton(
                        tooltip: tr('send_service_reminder'),
                        icon: const Icon(Icons.chat_rounded, color: Color(0xFF25D366)),
                        onPressed: () => whatsapp(v.partyPhone!, serviceDueMessage(v)),
                      ),
                  ]),
            onTap: v.partyId == null
                ? null
                : () async {
                    await Navigator.push(context, MaterialPageRoute(builder: (_) => ClientScreen(id: v.partyId!)));
                    _load();
                  },
          ),
        ),
        if (_warranty.isNotEmpty) ...[
          SectionTitle(tr('under_warranty')),
          Card(
            child: Column(children: [
              for (final w in _warranty)
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.verified_user_rounded, color: Color(0xFF2E7D32)),
                  title: Text(w.$1.name),
                  subtitle: Text('${app.date(w.$2)}  ·  ${warrantyText(w.$1.warrantyDays)}  ·  '
                      '${tr('until')} ${app.date(w.$3)}'),
                ),
            ]),
          ),
        ],
        SectionTitle(tr('service_history')),
        if (_jobs.isEmpty) Empty(icon: Icons.history_rounded, message: tr('no_history')),
        for (final j in _jobs)
          Card(
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: (statusColors[j.status] ?? Colors.grey).withValues(alpha: 0.15),
                child: Icon(statusIcons[j.status], color: statusColors[j.status], size: 20),
              ),
              title: Text('#${j.ticket}', maxLines: 1),
              subtitle: Text([
                app.date(j.date),
                if ((j.complaint ?? '').isNotEmpty) j.complaint!,
              ].join('  ·  '), maxLines: 2, overflow: TextOverflow.ellipsis),
              trailing: StatusPill(j.status, late: j.isLate()),
              onTap: () async {
                await Navigator.push(context, MaterialPageRoute(builder: (_) => JobScreen(id: j.id!)));
                _load();
              },
            ),
          ),
        // Counter sales for this device that have no job card.
        for (final s in _sales.where((s) => s.jobId == null))
          Card(
            child: ListTile(
              leading: const CircleAvatar(child: Icon(Icons.receipt_long_rounded, size: 20)),
              title: Text('${tr('invoice')} #${s.ticket}  ·  ${app.date(s.date)}'),
              trailing: Text(app.money(s.total)),
              onTap: () async {
                await Navigator.push(context, MaterialPageRoute(builder: (_) => InvoiceScreen(id: s.id!)));
                _load();
              },
            ),
          ),
      ]),
    );
  }
}
