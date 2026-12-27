import 'package:flutter/material.dart';

import '../app_state.dart';
import '../db.dart';
import '../models.dart';
import '../print_docs.dart';
import '../widgets.dart';
import '../workshop.dart';
import 'clients.dart';
import 'gadgets.dart';
import 'invoice.dart';
import 'products.dart';
import 'scanner.dart';

/// Chooses one of [p]'s devices in stock by its IMEI or serial (scan or
/// type it), or receives a new one into stock. [except]: units already on
/// the invoice.
Future<StockUnit?> pickUnit(BuildContext context, Product p, {Set<int> except = const {}}) =>
    showModalBottomSheet<StockUnit>(
      context: context,
      isScrollControlled: true,
      builder: (_) => FractionallySizedBox(heightFactor: 0.85, child: _UnitPicker(product: p, except: except)),
    );

class _UnitPicker extends StatefulWidget {
  const _UnitPicker({required this.product, required this.except});
  final Product product;
  final Set<int> except;

  @override
  State<_UnitPicker> createState() => _UnitPickerState();
}

class _UnitPickerState extends State<_UnitPicker> {
  final _q = TextEditingController();
  List<StockUnit> _items = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final items = await Db.units(productId: widget.product.id, status: 'stock', q: _q.text.trim());
    if (mounted) setState(() => _items = [for (final u in items) if (!widget.except.contains(u.id)) u]);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(children: [
      ListTile(
        leading: Icon(productIcon(widget.product), color: cs.primary),
        title: Text(widget.product.name, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text(tr('choose_unit')),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
        child: Row(children: [
          Expanded(
            child: TextField(
              controller: _q,
              autofocus: !hasCameraScan,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search_rounded),
                hintText: tr('search_imei'),
                suffixIcon: hasCameraScan
                    ? IconButton(
                        icon: const Icon(Icons.qr_code_scanner_rounded),
                        onPressed: () async {
                          final c = await scanBarcode(context);
                          if (c != null) {
                            _q.text = c;
                            await _load();
                            if (_items.length == 1 && context.mounted) Navigator.pop(context, _items.first);
                          }
                        },
                      )
                    : null,
              ),
              onChanged: (_) => _load(),
              onSubmitted: (_) async {
                await _load();
                if (_items.length == 1 && context.mounted) Navigator.pop(context, _items.first);
              },
            ),
          ),
          const SizedBox(width: 8),
          IconButton.filledTonal(
            tooltip: tr('receive_unit'),
            icon: const Icon(Icons.add_rounded),
            onPressed: () async {
              final u = await editUnit(context, widget.product, StockUnit(serial: _q.text.trim(), cost: widget.product.cost));
              if (u != null && context.mounted) Navigator.pop(context, u);
            },
          ),
        ]),
      ),
      Expanded(
        child: _items.isEmpty
            ? Empty(icon: Icons.qr_code_2_rounded, message: tr('no_units'))
            : ListView(children: [for (final u in _items) _UnitTile(u, onTap: () => Navigator.pop(context, u))]),
      ),
    ]);
  }
}

class _UnitTile extends StatelessWidget {
  const _UnitTile(this.u, {this.onTap, this.showProduct = false});
  final StockUnit u;
  final VoidCallback? onTap;
  final bool showProduct;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final color = switch (u.status) {
      'sold' => cs.outline,
      'reserved' => Colors.orange.shade800,
      _ => const Color(0xFF2E7D32),
    };
    return ListTile(
      onTap: onTap,
      leading: CircleAvatar(
        backgroundColor: color.withValues(alpha: 0.12),
        child: Text(u.condition == 'used' ? (u.grade ?? 'U') : 'N', style: TextStyle(color: color, fontWeight: FontWeight.bold)),
      ),
      title: Text(showProduct ? (u.productName ?? u.serial) : u.serial,
          textDirection: showProduct ? null : TextDirection.ltr, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text([
        if (showProduct) u.serial,
        tr('cond_${u.condition}'),
        if (u.battery > 0) '${tr('battery_health')} ${u.battery}%',
        if ((u.color ?? '').isNotEmpty) u.color!,
        tr('us_${u.status}'),
      ].join('  ·  ')),
      trailing: Text(app.money(u.cost), style: TextStyle(color: cs.outline)),
    );
  }
}

