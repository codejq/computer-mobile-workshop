import 'package:flutter/material.dart';

import '../app_state.dart';
import '../db.dart';
import '../models.dart';
import '../workshop.dart';
import '../widgets.dart';
import 'scanner.dart';
import 'units.dart';

/// An icon for an item on the price list, from its kind and name.
IconData productIcon(Product p) {
  final n = '${p.name} ${p.category ?? ''}'.toLowerCase();
  bool has(List<String> w) => w.any(n.contains);
  switch (p.kind) {
    case 'other':
      if (has(['deliver', 'pickup', 'توصيل', 'استلام'])) return Icons.local_shipping_rounded;
      if (has(['express', 'urgent', 'مستعجل'])) return Icons.bolt_rounded;
      return Icons.receipt_rounded;
    case 'device':
      if (has(['laptop', 'macbook', 'notebook', 'لابتوب'])) return Icons.laptop_chromebook_rounded;
      if (has(['ipad', 'tab', 'تابلت', 'ايباد', 'آيباد'])) return Icons.tablet_android_rounded;
      if (has(['watch', 'ساعة'])) return Icons.watch_rounded;
      if (has(['playstation', 'xbox', 'console', 'سوني', 'بلايستيشن'])) return Icons.sports_esports_rounded;
      return Icons.smartphone_rounded;
    case 'accessory':
      if (has(['charger', 'شاحن'])) return Icons.power_rounded;
      if (has(['cable', 'كيبل', 'سلك'])) return Icons.cable_rounded;
      if (has(['case', 'cover', 'كفر', 'جراب'])) return Icons.phone_iphone_rounded;
      if (has(['glass', 'protector', 'لاصق', 'حماية'])) return Icons.shield_rounded;
      if (has(['earbud', 'headphone', 'سماع'])) return Icons.headphones_rounded;
      if (has(['power bank', 'باور'])) return Icons.battery_charging_full_rounded;
      return Icons.shopping_bag_rounded;
    case 'labour':
      if (has(['diagnos', 'check', 'فحص'])) return Icons.troubleshoot_rounded;
      if (has(['screen', 'شاشة'])) return Icons.screenshot_monitor_rounded;
      if (has(['battery', 'بطارية'])) return Icons.battery_charging_full_rounded;
      if (has(['charging', 'port', 'شحن'])) return Icons.usb_rounded;
      if (has(['water', 'liquid', 'سوائل', 'ماء'])) return Icons.water_drop_rounded;
      if (has(['software', 'windows', 'flash', 'virus', 'برامج', 'ويندوز', 'تفليش', 'فيروس'])) return Icons.terminal_rounded;
      if (has(['data', 'backup', 'بيانات'])) return Icons.sd_storage_rounded;
      if (has(['board', 'solder', 'ic', 'بوردة', 'لحام', 'آيسي'])) return Icons.memory_rounded;
      if (has(['clean', 'تنظيف'])) return Icons.cleaning_services_rounded;
      if (has(['camera', 'كاميرا'])) return Icons.photo_camera_rounded;
      return Icons.build_rounded;
  }
  if (has(['screen', 'lcd', 'oled', 'شاشة'])) return Icons.screenshot_monitor_rounded;
  if (has(['battery', 'بطارية'])) return Icons.battery_charging_full_rounded;
  if (has(['port', 'flex', 'منفذ', 'فليكس'])) return Icons.usb_rounded;
  if (has(['ssd', 'hdd', 'هارد'])) return Icons.storage_rounded;
  if (has(['ram', 'رام'])) return Icons.memory_rounded;
  if (has(['camera', 'كاميرا'])) return Icons.photo_camera_rounded;
  if (has(['keyboard', 'كيبورد'])) return Icons.keyboard_rounded;
  return Icons.settings_rounded;
}

/// Chips to filter the price list by kind ([kinds]; null = all).
class KindChips extends StatelessWidget {
  const KindChips({super.key, required this.value, required this.onChanged, this.kinds = itemKinds});
  final String? value;
  final ValueChanged<String?> onChanged;
  final List<String> kinds;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Row(children: [
          for (final k in <String?>[null, ...kinds])
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: ChoiceChip(
                avatar: k == null ? null : Icon(kindIcons[k], size: 18),
                label: Text(k == null ? tr('all') : kindName(k)),
                selected: value == k,
                onSelected: (_) => onChanged(k),
              ),
            ),
        ]),
      );
}

