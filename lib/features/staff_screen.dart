import 'package:flutter/material.dart';

import '../api.dart';
import '../widgets.dart';

/// Two tabs: Staff (sales users) and Devices (approve / revoke).
class StaffScreen extends StatefulWidget {
  final ValueNotifier<int> tick;
  final VoidCallback onChanged;
  const StaffScreen({super.key, required this.tick, required this.onChanged});
  @override
  State<StaffScreen> createState() => _StaffScreenState();
}

class _StaffScreenState extends State<StaffScreen> {
  List _staff = [], _devices = [];
  String? _branchId, _error;
  bool _loading = true;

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
      final staff = await db
          .from('sales_users')
          .select('id,display_name,username,status,permissions,last_login_at')
          .order('display_name');
      final devices = await db
          .from('devices')
          .select('id,sales_user_id,device_name,platform,status,requested_at,last_seen_at')
          .order('requested_at', ascending: false);
      final branches = await db.from('branches').select('id').order('created_at').limit(1);
      if (!mounted) return;
      setState(() {
        _staff = staff;
        _devices = devices;
        _branchId = branches.isEmpty ? null : '${branches.first['id']}';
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

  String _staffName(dynamic id) {
    for (final s in _staff) {
      if (s['id'] == id) return '${s['display_name']}';
    }
    return 'Unknown user';
  }

  List<Widget> _permissionSwitches(StateSetter set, Map<String, bool> p) => [
        SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Can give discounts'),
            value: p['can_discount']!,
            onChanged: (v) => set(() => p['can_discount'] = v)),
        SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Can record expenses'),
            value: p['can_record_expense']!,
            onChanged: (v) => set(() => p['can_record_expense'] = v)),
        SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Can see stock levels'),
            value: p['can_view_stock']!,
            onChanged: (v) => set(() => p['can_view_stock'] = v)),
      ];

  Map<String, bool> _permsFrom(dynamic raw) {
    final m = (raw is Map) ? raw : const {};
    return {
      'can_discount': m['can_discount'] == true,
      'can_record_expense': m['can_record_expense'] != false,
      'can_view_stock': m['can_view_stock'] != false,
    };
  }

  Future<void> _add() async {
    final name = TextEditingController(), user = TextEditingController(), pin = TextEditingController();
    final perms = _permsFrom(null);
    final ok = await showSaveDialog(
      context,
      title: 'Add sales staff',
      saveLabel: 'Create',
      fields: (set) => [
        TextField(
            controller: name,
            decoration: const InputDecoration(
                labelText: 'Display name', hintText: 'e.g. Sales Point 1 - Sarah')),
        gap(),
        TextField(
            controller: user,
            autocorrect: false,
            decoration: const InputDecoration(
                labelText: 'Username', helperText: 'Lowercase letters, numbers, . _ - (3 to 30)')),
        gap(),
        TextField(
            controller: pin,
            keyboardType: TextInputType.number,
            maxLength: 6,
            decoration: const InputDecoration(labelText: 'PIN (4 to 6 digits)')),
        ..._permissionSwitches(set, perms),
      ],
      onSave: () async {
        await db.rpc('create_sales_user', params: {
          'p_display_name': name.text.trim(),
          'p_username': user.text.trim().toLowerCase(),
          'p_pin': pin.text.trim(),
          if (_branchId != null) 'p_branch_id': _branchId,
          'p_permissions': perms,
        });
      },
    );
    if (ok) {
      await _load();
      if (mounted) toast(context, 'Staff member created. Give them the business code, username and PIN.');
    }
  }

  Future<void> _edit(Map s) async {
    final name = TextEditingController(text: '${s['display_name']}');
    final user = TextEditingController(text: '${s['username']}');
    final perms = _permsFrom(s['permissions']);
    final ok = await showSaveDialog(
      context,
      title: 'Edit ${s['display_name']}',
      fields: (set) => [
        TextField(controller: name, decoration: const InputDecoration(labelText: 'Display name')),
        gap(),
        TextField(
            controller: user,
            autocorrect: false,
            decoration: const InputDecoration(labelText: 'Username')),
        ..._permissionSwitches(set, perms),
      ],
      onSave: () async {
        await db.from('sales_users').update({
          'display_name': name.text.trim(),
          'username': user.text.trim().toLowerCase(),
          'permissions': perms,
        }).eq('id', s['id']);
      },
    );
    if (ok) _load();
  }

  Future<void> _resetPin(Map s) async {
    final pin = TextEditingController();
    final ok = await showSaveDialog(
      context,
      title: 'New PIN for ${s['display_name']}',
      saveLabel: 'Reset PIN',
      fields: (set) => [
        TextField(
            controller: pin,
            keyboardType: TextInputType.number,
            maxLength: 6,
            decoration: const InputDecoration(labelText: 'New PIN (4 to 6 digits)')),
      ],
      onSave: () async {
        await db.rpc('reset_sales_pin',
            params: {'p_sales_user_id': s['id'], 'p_new_pin': pin.text.trim()});
      },
    );
    if (ok && mounted) toast(context, 'PIN changed.');
  }

  Future<void> _toggle(Map s) async {
    final disabling = s['status'] == 'active';
    final ok = await confirmDialog(
      context,
      disabling ? 'Disable ${s['display_name']}?' : 'Enable ${s['display_name']}?',
      disabling
          ? 'They will be signed out of the Sales App at once. Their sales history stays.'
          : 'They will be able to sign in again.',
      action: disabling ? 'Disable' : 'Enable',
    );
    if (!ok) return;
    try {
      await db.from('sales_users').update({'status': disabling ? 'disabled' : 'active'}).eq('id', s['id']);
      _load();
    } catch (e) {
      if (mounted) toast(context, friendly(e));
    }
  }

  Future<void> _setDevice(Map d, String status) async {
    try {
      await db.rpc('set_device_status', params: {'p_device_id': d['id'], 'p_status': status});
      await _load();
      widget.onChanged();
    } catch (e) {
      if (mounted) toast(context, friendly(e));
    }
  }

  Widget _staffTab() {
    if (_staff.isEmpty) {
      return const EmptyState(icon: Icons.people_outline, text: 'No sales staff yet.\nTap "Add staff" to create the first one.');
    }
    final scheme = Theme.of(context).colorScheme;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        padding: const EdgeInsets.only(bottom: 88),
        itemCount: _staff.length,
        separatorBuilder: (_, __) => const Divider(height: 1),
        itemBuilder: (_, i) {
          final s = _staff[i] as Map;
          final active = s['status'] == 'active';
          return ListTile(
            leading: CircleAvatar(child: Text('${s['display_name']}'.characters.first.toUpperCase())),
            title: Text('${s['display_name']}'),
            subtitle: Text('@${s['username']} · last sign-in: ${fmtWhen(s['last_login_at'])}'),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              Chip(
                label: Text(active ? 'Active' : 'Disabled'),
                backgroundColor: active ? null : scheme.errorContainer,
              ),
              PopupMenuButton<String>(
                onSelected: (v) {
                  if (v == 'edit') _edit(s);
                  if (v == 'pin') _resetPin(s);
                  if (v == 'toggle') _toggle(s);
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(value: 'edit', child: Text('Edit')),
                  const PopupMenuItem(value: 'pin', child: Text('Reset PIN')),
                  PopupMenuItem(value: 'toggle', child: Text(active ? 'Disable' : 'Enable')),
                ],
              ),
            ]),
          );
        },
      ),
    );
  }

  Widget _devicesTab() {
    if (_devices.isEmpty) {
      return const EmptyState(
          icon: Icons.devices, text: 'No devices yet.\nA phone or PC appears here the first time a staff member signs in.');
    }
    final order = {'pending': 0, 'approved': 1, 'revoked': 2};
    final list = [..._devices]..sort((a, b) =>
        (order[a['status']] ?? 3).compareTo(order[b['status']] ?? 3));
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        itemCount: list.length,
        separatorBuilder: (_, __) => const Divider(height: 1),
        itemBuilder: (_, i) {
          final d = list[i] as Map;
          final st = '${d['status']}';
          return ListTile(
            leading: Icon(d['platform'] == 'windows'
                ? Icons.desktop_windows
                : d['platform'] == 'android'
                    ? Icons.phone_android
                    : Icons.devices),
            title: Text('${_staffName(d['sales_user_id'])} · ${d['device_name']}'),
            subtitle: Text('${st.toUpperCase()} · requested ${fmtWhen(d['requested_at'])}'),
            trailing: switch (st) {
              'pending' => Row(mainAxisSize: MainAxisSize.min, children: [
                  TextButton(onPressed: () => _setDevice(d, 'revoked'), child: const Text('Reject')),
                  FilledButton(onPressed: () => _setDevice(d, 'approved'), child: const Text('Approve')),
                ]),
              'approved' =>
                TextButton(onPressed: () => _setDevice(d, 'revoked'), child: const Text('Revoke')),
              _ => TextButton(onPressed: () => _setDevice(d, 'approved'), child: const Text('Approve again')),
            },
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return EmptyState(icon: Icons.cloud_off, text: _error!);
    final pending = _devices.where((d) => d['status'] == 'pending').length;
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        body: Column(children: [
          TabBar(tabs: [
            const Tab(text: 'Staff'),
            Tab(text: pending > 0 ? 'Devices ($pending waiting)' : 'Devices'),
          ]),
          Expanded(child: TabBarView(children: [_staffTab(), _devicesTab()])),
        ]),
        floatingActionButton: FloatingActionButton.extended(
            onPressed: _add, icon: const Icon(Icons.person_add), label: const Text('Add staff')),
      ),
    );
  }
}
