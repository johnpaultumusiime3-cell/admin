import 'package:flutter/material.dart';

import '../api.dart';
import '../theme.dart';
import '../widgets.dart';

class ProductsScreen extends StatefulWidget {
  final Map<String, dynamic> biz;
  final ValueNotifier<int> tick;
  const ProductsScreen({super.key, required this.biz, required this.tick});
  @override
  State<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends State<ProductsScreen> {
  List<Map<String, dynamic>> _products = [];
  final Map<String, double> _cost = {}, _stock = {};
  String _query = '';
  String? _error;
  bool _loading = true;

  String get _cur => '${widget.biz['currency']}';

  @override
  void initState() {
    super.initState();
    widget.tick.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    widget.tick.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final products = await db.from('products').select().order('name');
      final costs = await db.from('product_costs').select('product_id,cost_price');
      final stock = (await db.rpc('get_stock_levels')) as List;
      if (!mounted) return;
      setState(() {
        _products = List<Map<String, dynamic>>.from(products);
        _cost
          ..clear()
          ..addEntries(costs.map((c) => MapEntry('${c['product_id']}', toNum(c['cost_price']))));
        _stock
          ..clear()
          ..addEntries(stock.map((s) => MapEntry('${s['product_id']}', toNum(s['qty']))));
        _error = null;
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = friendly(e);
          _loading = false;
        });
      }
    }
  }

  double? _num(String t) => double.tryParse(t.trim().replaceAll(',', ''));

  Future<void> _edit([Map<String, dynamic>? p]) async {
    final isNew = p == null;
    final id = p?['id'] as String?;
    final name = TextEditingController(text: '${p?['name'] ?? ''}');
    final category = TextEditingController(text: '${p?['category'] ?? ''}');
    final sell = TextEditingController(text: isNew ? '' : '${toNum(p['sell_price'])}'.replaceAll(RegExp(r'\.0$'), ''));
    final cost = TextEditingController(
        text: isNew ? '' : '${_cost[id] ?? 0}'.replaceAll(RegExp(r'\.0$'), ''));
    final low = TextEditingController(
        text: isNew ? '0' : '${toNum(p['low_stock_level'])}'.replaceAll(RegExp(r'\.0$'), ''));
    final opening = TextEditingController();
    var track = isNew ? true : p['track_stock'] == true;
    var active = isNew ? true : p['is_active'] == true;

    final ok = await showSaveDialog(
      context,
      title: isNew ? 'Add product' : 'Edit product',
      fields: (set) => [
        TextField(controller: name, decoration: const InputDecoration(labelText: 'Product name')),
        gap(),
        TextField(controller: category, decoration: const InputDecoration(labelText: 'Category (optional)')),
        gap(),
        TextField(
            controller: sell,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: 'Selling price ($_cur)')),
        gap(),
        TextField(
            controller: cost,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
                labelText: 'Cost price ($_cur)', helperText: 'Only you can see this. It is used to work out profit.')),
        gap(),
        TextField(
            controller: low,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
                labelText: 'Minimum stock level', helperText: 'You get an alert when stock reaches this number.')),
        if (isNew) ...[
          gap(),
          TextField(
              controller: opening,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Opening stock (optional)')),
        ],
        SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Track stock'),
            value: track,
            onChanged: (v) => set(() => track = v)),
        SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Available for sale'),
            value: active,
            onChanged: (v) => set(() => active = v)),
      ],
      onSave: () async {
        final sp = _num(sell.text), cp = _num(cost.text), lv = _num(low.text) ?? 0;
        if (name.text.trim().isEmpty) throw Exception('Enter the product name.');
        if (sp == null || sp < 0) throw Exception('Enter a valid selling price.');
        if (cp == null || cp < 0) throw Exception('Enter a valid cost price.');
        final savedId = await db.rpc('save_product', params: {
          'p_name': name.text.trim(),
          'p_sell_price': sp,
          'p_cost_price': cp,
          if (id != null) 'p_id': id,
          'p_category': category.text.trim(),
          'p_track_stock': track,
          'p_low_stock_level': lv,
          'p_is_active': active,
        });
        final open = _num(opening.text);
        if (isNew && open != null && open > 0) {
          await db.rpc('adjust_stock',
              params: {'p_product_id': savedId, 'p_qty_change': open, 'p_reason': 'opening'});
        }
      },
    );
    if (ok) _load();
  }

  Future<void> _adjust(Map<String, dynamic> p) async {
    var mode = 'restock';
    final qty = TextEditingController(), note = TextEditingController();
    final ok = await showSaveDialog(
      context,
      title: 'Stock: ${p['name']}',
      fields: (set) => [
        Text('Now in stock: ${fmtQty(_stock['${p['id']}'] ?? 0)}'),
        gap(),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'restock', label: Text('Add stock')),
            ButtonSegment(value: 'adjustment', label: Text('Correction')),
          ],
          selected: {mode},
          onSelectionChanged: (s) => set(() => mode = s.first),
        ),
        gap(),
        TextField(
          controller: qty,
          keyboardType: TextInputType.numberWithOptions(decimal: true, signed: mode == 'adjustment'),
          decoration: InputDecoration(
              labelText: mode == 'restock' ? 'Quantity received' : 'Change (use - to reduce)'),
        ),
        gap(),
        TextField(controller: note, decoration: const InputDecoration(labelText: 'Note (optional)')),
      ],
      onSave: () async {
        final q = _num(qty.text);
        if (q == null || q == 0) throw Exception('Enter a quantity.');
        if (mode == 'restock' && q < 0) throw Exception('Quantity received must be positive.');
        await db.rpc('adjust_stock', params: {
          'p_product_id': p['id'],
          'p_qty_change': q,
          'p_reason': mode,
          'p_note': note.text.trim(),
        });
      },
    );
    if (ok) _load();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return EmptyState(icon: Icons.cloud_off, text: _error!);
    final red = redOf(context);
    final shown = _products
        .where((p) => '${p['name']}'.toLowerCase().contains(_query.toLowerCase()))
        .toList();

    return Scaffold(
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextField(
            onChanged: (v) => setState(() => _query = v),
            decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search), hintText: 'Search products', border: OutlineInputBorder()),
          ),
        ),
        Expanded(
          child: shown.isEmpty
              ? EmptyState(
                  icon: Icons.inventory_2_outlined,
                  text: _products.isEmpty
                      ? 'No products yet.\nTap "Add product" to create the first one.'
                      : 'No product matches your search.')
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView.separated(
                    padding: const EdgeInsets.only(bottom: 88),
                    itemCount: shown.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final p = shown[i];
                      final id = '${p['id']}';
                      final tracked = p['track_stock'] == true;
                      final qty = _stock[id] ?? 0;
                      final lowLevel = toNum(p['low_stock_level']);
                      final isLow = tracked && qty <= lowLevel;
                      return ListTile(
                        title: Text('${p['name']}${p['is_active'] == true ? '' : '  (hidden)'}'),
                        subtitle: Text(
                            'Sell ${money(p['sell_price'], _cur)} · Cost ${money(_cost[id] ?? 0, _cur)}'),
                        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                          Text(tracked ? '${fmtQty(qty)} in stock${isLow ? '  ·  LOW' : ''}' : 'Not tracked',
                              style: TextStyle(
                                  fontWeight: FontWeight.bold, color: isLow ? red : null)),
                          PopupMenuButton<String>(
                            onSelected: (v) => v == 'edit' ? _edit(p) : _adjust(p),
                            itemBuilder: (_) => [
                              const PopupMenuItem(value: 'edit', child: Text('Edit product')),
                              if (tracked) const PopupMenuItem(value: 'stock', child: Text('Add or correct stock')),
                            ],
                          ),
                        ]),
                      );
                    },
                  ),
                ),
        ),
      ]),
      floatingActionButton: FloatingActionButton.extended(
          onPressed: () => _edit(), icon: const Icon(Icons.add), label: const Text('Add product')),
    );
  }
}