class ProductsScreen extends StatefulWidget {
  const ProductsScreen({super.key, this.lowOnly = false});
  final bool lowOnly;

  @override
  State<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends State<ProductsScreen> {
  final _q = TextEditingController();
  List<Product> _items = [];
  List<String> _cats = [];
  String? _cat;
  String? _kind;
  late bool _low = widget.lowOnly;

  @override
  void initState() {
    super.initState();
    Db.productsChanged.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    Db.productsChanged.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final items = await Db.products(q: _q.text.trim(), category: _cat, lowOnly: _low, kind: _kind);
    final cats = await Db.categories();
    if (mounted) {
      setState(() {
        _items = items;
        _cats = cats;
      });
    }
  }

  Future<void> _edit([Product? p]) async {
    final saved = await Navigator.push<bool>(
        context, MaterialPageRoute(builder: (_) => ProductForm(product: p ?? Product(name: '', kind: _kind ?? 'part'))));
    if (saved == true) _load();
  }

  Future<void> _scan() async {
    final code = await scanBarcode(context);
    if (code == null || !mounted) return;
    final p = await Db.productByBarcode(code);
    if (!mounted) return;
    if (p != null) {
      _edit(p);
    } else {
      final saved = await Navigator.push<bool>(
          context, MaterialPageRoute(builder: (_) => ProductForm(product: Product(name: '', barcode: code))));
      if (saved == true) _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: BlueBar(
        title: Text(tr(_low ? 'low_stock' : 'products')),
        actions: [
          IconButton(
            tooltip: tr('low_stock'),
            icon: Icon(_low ? Icons.warning_rounded : Icons.warning_amber_rounded),
            onPressed: () {
              setState(() => _low = !_low);
              _load();
            },
          ),
          if (hasCameraScan)
            IconButton(tooltip: tr('scan'), icon: const Icon(Icons.qr_code_scanner_rounded), onPressed: _scan),
        ],
      ),
      floatingActionButton: FloatingActionButton(onPressed: () => _edit(), child: const Icon(Icons.add_rounded)),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
          child: TextField(
            controller: _q,
            decoration: InputDecoration(prefixIcon: const Icon(Icons.search_rounded), hintText: tr('search_part')),
            onChanged: (_) => _load(),
          ),
        ),
        KindChips(
          value: _kind,
          onChanged: (k) {
            setState(() => _kind = k);
            _load();
          },
        ),
        if (_cats.isNotEmpty)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Row(children: [
              for (final c in [null, ..._cats])
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: ChoiceChip(
                    label: Text(c ?? tr('all')),
                    selected: _cat == c,
                    onSelected: (_) {
                      setState(() => _cat = c);
                      _load();
                    },
                  ),
                ),
            ]),
          ),
        Expanded(
          child: _items.isEmpty
              ? const Empty(icon: Icons.build_circle_rounded)
              : ListView.separated(
                  padding: const EdgeInsets.only(bottom: 80),
                  itemCount: _items.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (_, i) {
                    final p = _items[i];
                    return ListTile(
                      onTap: () => _edit(p),
                      leading: CircleAvatar(child: Icon(productIcon(p), size: 20)),
                      title: Text(p.name),
                      subtitle: Text([
                        kindName(p.kind),
                        if ((p.category ?? '').isNotEmpty) p.category!,
                        if ((p.barcode ?? '').isNotEmpty) p.barcode!,
                        if ((p.brand ?? '').isNotEmpty) p.brand!,
                        if (p.isDevice) tr('cond_${p.condition}'),
                        if ((p.compat ?? '').isNotEmpty) '${tr('fits')} ${p.compat}',
                        if (p.isLabour && p.hours > 0) '${app.number(p.hours)} ${tr('hours')}',
                        if (p.warrantyDays > 0) '${tr('warranty')} ${warrantyText(p.warrantyDays)}',
                      ].join(' • ')),
                      trailing: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(app.money(p.isLabour ? labourPrice(p) : p.price), style: const TextStyle(fontWeight: FontWeight.bold)),
                          if (p.trackStock)
                            Text('${tr('stock')}: ${app.number(p.stock)} ${p.unit ?? ''}',
                                style: TextStyle(color: p.isLow ? Colors.orange.shade800 : cs.outline, fontSize: 12)),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ]),
    );
  }
}

