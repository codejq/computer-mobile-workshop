import 'package:flutter/material.dart';

import '../app_state.dart';
import '../db.dart';
import '../models.dart';
import '../receipt.dart';
import '../workshop.dart';
import '../widgets.dart';
import 'clients.dart';
import 'jobs.dart';
import 'staff.dart';
import 'gadgets.dart';

/// Complaints most customers bring, offered as one-tap chips.
const commonComplaints = [
  'cc_screen',
  'cc_battery',
  'cc_charging',
  'cc_no_power',
  'cc_water',
  'cc_sound',
  'cc_camera',
  'cc_network',
  'cc_software',
  'cc_slow',
  'cc_overheat',
  'cc_keyboard',
  'cc_data',
  'cc_buttons',
];

/// Taking a device in: the customer, the device, what they say is wrong,
/// the tests at the counter, what was left with it, its condition, the
/// customer's consent about their data, and when it is promised. Also edits
/// these details on an open job card.
class JobForm extends StatefulWidget {
  const JobForm({super.key, this.customer, this.gadget, this.job, this.booking});
  final Party? customer;
  final Gadget? gadget;

  /// An open job card to edit.
  final Job? job;

  /// The booking the device came in for: marked done and linked.
  final Appointment? booking;

  @override
  State<JobForm> createState() => _JobFormState();
}

class _JobFormState extends State<JobForm> {
  late final Job j = widget.job ?? Job(date: DateTime.now());
  late final _battery = TextEditingController(text: numText(j.battery));
  final _passcode = TextEditingController();
  late final _complaint = TextEditingController(text: j.complaint ?? widget.booking?.note ?? '');
  late final _body = TextEditingController(text: j.condition ?? '');
  late final _bay = TextEditingController(text: j.shelf ?? '');
  late final _note = TextEditingController(text: j.note ?? '');
  late final Map<String, String> _insp = {...j.inspection};
  Party? _customer;
  Gadget? _gadget;
  Staff? _advisor;
  Staff? _tech;
  late final Set<String> _acc = {...j.accessories};
  late bool _powersOn = j.powersOn;
  late bool _water = j.waterDamage;
  late bool _consent = j.dataConsent;
  late bool _urgent = j.urgent;
  late DateTime? _promised = j.promisedAt;
  int? _warrantyOf;
  List<(SaleItem, DateTime, DateTime)> _warrantyLines = [];
  bool _saving = false;

  bool get _editing => j.id != null;

  @override
  void initState() {
    super.initState();
    _warrantyOf = j.warrantyOf;
    _start();
  }

  Future<void> _start() async {
    final b = widget.booking;
    final c = widget.customer ?? await Db.party(j.partyId ?? b?.partyId ?? -1);
    final v = widget.gadget ?? await Db.gadget(j.gadgetId ?? b?.gadgetId);
    final adv = j.staffId != null ? await Db.staffMember(j.staffId) : await defaultStaff();
    final mech = await Db.staffMember(j.techId);
    if (!mounted) return;
    setState(() {
      _customer = c ?? (v?.partyId == null ? null : Party(id: v!.partyId, kind: 'C', name: v.partyName ?? '', phone: v.partyPhone));
      _advisor = adv;
      _tech = mech;
    });
    if (v != null) await _setGadget(v);
  }

  Future<void> _setGadget(Gadget v) async {
    final w = v.id == null ? <(SaleItem, DateTime, DateTime)>[] : await Db.warrantyLines(v.id!);
    if (!mounted) return;
    setState(() {
      _gadget = v;
      _warrantyLines = w;
      _passcode.text = v.passcode ?? '';
      // Points that don't apply to this kind of device are dropped.
      _insp.removeWhere((k, _) => !inspectionPointsFor(v.type).contains(k));
    });
    if (_customer == null && v.partyId != null) {
      final c = await Db.party(v.partyId!);
      if (mounted) setState(() => _customer = c);
    }
  }

  Future<void> _pickCustomer() async {
    final p = await pickClient(context);
    if (p == null || p.id == null) return;
    setState(() => _customer = p);
    if (_gadget == null || _gadget!.partyId != p.id) {
      final devices = await Db.gadgets(partyId: p.id);
      if (devices.length == 1) {
        await _setGadget(devices.first);
      } else if (mounted) {
        setState(() => _gadget = null);
        await _pickGadget();
      }
    }
  }