/// Adds a device unit to stock, or edits one. Returns the saved unit.
Future<StockUnit?> editUnit(BuildContext context, Product p, StockUnit u) =>
    Navigator.push<StockUnit>(context, MaterialPageRoute(builder: (_) => _UnitForm(product: p, unit: u)));

class _UnitForm extends StatefulWidget {
  const _UnitForm({required this.product, required this.unit});
  final Product product;
  final StockUnit unit;

  @override
  State<_UnitForm> createState() => _UnitFormState();
}

class _UnitFormState extends State<_UnitForm> {
  final _form = GlobalKey<FormState>();
  StockUnit get u => widget.unit;
  late final _serial = TextEditingController(text: u.serial);
  late final _imei2 = TextEditingController(text: u.imei2 ?? '');
  late final _cost = TextEditingController(text: numText(u.cost));
  late final _battery = TextEditingController(text: numText(u.battery));
  late final _color = TextEditingController(text: u.color ?? '');
  late final _note = TextEditingController(text: u.note ?? '');
  late String _condition = u.id == null ? widget.product.condition : u.condition;
  late String? _grade = u.grade;

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final other = await Db.unitBySerial(_serial.text, status: 'stock');
    if (other != null && other.id != u.id && mounted) {
      toast(context, tr('unit_exists').replaceAll('{name}', other.productName ?? ''));
      return;
    }
    u
      ..productId = widget.product.id
      ..serial = _serial.text.trim().toUpperCase()
      ..imei2 = _imei2.text.trim()
      ..cost = parseNum(_cost.text) ?? 0
      ..battery = (parseNum(_battery.text) ?? 0).round().clamp(0, 100)
      ..color = _color.text.trim()
      ..note = _note.text.trim()
      ..condition = _condition
      ..grade = _condition == 'used' ? _grade : null;
    if (u.id == null) {
      await Db.addUnit(u);
    } else {
      await Db.saveUnit(u);
    }
    if (mounted) Navigator.pop(context, u);
  }

  String? _checkImei(String? x) {
    final t = (x ?? '').replaceAll(RegExp(r'[\s\-]'), '');
    if (t.isEmpty) return x == _serial.text ? tr('required') : null;
    if (RegExp(r'^\d{15}$').hasMatch(t) && !validImei(t)) return tr('bad_imei');
    return null;
  }

  Widget _scan(TextEditingController c, String label) => TextFormField(
        controller: c,
        autofocus: c == _serial && c.text.isEmpty,
        textCapitalization: TextCapitalization.characters,
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: const Icon(Icons.qr_code_2_rounded),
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
      appBar: BlueBar(title: Text(widget.product.name)),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          _scan(_serial, tr('imei_or_serial')),
          gap,
          _scan(_imei2, tr('imei2')),
          gap,
          SegmentedButton<String>(
            segments: [for (final c in const ['new', 'used']) ButtonSegment(value: c, label: Text(tr('cond_$c')))],
            selected: {_condition},
            showSelectedIcon: false,
            onSelectionChanged: (v) => setState(() => _condition = v.first),
          ),
          if (_condition == 'used') ...[
            gap,
            Wrap(spacing: 8, children: [
              for (final g in StockUnit.grades)
                ChoiceChip(
                  label: Text('${tr('grade')} $g · ${tr('grade_$g')}'),
                  selected: _grade == g,
                  onSelected: (on) => setState(() => _grade = on ? g : null),
                ),
            ]),
          ],
          gap,
          Row(children: [
            Expanded(child: NumField(controller: _cost, label: tr('cost'))),
            gap,
            Expanded(child: NumField(controller: _battery, label: '${tr('battery_health')} %')),
          ]),
          gap,
          TextFormField(controller: _color, decoration: InputDecoration(labelText: tr('color'))),
          gap,
          TextFormField(controller: _note, decoration: InputDecoration(labelText: tr('note'))),
          const SizedBox(height: 24),
          FilledButton.icon(onPressed: _save, icon: const Icon(Icons.check_rounded), label: Text(tr('save'))),
        ]),
      ),
    );
  }
}