const kindIcons = {
  'part': Icons.memory_rounded,
  'labour': Icons.build_rounded,
  'device': Icons.smartphone_rounded,
  'accessory': Icons.headphones_rounded,
  'other': Icons.receipt_rounded,
};

/// Kinds kept in stock.
bool stockedKind(String k) => k == 'part' || k == 'device' || k == 'accessory';

class ProductForm extends StatefulWidget {
  const ProductForm({super.key, this.product});
  final Product? product;

  @override
  State<ProductForm> createState() => _ProductFormState();
}

class _ProductFormState extends State<ProductForm> {
  final _form = GlobalKey<FormState>();
  late final Product p = widget.product ?? Product(name: '');
  late final _name = TextEditingController(text: p.name);
  late final _barcode = TextEditingController(text: p.barcode ?? '');
  late final _brand = TextEditingController(text: p.brand ?? '');
  late final _cat = TextEditingController(text: p.category ?? '');
  late final _price = TextEditingController(text: numText(p.price));
  late final _hours = TextEditingController(text: numText(p.hours));
  late final _cost = TextEditingController(text: numText(p.cost));
  late final _stock = TextEditingController(text: numText(p.stock));
  late final _unit = TextEditingController(text: p.unit ?? '');
  late final _low = TextEditingController(text: numText(p.lowStock));
  late final _wDays = TextEditingController(text: numText(p.warrantyDays));
  late final _compat = TextEditingController(text: p.compat ?? '');
  late String _kind = p.kind;
  late String _condition = p.condition;
  late bool _serialized = p.id == null ? p.kind == 'device' : p.serialized;
  late bool _track = p.id == null ? stockedKind(p.kind) : p.trackStock;
  List<String> _cats = [];

  @override
  void initState() {
    super.initState();
    Db.categories().then((c) => mounted ? setState(() => _cats = c) : null);
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final stocked = stockedKind(_kind);
    final serialized = _kind == 'device' && _serialized;
    p
      ..name = _name.text.trim()
      ..kind = _kind
      ..barcode = _barcode.text.trim()
      ..brand = stocked ? _brand.text.trim() : null
      ..category = _cat.text.trim()
      ..price = parseNum(_price.text) ?? 0
      ..hours = _kind == 'labour' ? parseNum(_hours.text) ?? 0 : 0
      ..cost = parseNum(_cost.text) ?? 0
      ..unit = _unit.text.trim()
      ..lowStock = stocked ? parseNum(_low.text) ?? 0 : 0
      ..trackStock = stocked && (_track || serialized)
      ..condition = _kind == 'device' ? _condition : 'new'
      ..serialized = serialized
      ..compat = _kind == 'part' || _kind == 'accessory' ? _compat.text.trim() : null
      ..warrantyDays = (parseNum(_wDays.text) ?? 0).round();
    // A device sold by IMEI counts its units; anything else, what is typed.
    if (!serialized) p.stock = stocked ? parseNum(_stock.text) ?? 0 : 0;
    if (p.barcode!.isNotEmpty) {
      final other = await Db.productByBarcode(p.barcode!);
      if (other != null && other.id != p.id) {
        if (mounted) toast(context, '${tr('barcode')}: ${other.name}');
        return;
      }
    }
    await Db.saveProduct(p);
    if (mounted) Navigator.pop(context, true);
  }

