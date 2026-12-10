import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api.dart';
import '../theme.dart';
import '../widgets.dart';

class DashboardScreen extends StatefulWidget {
  final Map<String, dynamic> biz;
  final ValueNotifier<int> tick;
  final bool isOwner;
  final VoidCallback onBizChanged;
  const DashboardScreen({
    super.key,
    required this.biz,
    required this.tick,
    required this.isOwner,
    required this.onBizChanged,
  });
  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  Map<String, dynamic>? _s;
  List _low = [];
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
      final now = DateTime.now();
      final start = DateTime(now.year, now.month, now.day);
      final end = start.add(const Duration(days: 1));
      final s = await db.rpc('get_daily_summary', params: {
        'p_from': start.toUtc().toIso8601String(),
        'p_to': end.toUtc().toIso8601String(),
      });
      final low = await db.rpc('get_low_stock_products');
      if (!mounted) return;
      setState(() {
        _s = Map<String, dynamic>.from(s as Map);
        _low = low as List;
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

  Future<void> _regenerate() async {
    final ok = await confirmDialog(
      context,
      'Create a new business code?',
      'The old code stops working immediately. Staff who are already signed in on approved devices keep working, but new devices will need the new code.',
      action: 'Create new code',
    );
    if (!ok) return;
    try {
      await db.rpc('regenerate_business_code');
      widget.onBizChanged();
      if (mounted) toast(context, 'New business code created.');
    } catch (e) {
      if (mounted) toast(context, friendly(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return EmptyState(icon: Icons.cloud_off, text: _error!);
    final s = _s!;
    final red = redOf(context);
    final gross = toNum(s['gross_profit']);
    final net = toNum(s['net_profit']);
    final by = Map<String, dynamic>.from(s['by_payment'] as Map? ?? {});
    final code = '${widget.biz['business_code']}';

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Today', style: Theme.of(context).textTheme.titleLarge),
          gap(8),
          Wrap(spacing: 12, runSpacing: 12, children: [
            _Stat('Sales (${s['sales_count']})', money(s['sales_total'], _cur), Icons.point_of_sale),
            _Stat('Expenses', money(s['expenses_total'], _cur), Icons.receipt_long),
            _Stat('Gross profit', money(gross, _cur), Icons.trending_up, alert: gross < 0),
            _Stat('Net profit', money(net, _cur), Icons.account_balance_wallet, alert: net < 0),
          ]),
          if (by.isNotEmpty) ...[
            gap(12),
            Wrap(spacing: 8, children: [
              for (final e in by.entries)
                Chip(label: Text('${e.key.replaceAll('_', ' ')}: ${money(e.value, _cur)}')),
            ]),
          ],
          gap(24),
          Text('Low stock', style: Theme.of(context).textTheme.titleLarge),
          gap(8),
          if (_low.isEmpty)
            const Card(
                child: ListTile(
                    leading: Icon(Icons.check_circle_outline), title: Text('All products are above their minimum.')))
          else
            Card(
              color: kRedTint,
              child: Column(children: [
                for (final p in _low)
                  ListTile(
                    leading: Icon(toNum(p['qty']) <= 0 ? Icons.error_outline : Icons.warning_amber,
                        color: red),
                    title: Text('${p['name']}'),
                    subtitle: Text('Minimum: ${fmtQty(p['low_stock_level'])}'),
                    trailing: Text('${fmtQty(p['qty'])} left',
                        style: TextStyle(fontWeight: FontWeight.bold, color: red)),
                  ),
              ]),
            ),
          gap(24),
          Text('Business code', style: Theme.of(context).textTheme.titleLarge),
          gap(8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Staff enter this code, with their username and PIN, in the Sales App.'),
                gap(8),
                Row(children: [
                  SelectableText(code,
                      style: Theme.of(context).textTheme.headlineMedium?.copyWith(letterSpacing: 3)),
                  IconButton(
                    tooltip: 'Copy',
                    icon: const Icon(Icons.copy),
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: code));
                      if (context.mounted) toast(context, 'Code copied');
                    },
                  ),
                ]),
                if (widget.isOwner)
                  TextButton.icon(
                      onPressed: _regenerate,
                      icon: const Icon(Icons.autorenew),
                      label: const Text('Create a new code')),
              ]),
            ),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final String label, value;
  final IconData icon;
  final bool alert; // true = shown in red (for example a loss)
  const _Stat(this.label, this.value, this.icon, {this.alert = false});

  @override
  Widget build(BuildContext context) {
    final red = redOf(context);
    return SizedBox(
      width: 230,
      child: Card(
        color: alert ? kRedTint : null,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(icon, size: 18, color: alert ? red : null),
              const SizedBox(width: 8),
              Flexible(child: Text(label)),
            ]),
            const SizedBox(height: 8),
            Text(value,
                style: Theme.of(context)
                    .textTheme
                    .titleLarge
                    ?.copyWith(fontWeight: FontWeight.bold, color: alert ? red : null)),
          ]),
        ),
      ),
    );
  }
}
