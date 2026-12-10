import 'package:flutter/material.dart';

import '../api.dart';
import '../theme.dart';
import '../widgets.dart';

class AlertsScreen extends StatefulWidget {
  final ValueNotifier<int> tick;
  final VoidCallback onChanged;
  const AlertsScreen({super.key, required this.tick, required this.onChanged});
  @override
  State<AlertsScreen> createState() => _AlertsScreenState();
}

class _AlertsScreenState extends State<AlertsScreen> {
  List _items = [];
  bool _loading = true;
  String? _error;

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
      final r = await db.rpc('get_notifications', params: {'p_limit': 100});
      if (mounted) {
        setState(() {
          _items = r as List;
          _error = null;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = friendly(e);
          _loading = false;
        });
      }
    }
  }

  Future<void> _markAll() async {
    try {
      await db.rpc('mark_notifications_read');
      await _load();
      widget.onChanged();
    } catch (e) {
      if (mounted) toast(context, friendly(e));
    }
  }

  IconData _icon(String t) => switch (t) {
        'low_stock' => Icons.warning_amber,
        'out_of_stock' => Icons.error_outline,
        'sale' => Icons.point_of_sale,
        'expense' => Icons.receipt_long,
        'device_pending' => Icons.devices,
        _ => Icons.notifications,
      };

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return EmptyState(icon: Icons.cloud_off, text: _error!);
    final scheme = Theme.of(context).colorScheme;
    final hasUnread = _items.any((n) => n['is_read'] != true);

    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: Row(children: [
          Text('Alerts', style: Theme.of(context).textTheme.titleLarge),
          const Spacer(),
          TextButton.icon(
              onPressed: hasUnread ? _markAll : null,
              icon: const Icon(Icons.done_all),
              label: const Text('Mark all read')),
        ]),
      ),
      Expanded(
        child: _items.isEmpty
            ? const EmptyState(
                icon: Icons.notifications_none,
                text: 'No alerts yet. Low-stock warnings will appear here.')
            : RefreshIndicator(
                onRefresh: _load,
                child: ListView.separated(
                  itemCount: _items.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (_, i) {
                    final n = _items[i];
                    final unread = n['is_read'] != true;
                    final warn = n['type'] == 'low_stock' || n['type'] == 'out_of_stock';
                    return ListTile(
                      leading: Icon(_icon('${n['type']}'), color: warn ? redOf(context) : scheme.primary),
                      title: Text('${n['title']}',
                          style: TextStyle(fontWeight: unread ? FontWeight.bold : FontWeight.normal)),
                      subtitle: Text('${n['body']}\n${fmtWhen(n['created_at'])}'),
                      isThreeLine: true,
                      trailing: unread
                          ? Icon(Icons.circle, size: 10, color: scheme.primary)
                          : null,
                    );
                  },
                ),
              ),
      ),
    ]);
  }
}