  Future<void> _delete() async {
    if (!await confirm(context, tr('confirm_delete'))) return;
    await Db.deleteProduct(p.id!);
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 12, width: 12);
    final part = stockedKind(_kind);
    final labour = _kind == 'labour';
    final device = _kind == 'device';
    final hours = parseNum(_hours.text) ?? 0;
    return Scaffold(
      appBar: BlueBar(
        title: Text(tr(p.id == null ? 'add_product' : 'edit_product')),
        actions: [if (p.id != null) IconButton(icon: const Icon(Icons.delete_outline_rounded), onPressed: _delete)],
      ),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final k in itemKinds)
              ChoiceChip(
                avatar: Icon(kindIcons[k], size: 18),
                label: Text(kindName(k)),
                selected: _kind == k,
                onSelected: (_) => setState(() {
                  _kind = k;
                  if (p.id == null) {
                    _track = stockedKind(k);
                    _serialized = k == 'device';
                  }
                }),
              ),
          ]),
          gap,
          TextFormField(
            controller: _name,
            autofocus: p.id == null,
            decoration: InputDecoration(labelText: tr(labour ? 'labour_name' : 'name')),
            validator: (v) => (v ?? '').trim().isEmpty ? tr('required') : null,
          ),
          gap,
          Row(children: [
            Expanded(
              child: TextFormField(
                controller: _barcode,
                decoration: InputDecoration(
                  labelText: tr(_kind == 'part' ? 'part_no' : 'barcode'),
                  suffixIcon: !hasCameraScan
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.qr_code_scanner_rounded),
                          onPressed: () async {
                            final c = await scanBarcode(context);
                            if (c != null) _barcode.text = c;
                          },
                        ),
                ),
              ),
            ),
            if (part) ...[
              gap,
              Expanded(child: TextFormField(controller: _brand, decoration: InputDecoration(labelText: tr('brand')))),
            ],
          ]),
          gap,
          Autocomplete<String>(
            initialValue: TextEditingValue(text: _cat.text),
            optionsBuilder: (v) => _cats.where((c) => c.contains(v.text)),
            onSelected: (v) => _cat.text = v,
            fieldViewBuilder: (context, ctl, focus, onSubmit) => TextFormField(
              controller: ctl,
              focusNode: focus,
              decoration: InputDecoration(labelText: tr('category')),
              onChanged: (v) => _cat.text = v,
            ),
          ),
          gap,
          if (labour) ...[
            Row(children: [
              Expanded(
                child: NumField(controller: _hours, label: tr('book_hours'), onChanged: (_) => setState(() {})),
              ),
              gap,
              Expanded(child: NumField(controller: _price, label: tr('fixed_price'))),
            ]),
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                tr('labour_price_hint')
                    .replaceAll('{rate}', app.money(app.labourRate))
                    .replaceAll('{amount}', app.money(r2(hours * app.labourRate))),
                style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.outline),
              ),
            ),
          ] else
            Row(children: [
              Expanded(child: NumField(controller: _price, label: tr('unit_price'), required: true)),
              gap,
              Expanded(child: NumField(controller: _cost, label: tr('cost'))),
            ]),
          gap,
          if (_kind == 'part' || _kind == 'accessory') ...[
            TextFormField(
              controller: _compat,
              decoration: InputDecoration(labelText: tr('fits_models'), hintText: 'iPhone 13, iPhone 13 Pro'),
            ),
            gap,
          ],
          if (device) ...[
            SegmentedButton<String>(
              segments: [
                for (final c in const ['new', 'used']) ButtonSegment(value: c, label: Text(tr('cond_$c'))),
              ],
              selected: {_condition},
              showSelectedIcon: false,
              onSelectionChanged: (v) => setState(() => _condition = v.first),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              secondary: const Icon(Icons.qr_code_2_rounded),
              title: Text(tr('serialized')),
              subtitle: Text(tr('serialized_hint')),
              value: _serialized,
              onChanged: (v) => setState(() => _serialized = v),
            ),
            if (_serialized && p.id != null)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.format_list_numbered_rounded),
                title: Text('${tr('units_in_stock')}: ${app.number(p.stock)}'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => UnitsScreen(product: p))),
              ),
          ],
          if (part && !(device && _serialized)) ...[
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              secondary: const Icon(Icons.inventory_2_rounded),
              title: Text(tr('track_stock')),
              value: _track,
              onChanged: (v) => setState(() => _track = v),
            ),
            if (_track) ...[
              Row(children: [
                Expanded(child: NumField(controller: _stock, label: tr('stock'))),
                gap,
                Expanded(child: TextFormField(controller: _unit, decoration: InputDecoration(labelText: tr('unit')))),
              ]),
              gap,
              NumField(controller: _low, label: tr('low_stock_alert')),
              gap,
            ],
          ],
          Text(tr('warranty'), style: TextStyle(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          NumField(controller: _wDays, label: tr('warranty_days')),
          const SizedBox(height: 6),
          Wrap(spacing: 6, children: [
            for (final d in const [0, 30, 90, 180, 365])
              ActionChip(
                label: Text(d == 0 ? tr('none') : warrantyText(d)),
                onPressed: () => setState(() => _wDays.text = numText(d)),
              ),
          ]),
          const SizedBox(height: 24),
          FilledButton.icon(onPressed: _save, icon: const Icon(Icons.check_rounded), label: Text(tr('save'))),
        ]),
      ),
    );
  }
}

