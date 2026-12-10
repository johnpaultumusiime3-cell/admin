import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../api.dart';
import '../widgets.dart';
import 'alerts_screen.dart';
import 'dashboard_screen.dart';
import 'products_screen.dart';
import 'staff_screen.dart';

/// Navigation shell: side rail on wide screens (Windows), bottom bar on phones.
/// Also listens to live database changes (new alerts, new device requests, new sales).
class HomeShell extends StatefulWidget {
  final Map<String, dynamic> admin;
  const HomeShell({super.key, required this.admin});
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;
  Map<String, dynamic>? _biz;
  String? _loadError;
  int _unread = 0, _pending = 0;
  final _tick = ValueNotifier<int>(0); // pages reload when this changes
  RealtimeChannel? _channel;

  @override
  void initState() {
    super.initState();
    _loadBiz();
    _refreshCounts();
    _subscribe();
  }

  @override
  void dispose() {
    if (_channel != null) db.removeChannel(_channel!);
    _tick.dispose();
    super.dispose();
  }

  Future<void> _loadBiz() async {
    try {
      final b = await db.from('businesses').select().maybeSingle();
      if (mounted) setState(() => _biz = b);
    } catch (e) {
      if (mounted) setState(() => _loadError = friendly(e));
    }
  }

  Future<void> _refreshCounts() async {
    try {
      final n = (await db.rpc('get_notifications',
          params: {'p_limit': 200, 'p_only_unread': true})) as List;
      final d = (await db.from('devices').select('id').eq('status', 'pending')) as List;
      if (mounted) {
        setState(() {
          _unread = n.length;
          _pending = d.length;
        });
      }
    } catch (_) {/* badges are optional */}
  }

  void _subscribe() {
    _channel = db
        .channel('admin-live')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'notifications',
          callback: (p) {
            _refreshCounts();
            _tick.value++;
            if (mounted) toast(context, '${p.newRecord['title'] ?? 'New alert'}');
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'devices',
          callback: (_) {
            _refreshCounts();
            _tick.value++;
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'sales',
          callback: (_) => _tick.value++,
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'expenses',
          callback: (_) => _tick.value++,
        )
        .subscribe();
  }

  @override
  Widget build(BuildContext context) {
    if (_loadError != null) {
      return Scaffold(body: EmptyState(icon: Icons.cloud_off, text: _loadError!));
    }
    if (_biz == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final biz = _biz!;
    final pages = <Widget>[
      DashboardScreen(
          biz: biz,
          tick: _tick,
          isOwner: widget.admin['role'] == 'owner',
          onBizChanged: _loadBiz),
      StaffScreen(tick: _tick, onChanged: _refreshCounts),
      ProductsScreen(biz: biz, tick: _tick),
      AlertsScreen(tick: _tick, onChanged: _refreshCounts),
    ];

    Widget badge(int n, Widget icon) =>
        Badge(isLabelVisible: n > 0, label: Text('$n'), child: icon);

    final destinations = <_Dest>[
      _Dest('Dashboard', const Icon(Icons.dashboard_outlined), const Icon(Icons.dashboard)),
      _Dest('Staff', badge(_pending, const Icon(Icons.people_outline)), badge(_pending, const Icon(Icons.people))),
      _Dest('Products', const Icon(Icons.inventory_2_outlined), const Icon(Icons.inventory_2)),
      _Dest('Alerts', badge(_unread, const Icon(Icons.notifications_outlined)),
          badge(_unread, const Icon(Icons.notifications))),
    ];

    final wide = MediaQuery.of(context).size.width >= 800;
    final body = IndexedStack(index: _index, children: pages);

    return Scaffold(
      appBar: AppBar(
        title: Text('${biz['name']}'),
        actions: [
          IconButton(
            tooltip: 'Sign out',
            icon: const Icon(Icons.logout),
            onPressed: () async {
              if (await confirmDialog(context, 'Sign out?', 'You will need to sign in again.',
                  action: 'Sign out')) {
                await db.auth.signOut();
              }
            },
          ),
        ],
      ),
      body: wide
          ? Row(children: [
              NavigationRail(
                selectedIndex: _index,
                labelType: NavigationRailLabelType.all,
                onDestinationSelected: (i) => setState(() => _index = i),
                destinations: [
                  for (final d in destinations)
                    NavigationRailDestination(icon: d.icon, selectedIcon: d.selectedIcon, label: Text(d.label)),
                ],
              ),
              const VerticalDivider(width: 1),
              Expanded(child: body),
            ])
          : body,
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex: _index,
              onDestinationSelected: (i) => setState(() => _index = i),
              destinations: [
                for (final d in destinations)
                  NavigationDestination(icon: d.icon, selectedIcon: d.selectedIcon, label: d.label),
              ],
            ),
    );
  }
}

class _Dest {
  final String label;
  final Widget icon, selectedIcon;
  _Dest(this.label, this.icon, this.selectedIcon);
}