  Future<void> _pickGadget() async {
    final v = await pickGadget(context, owner: _customer);
    if (v == null) return;
    // A device with no owner yet becomes this customer's.
    if (v.partyId == null && _customer?.id != null) {
      v
        ..partyId = _customer!.id
        ..partyName = _customer!.name;
      await Db.saveGadget(v);
    }
    await _setGadget(v);
  }

  Future<void> _pickPromised() async {
    final cur = _promised ?? promisedAt(DateTime.now(), urgent: _urgent);
    final d = await showDatePicker(
        context: context,
        initialDate: cur,
        firstDate: DateTime.now().subtract(const Duration(days: 1)),
        lastDate: DateTime.now().add(const Duration(days: 180)));
    if (d == null || !mounted) return;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(cur));
    if (t == null) return;
    setState(() => _promised = DateTime(d.year, d.month, d.day, t.hour, t.minute));
  }

  Future<void> _save() async {
    if (_saving) return;
    if (_customer?.id == null) {
      toast(context, tr('customer_required'));
      return;
    }
    if (_gadget?.id == null) {
      toast(context, tr('gadget_required'));
      return;
    }
    final battery = (parseNum(_battery.text) ?? 0).round().clamp(0, 100);
    if (!_consent && !_editing) {
      final ok = await confirm(context, tr('consent_missing'));
      if (!ok) return;
    }
    if (!_editing) {
      final open = await Db.jobs(gadgetId: _gadget!.id, statuses: Job.statuses.where((s) => s != 'delivered').toList());
      if (open.isNotEmpty && mounted) {
        final go = await confirm(context, tr('gadget_has_open_job').replaceAll('{job}', open.first.ticket));
        if (!mounted) return;
        if (go) {
          await Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => JobScreen(id: open.first.id!)));
        }
        return;
      }
    }
    setState(() => _saving = true);
    // The screen lock goes with the device, for the next time it comes in.
    if (_passcode.text.trim() != (_gadget!.passcode ?? '')) {
      _gadget!.passcode = _passcode.text.trim();
      await Db.saveGadget(_gadget!);
    }
    j
      ..partyId = _customer!.id
      ..partyName = _customer!.name
      ..partyPhone = _customer!.phone
      ..gadgetId = _gadget!.id
      ..serial = _gadget!.serial
      ..gadgetTitle = _gadget!.title
      ..gadgetType = _gadget!.type
      ..battery = battery
      ..accessories = [for (final a in accessoryItems) if (_acc.contains(a)) a]
      ..powersOn = _powersOn
      ..waterDamage = _water
      ..dataConsent = _consent
      ..complaint = _complaint.text.trim()
      ..condition = _body.text.trim()
      ..inspection = _insp
      ..shelf = _bay.text.trim()
      ..note = _note.text.trim()
      ..urgent = _urgent
      ..promisedAt = _promised ?? promisedAt(j.date, urgent: _urgent)
      ..staffId = _advisor?.id
      ..staffName = _advisor?.name
      ..techId = _tech?.id
      ..techName = _tech?.name
      ..warrantyOf = _warrantyOf;
    try {
      await Db.saveJob(j);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        toast(context, '$e');
      }
      return;
    }
    if (widget.booking?.id != null) {
      await Db.setAppointment(widget.booking!.id!, {'status': 'done', 'job_id': j.id, 'gadget_id': j.gadgetId});
      Db.appointmentsChanged.value++;
    }
    if (!mounted) return;
    if (_editing) {
      Navigator.pop(context, true);
      return;
    }
    try {
      if (app.printIntake && app.autoPrint) await printIntakeReceipt(j, track: await trackUrl(j), direct: true);
      if (app.printTags) await printDeviceLabel(j, direct: true);
    } catch (e) {
      if (mounted) toast(context, '${tr('print_failed')}: $e');
    }
    if (!mounted) return;
    await Navigator.pushReplacement(
        context, MaterialPageRoute(builder: (_) => JobScreen(id: j.id!, justOpened: true)), result: true);
  }

  Widget _inspection() {
    final cs = Theme.of(context).colorScheme;
    const colors = {'ok': Color(0xFF2E7D32), 'fault': Color(0xFFC62828), 'na': Color(0xFF78909C)};
    final points = inspectionPointsFor(_gadget?.type);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(Icons.fact_check_rounded, color: cs.primary),
            const SizedBox(width: 8),
            Expanded(child: Text(tr('inspection'), style: const TextStyle(fontWeight: FontWeight.bold))),
            TextButton(
              onPressed: () => setState(() {
                for (final p in points) {
                  _insp.putIfAbsent(p, () => 'ok');
                }
              }),
              child: Text(tr('all_ok')),
            ),
          ]),
          for (final p in points)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(children: [
                Expanded(child: Text(tr('insp_$p'))),
                for (final st in inspectionStates)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(start: 4),
                    child: ChoiceChip(
                      visualDensity: VisualDensity.compact,
                      showCheckmark: false,
                      label: Text(tr('insp_$st'), style: TextStyle(fontSize: 12, color: _insp[p] == st ? Colors.white : null)),
                      selectedColor: colors[st],
                      selected: _insp[p] == st,
                      onSelected: (on) => setState(() => on ? _insp[p] = st : _insp.remove(p)),
                    ),
                  ),
              ]),
            ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    const gap = SizedBox(height: 12, width: 12);
    final promised = _promised ?? promisedAt(j.date, urgent: _urgent);
    return Scaffold(
      appBar: BlueBar(
        title: Text(_editing ? '${tr('job_card')} #${j.ticket}' : tr('new_job')),
        actions: [IconButton(onPressed: _saving ? null : _save, icon: const Icon(Icons.check_rounded))],
      ),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        Card(
          color: _customer == null ? cs.secondaryContainer : null,
          child: ListTile(
            leading: const CircleAvatar(child: Icon(Icons.person_rounded)),
            title: Text(_customer?.name ?? tr('choose_client')),
            subtitle: Text(_customer == null ? tr('quick_customer') : clientLine(_customer!)),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: _pickCustomer,
          ),
        ),
        Card(
          color: _gadget == null ? cs.secondaryContainer : null,
          child: ListTile(
            leading: _gadget == null
                ? const CircleAvatar(child: Icon(Icons.devices_rounded))
                : CircleAvatar(child: Icon(gadgetIcons[_gadget!.type])),
            title: Text(_gadget == null ? tr('choose_gadget') : (_gadget!.title.isEmpty ? _gadget!.serial : _gadget!.title)),
            subtitle: _gadget == null
                ? Text(tr('choose_gadget_hint'))
                : Text([
                    if (_gadget!.serial.isNotEmpty) _gadget!.serial,
                    if ((_gadget!.color ?? '').isNotEmpty) _gadget!.color!,
                  ].join('  ·  ')),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: _pickGadget,
          ),
        ),
        if (_warrantyLines.isNotEmpty)
          Card(
            color: Colors.green.withValues(alpha: 0.08),
            child: SwitchListTile(
              secondary: const Icon(Icons.verified_user_rounded, color: Color(0xFF2E7D32)),
              title: Text(tr('warranty_comeback')),
              subtitle: Text(_warrantyLines.take(3).map((w) => w.$1.name).join('، ')),
              value: _warrantyOf != null,
              onChanged: (on) async {
                if (!on) {
                  setState(() => _warrantyOf = null);
                  return;
                }
                final last = await Db.jobs(gadgetId: _gadget!.id, statuses: ['delivered'], limit: 1);
                setState(() => _warrantyOf = last.isEmpty ? 0 : last.first.id);
              },
            ),
          ),
        gap,
        Row(children: [
          Expanded(
            child: TextField(
              controller: _passcode,
              decoration: InputDecoration(
                  labelText: tr('passcode'), hintText: tr('passcode_short'), prefixIcon: const Icon(Icons.lock_open_rounded)),
            ),
          ),
          gap,
          Expanded(
            child: TextField(
              controller: _bay,
              decoration: InputDecoration(
                  labelText: tr('shelf'), hintText: tr('shelf_hint'), prefixIcon: const Icon(Icons.shelves)),
            ),
          ),
        ]),
        gap,
        Card(
          child: Column(children: [
            SwitchListTile(
              secondary: Icon(Icons.power_settings_new_rounded, color: _powersOn ? const Color(0xFF2E7D32) : cs.error),
              title: Text(tr('powers_on')),
              value: _powersOn,
              onChanged: (v) => setState(() => _powersOn = v),
            ),
            SwitchListTile(
              secondary: Icon(Icons.water_drop_rounded, color: _water ? cs.error : null),
              title: Text(tr('water_damage')),
              value: _water,
              onChanged: (v) => setState(() => _water = v),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Row(children: [
                const Icon(Icons.battery_5_bar_rounded),
                const SizedBox(width: 12),
                Expanded(child: Text(tr('battery_health'))),
                SizedBox(width: 110, child: NumField(controller: _battery, label: '%')),
              ]),
            ),
          ]),
        ),
        gap,
        gap,
        TextField(
          controller: _complaint,
          maxLines: 3,
          minLines: 2,
          decoration: InputDecoration(labelText: tr('complaint'), hintText: tr('complaint_hint')),
        ),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 4, children: [
          for (final c in commonComplaints)
            ActionChip(
              visualDensity: VisualDensity.compact,
              label: Text(tr(c), style: const TextStyle(fontSize: 12)),
              onPressed: () {
                final t = _complaint.text.trim();
                if (t.contains(tr(c))) return;
                _complaint.text = t.isEmpty ? tr(c) : '$t، ${tr(c)}';
              },
            ),
        ]),
        gap,
        _inspection(),
        gap,
        TextField(
          controller: _body,
          maxLines: 2,
          decoration: InputDecoration(
              labelText: tr('condition'), hintText: tr('condition_hint'), prefixIcon: const Icon(Icons.broken_image_rounded)),
        ),
        gap,
        Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(Icons.cable_rounded, color: cs.primary),
                const SizedBox(width: 8),
                Text(tr('accessories'), style: const TextStyle(fontWeight: FontWeight.bold)),
              ]),
              const SizedBox(height: 8),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final a in accessoryItems)
                  FilterChip(
                    label: Text(tr('acc_$a')),
                    selected: _acc.contains(a),
                    onSelected: (on) => setState(() => on ? _acc.add(a) : _acc.remove(a)),
                  ),
              ]),
            ]),
          ),
        ),
        gap,
        Card(
          color: _consent ? null : cs.errorContainer.withValues(alpha: 0.35),
          child: CheckboxListTile(
            secondary: const Icon(Icons.sd_storage_rounded),
            title: Text(tr('data_consent')),
            subtitle: Text(tr('data_consent_hint')),
            value: _consent,
            onChanged: (v) => setState(() => _consent = v ?? false),
          ),
        ),
        gap,
        Card(
          child: Column(children: [
            SwitchListTile(
              secondary: Icon(Icons.bolt_rounded, color: _urgent ? Colors.orange.shade800 : null),
              title: Text(tr('urgent')),
              subtitle: Text(tr('urgent_hint')),
              value: _urgent,
              onChanged: (v) => setState(() {
                _urgent = v;
                if (!_editing) _promised = null;
              }),
            ),
            ListTile(
              leading: const Icon(Icons.event_available_rounded),
              title: Text(tr('promised_at')),
              subtitle: Text(app.dateTime(promised)),
              trailing: const Icon(Icons.edit_calendar_rounded),
              onTap: _pickPromised,
            ),
            if (app.multiStaff) ...[
              ListTile(
                leading: const Icon(Icons.support_agent_rounded),
                title: Text(tr('advisor')),
                subtitle: Text(_advisor?.name ?? tr('no_staff')),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () async {
                  final s = await pickStaff(context);
                  if (s != null) setState(() => _advisor = s.id == null ? null : s);
                },
              ),
              ListTile(
                leading: const Icon(Icons.engineering_rounded),
                title: Text(tr('tech')),
                subtitle: Text(_tech?.name ?? tr('no_staff')),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () async {
                  final s = await pickStaff(context, technicians: true);
                  if (s != null) setState(() => _tech = s.id == null ? null : s);
                },
              ),
            ],
          ]),
        ),
        gap,
        TextField(controller: _note, decoration: InputDecoration(labelText: tr('note'))),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: _saving ? null : _save,
          style: FilledButton.styleFrom(padding: const EdgeInsets.all(16)),
          icon: const Icon(Icons.check_circle_outline_rounded),
          label: Text(tr(_editing ? 'save' : 'check_in'), style: const TextStyle(fontSize: 18)),
        ),
      ]),
    );
  }
}