/// Chooses an item from the price list: search by name, part number or
/// brand, filter by kind, or scan a part's barcode. Returns null when dismissed.
Future<Product?> pickProduct(BuildContext context, {String? kind, List<String> kinds = itemKinds}) =>
    showModalBottomSheet<Product>(
      context: context,
      isScrollControlled: true,
      builder: (_) => FractionallySizedBox(heightFactor: 0.9, child: _ProductPicker(kind: kind, kinds: kinds)),
    );

class _ProductPicker extends StatefulWidget {
  const _ProductPicker({this.kind, this.kinds = itemKinds});
  final String? kind;
  final List<String> kinds;

  @override
  State<_ProductPicker> createState() => _ProductPickerState();
}

class _ProductPickerState extends State<_ProductPicker> {
  final _q = TextEditingController();
  late String? _kind = widget.kind;
  List<Product> _items = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final items = await Db.products(q: _q.text.trim(), kind: _kind);
    if (mounted) setState(() => _items = [for (final p in items) if (widget.kinds.contains(p.kind)) p]);
  }

  Future<void> _byCode(String code) async {
    final p = await Db.productByBarcode(code.trim());
    if (!mounted) return;
    if (p == null) {
      toast(context, tr('not_found'));
    } else {
      Navigator.pop(context, p);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
        child: Row(children: [
          Expanded(
            child: TextField(
              controller: _q,
              autofocus: true,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search_rounded),
                hintText: tr('search_part'),
                suffixIcon: hasCameraScan
                    ? IconButton(
                        icon: const Icon(Icons.qr_code_scanner_rounded),
                        onPressed: () async {
                          final c = await scanBarcode(context);
                          if (c != null) _byCode(c);
                        },
                      )
                    : null,
              ),
              onChanged: (_) => _load(),
              // A USB scanner types the part number and presses Enter.
              onSubmitted: _byCode,
            ),
          ),
          const SizedBox(width: 8),
          IconButton.filledTonal(
            tooltip: tr('add_product'),
            icon: const Icon(Icons.add_rounded),
            onPressed: () async {
              final p = Product(name: _q.text.trim(), kind: _kind ?? 'part');
              final saved = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => ProductForm(product: p)));
              if (saved == true && p.id != null && context.mounted) Navigator.pop(context, p);
            },
          ),
        ]),
      ),
      KindChips(
        value: _kind,
        kinds: widget.kinds,
        onChanged: (k) {
          setState(() => _kind = k);
          _load();
        },
      ),
      Expanded(
        child: _items.isEmpty
            ? const Empty(icon: Icons.build_circle_rounded)
            : ListView.separated(
                itemCount: _items.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (_, i) {
                  final p = _items[i];
                  final out = p.trackStock && p.stock <= 0;
                  return ListTile(
                    leading: CircleAvatar(child: Icon(productIcon(p), size: 20)),
                    title: Text(p.name),
                    subtitle: Text([
                      if ((p.barcode ?? '').isNotEmpty) p.barcode!,
                      if ((p.brand ?? '').isNotEmpty) p.brand!,
                      if ((p.compat ?? '').isNotEmpty) '${tr('fits')} ${p.compat}',
                      if (p.isLabour && p.hours > 0) '${app.number(p.hours)} ${tr('hours')}',
                      if (p.trackStock) '${tr('stock')}: ${app.number(p.stock)}',
                    ].join(' • '), style: TextStyle(color: out ? cs.error : null)),
                    trailing: Text(app.money(p.isLabour ? labourPrice(p) : p.price),
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                    onTap: () => Navigator.pop(context, p),
                  );
                },
              ),
      ),
    ]);
  }
}