/// Devices for sale by IMEI or serial: one product's units, or every
/// unit with an IMEI lookup across stock, sales and repairs.
class UnitsScreen extends StatefulWidget {
  const UnitsScreen({super.key, this.product});
  final Product? product;

  @override
  State<UnitsScreen> createState() => _UnitsScreenState();
}

class _UnitsScreenState extends State<UnitsScreen> {
  final _q = TextEditingController();
  String? _status = 'stock';
  List<StockUnit>? _items;
  List<Gadget> _repairs = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final q = _q.text.trim();
    final items = await Db.units(productId: widget.product?.id, status: q.isEmpty ? _status : null, q: q);
    final repairs = widget.product == null && q.length >= 4 ? await Db.gadgets(q: q, limit: 20) : <Gadget>[];
    if (mounted) {
      setState(() {
        _items = items;
        _repairs = repairs;
      });
    }
  }

  Future<void> _open(StockUnit u) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => UnitScreen(id: u.id!)));
    _load();
  }

  Future<void> _add() async {
    var p = widget.product;
    p ??= await pickProduct(context, kind: 'device', kinds: const ['device']);
    if (p == null || !mounted) return;
    if (!p.serialized) {
      p
        ..serialized = true
        ..trackStock = true;
      await Db.saveProduct(p);
      if (!mounted) return;
    }
    await editUnit(context, p, StockUnit(serial: '', cost: p.cost, condition: p.condition));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return Scaffold(
      appBar: BlueBar(title: Text(widget.product?.name ?? tr('imei_stock'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        icon: const Icon(Icons.add_rounded),
        label: Text(tr('receive_unit')),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: TextField(
            controller: _q,
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search_rounded),
              hintText: tr('search_imei'),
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
        if (_q.text.trim().isEmpty)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(children: [
              for (final s in const ['stock', 'sold', null])
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: ChoiceChip(
                    label: Text(s == null ? tr('all') : tr('us_$s')),
                    selected: _status == s,
                    onSelected: (_) {
                      setState(() => _status = s);
                      _load();
                    },
                  ),
                ),
            ]),
          ),
        Expanded(
          child: items == null
              ? const Center(child: CircularProgressIndicator())
              : items.isEmpty && _repairs.isEmpty
                  ? Empty(icon: Icons.qr_code_2_rounded, message: tr('no_units'))
                  : ListView(padding: const EdgeInsets.only(bottom: 88), children: [
                      for (final u in items) _UnitTile(u, showProduct: widget.product == null, onTap: () => _open(u)),
                      if (_repairs.isNotEmpty) ...[
                        SectionTitle(tr('in_repairs')),
                        for (final g in _repairs)
                          ListTile(
                            leading: Icon(gadgetIcons[g.type]),
                            title: Text(g.title.isEmpty ? g.serial : g.title),
                            subtitle: Text([g.serial, if ((g.partyName ?? '').isNotEmpty) g.partyName!].join('  ·  ')),
                            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => GadgetScreen(id: g.id!))),
                          ),
                      ],
                    ]),
        ),
      ]),
    );
  }
}

/// One device unit: where it came from, what it cost, and the invoice and
/// warranty when it was sold.
class UnitScreen extends StatefulWidget {
  const UnitScreen({super.key, required this.id});
  final int id;

  @override
  State<UnitScreen> createState() => _UnitScreenState();
}

