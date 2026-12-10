import 'package:flutter/material.dart';

import 'api.dart';

Widget gap([double h = 12]) => SizedBox(height: h);

/// A dialog with a Save button that shows errors inside the dialog.
/// [fields] receives a StateSetter so switches and toggles can refresh.
Future<bool> showSaveDialog(
  BuildContext context, {
  required String title,
  required List<Widget> Function(StateSetter set) fields,
  required Future<void> Function() onSave,
  String saveLabel = 'Save',
}) async {
  String? error;
  var busy = false;
  final ok = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ...fields(set),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(error!, style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: busy ? null : () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: busy
                ? null
                : () async {
                    set(() => busy = true);
                    try {
                      await onSave();
                      if (ctx.mounted) Navigator.pop(ctx, true);
                    } catch (e) {
                      set(() {
                        busy = false;
                        error = friendly(e);
                      });
                    }
                  },
            child: Text(busy ? 'Saving...' : saveLabel),
          ),
        ],
      ),
    ),
  );
  return ok ?? false;
}

Future<bool> confirmDialog(BuildContext context, String title, String message,
    {String action = 'Confirm'}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(action)),
      ],
    ),
  );
  return r ?? false;
}

void toast(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String text;
  const EmptyState({super.key, required this.icon, required this.text});

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 48, color: Theme.of(context).colorScheme.outline),
            gap(),
            Text(text, textAlign: TextAlign.center),
          ]),
        ),
      );
}