class _UnitScreenState extends State<UnitScreen> {
  StockUnit? _u;
  Product? _p;
  (SaleItem, DateTime)? _sold;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final u = await Db.unit(widget.id);
    if (u == null) return;
    final p = (await Db.products(kind: 'device')).where((x) => x.id == u.productId).firstOrNull;
    final sold = u.saleId == null ? null : await Db.unitSaleLine(u.id!);
    if (mounted) {
      setState(() {
        _u = u;
        _p = p;
        _sold = sold;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final u = _u;
    final cs = Theme.of(context).colorScheme;
    if (u == null) return Scaffold(appBar: BlueBar(), body: const Center(child: CircularProgressIndicator()));
    final sold = _sold;
    final until = sold == null || sold.$1.warrantyDays <= 0 ? null : Db.warrantyEnd(sold.$2, sold.$1.warrantyDays);
    return Scaffold(
      appBar: BlueBar(
        title: Text(u.productName ?? u.serial),
        actions: [
          if (u.inStock && _p != null)
            IconButton(
              tooltip: tr('edit'),
              icon: const Icon(Icons.edit_rounded),
              onPressed: () async {
                await editUnit(context, _p!, u);
                _load();
              },
            ),
          if (u.inStock)
            IconButton(
              tooltip: tr('remove_unit'),
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: () async {
                if (!await confirm(context, tr('remove_unit_confirm'))) return;
                await Db.removeUnit(u.id!);
                if (context.mounted) Navigator.pop(context);
              },
            ),
        ],
      ),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SerialChip(u.serial, big: true, type: 'phone'),
              const SizedBox(height: 12),
              if ((u.imei2 ?? '').isNotEmpty) KV(tr('imei2'), u.imei2!),
              KV(tr('condition'), [tr('cond_${u.condition}'), if ((u.grade ?? '').isNotEmpty) '${tr('grade')} ${u.grade}'].join(' · ')),
              if (u.battery > 0) KV(tr('battery_health'), '${u.battery}%'),
              if ((u.color ?? '').isNotEmpty) KV(tr('color'), u.color!),
              KV(tr('status'), tr('us_${u.status}'), bold: true, color: u.inStock ? const Color(0xFF2E7D32) : null),
              KV(tr('cost'), app.money(u.cost)),
              KV(tr('received_on'), app.date(u.dateIn)),
              KV(tr('bought_from'), [tr('src_${u.source}'), if ((u.partyName ?? '').isNotEmpty) u.partyName!].join(' · ')),
              if ((u.note ?? '').isNotEmpty) KV(tr('note'), u.note!),
            ]),
          ),
        ),
        if (sold != null)
          Card(
            child: ListTile(
              leading: const Icon(Icons.receipt_long_rounded),
              title: Text('${tr('invoice')} #${ticketOf(u.saleId)}  ·  ${app.date(sold.$2)}'),
              subtitle: Text([
                app.money(sold.$1.price),
                if (until != null) '${tr('warranty')} ${warrantyText(sold.$1.warrantyDays)} · ${tr('until')} ${app.date(until)}',
              ].join('  ·  ')),
              trailing: until != null && !DateTime.now().isAfter(until)
                  ? const Icon(Icons.verified_user_rounded, color: Color(0xFF2E7D32))
                  : Icon(Icons.chevron_right_rounded, color: cs.outline),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => InvoiceScreen(id: u.saleId!))),
            ),
          ),
      ]),
    );
  }
}

/// Buys a used phone, laptop or other device from a customer: the seller
/// and their ID, the device and its checks, the price, and whether it is
/// paid in cash or as credit for their next purchase (a trade-in). The
/// device goes into stock for sale, and a receipt prints for the seller.
class BuyUsedScreen extends StatefulWidget {
  const BuyUsedScreen({super.key, this.seller});
  final Party? seller;

  @override
  State<BuyUsedScreen> createState() => _BuyUsedScreenState();
}

class _BuyUsedScreenState extends State<BuyUsedScreen> {
  final _form = GlobalKey<FormState>();
  late Party? _seller = widget.seller;
  final _idNo = TextEditingController();
  final _brand = TextEditingController();
  final _model = TextEditingController();
  final _storage = TextEditingController();
  final _color = TextEditingController();
  final _serial = TextEditingController();
  final _battery = TextEditingController();
  final _price = TextEditingController();
  final _sellPrice = TextEditingController();
  final _note = TextEditingController();
  String _type = 'phone';
  String? _grade = 'B';
  String _method = 'cash';
  final _checks = <String>{};
  bool _saving = false;

  /// What the shop checks before buying a used device.
  static const checks = ['chk_locks_off', 'chk_reset', 'chk_imei_clean', 'chk_tested'];

  @override
  void initState() {
    super.initState();
    _idNo.text = widget.seller?.idNo ?? '';
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    if (_seller == null) {
      toast(context, tr('seller_required'));
      return;
    }
    if (_checks.length < checks.length && !await confirm(context, tr('checks_missing'))) return;
    final serial = _serial.text.trim().toUpperCase();
    final known = await Db.unitBySerial(serial, status: 'stock');
    if (known != null && mounted) {
      toast(context, tr('unit_exists').replaceAll('{name}', known.productName ?? ''));
      return;
    }
    setState(() => _saving = true);
    final name = [_brand.text.trim(), _model.text.trim(), _storage.text.trim()].where((x) => x.isNotEmpty).join(' ');
    final usedName = '$name (${tr('cond_used')})';
    // The same model bought before is the same product on the price list.
    final same = (await Db.products(q: usedName, kind: 'device')).where((x) => x.name == usedName).firstOrNull;
    final price = parseNum(_price.text) ?? 0;
    final product = same ??
        Product(
          name: usedName,
          kind: 'device',
          brand: _brand.text.trim(),
          category: tr('used_devices'),
          price: parseNum(_sellPrice.text) ?? 0,
          cost: price,
          condition: 'used',
          serialized: true,
          trackStock: true,
          warrantyDays: app.usedWarrantyDays,
        );
    if (same != null && (parseNum(_sellPrice.text) ?? 0) > 0) {
      same.price = parseNum(_sellPrice.text)!;
      await Db.saveProduct(same);
    }
    if (_idNo.text.trim() != (_seller!.idNo ?? '')) {
      _seller!.idNo = _idNo.text.trim();
      await Db.saveParty(_seller!);
    }
    final unit = StockUnit(
      serial: serial,
      grade: _grade,
      battery: (parseNum(_battery.text) ?? 0).round().clamp(0, 100),
      color: _color.text.trim(),
      note: [
        for (final c in checks) if (_checks.contains(c)) tr(c),
        if (_note.text.trim().isNotEmpty) _note.text.trim(),
      ].join(' · '),
    );
    try {
      await Db.buyUsed(seller: _seller!, product: product, unit: unit, price: price, method: _method);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        toast(context, '$e');
      }
      return;
    }
    if (!mounted) return;
    try {
      await printBuyReceipt(seller: _seller!, product: product, unit: unit, price: price, method: _method, type: _type);
    } catch (e) {
      if (mounted) toast(context, '${tr('print_failed')}: $e');
    }
    if (mounted) {
      toast(context, tr('bought_saved'));
      Navigator.pop(context, true);
    }
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 12, width: 12);
    final cs = Theme.of(context).colorScheme;
    final imei = _type == 'phone' || _type == 'tablet' || _type == 'watch';
    return Scaffold(
      appBar: BlueBar(title: Text(tr('buy_used'))),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          Card(
            margin: EdgeInsets.zero,
            color: _seller == null ? cs.secondaryContainer : null,
            child: ListTile(
              leading: const Icon(Icons.person_rounded),
              title: Text(_seller?.name ?? tr('choose_seller')),
              subtitle: Text(_seller == null ? tr('seller_hint') : clientLine(_seller!)),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () async {
                final p = await pickClient(context);
                if (p != null && p.id != null) {
                  setState(() {
                    _seller = p;
                    _idNo.text = p.idNo ?? '';
                  });
                }
              },
            ),
          ),
          gap,
          TextFormField(
            controller: _idNo,
            decoration: InputDecoration(labelText: tr('id_no'), prefixIcon: const Icon(Icons.badge_rounded)),
            validator: (x) => (x ?? '').trim().isEmpty ? tr('required') : null,
          ),
          gap,
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final t in const ['phone', 'tablet', 'laptop', 'watch', 'console', 'other'])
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
                optionsBuilder: (x) => x.text.isEmpty
                    ? const []
                    : commonBrands.where((m) => m.toLowerCase().startsWith(x.text.toLowerCase())),
                onSelected: (x) => _brand.text = x,
                fieldViewBuilder: (context, ctl, focus, onSubmit) => TextFormField(
                  controller: ctl,
                  focusNode: focus,
                  decoration: InputDecoration(labelText: tr('brand')),
                  onChanged: (x) => _brand.text = x,
                  validator: (x) => (x ?? '').trim().isEmpty ? tr('required') : null,
                ),
              ),
            ),
            gap,
            Expanded(
              child: TextFormField(
                controller: _model,
                decoration: InputDecoration(labelText: tr('model')),
                validator: (x) => (x ?? '').trim().isEmpty ? tr('required') : null,
              ),
            ),
          ]),
          gap,
          Row(children: [
            Expanded(child: TextFormField(controller: _storage, decoration: InputDecoration(labelText: tr('storage')))),
            gap,
            Expanded(child: TextFormField(controller: _color, decoration: InputDecoration(labelText: tr('color')))),
          ]),
          gap,
          TextFormField(
            controller: _serial,
            textCapitalization: TextCapitalization.characters,
            decoration: InputDecoration(
              labelText: tr(imei ? 'imei' : 'serial_no'),
              prefixIcon: const Icon(Icons.qr_code_2_rounded),
              suffixIcon: hasCameraScan
                  ? IconButton(
                      icon: const Icon(Icons.qr_code_scanner_rounded),
                      onPressed: () async {
                        final s = await scanBarcode(context);
                        if (s != null) setState(() => _serial.text = s.trim());
                      },
                    )
                  : null,
            ),
            validator: (x) {
              final t = (x ?? '').replaceAll(RegExp(r'[\s\-]'), '');
              if (t.isEmpty) return tr('required');
              if (imei && RegExp(r'^\d+$').hasMatch(t) && !validImei(t)) return tr('bad_imei');
              return null;
            },
          ),
          gap,
          Wrap(spacing: 8, children: [
            for (final g in StockUnit.grades)
              ChoiceChip(
                label: Text('${tr('grade')} $g · ${tr('grade_$g')}'),
                selected: _grade == g,
                onSelected: (on) => setState(() => _grade = on ? g : null),
              ),
          ]),
          gap,
          NumField(controller: _battery, label: '${tr('battery_health')} %'),
          gap,
          Card(
            margin: EdgeInsets.zero,
            child: Column(children: [
              for (final c in checks)
                CheckboxListTile(
                  dense: true,
                  title: Text(tr(c)),
                  value: _checks.contains(c),
                  onChanged: (v) => setState(() => v == true ? _checks.add(c) : _checks.remove(c)),
                ),
            ]),
          ),
          gap,
          Row(children: [
            Expanded(child: NumField(controller: _price, label: tr('buy_price'), required: true)),
            gap,
            Expanded(child: NumField(controller: _sellPrice, label: tr('sell_price'))),
          ]),
          gap,
          SegmentedButton<String>(
            segments: [
              ButtonSegment(value: 'cash', label: Text(tr('cash'))),
              ButtonSegment(value: 'transfer', label: Text(tr('transfer'))),
              ButtonSegment(value: 'tradein', icon: const Icon(Icons.swap_horiz_rounded), label: Text(tr('as_credit'))),
            ],
            selected: {_method},
            showSelectedIcon: false,
            onSelectionChanged: (v) => setState(() => _method = v.first),
          ),
          if (_method == 'tradein')
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(tr('tradein_hint'), style: TextStyle(fontSize: 12, color: cs.outline)),
            ),
          gap,
          TextFormField(controller: _note, decoration: InputDecoration(labelText: tr('note'))),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: _saving ? null : _save,
            style: FilledButton.styleFrom(padding: const EdgeInsets.all(16)),
            icon: const Icon(Icons.check_circle_outline_rounded),
            label: Text(tr('buy_and_print'), style: const TextStyle(fontSize: 17)),
          ),
        ]),
      ),
    );
  }
}
