import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

SupabaseClient get db => Supabase.instance.client;

double toNum(dynamic v) =>
    v == null ? 0 : (v is num ? v.toDouble() : double.tryParse('$v') ?? 0);

String fmtNum(num v) => NumberFormat('#,##0.##').format(v);
String fmtQty(dynamic v) => NumberFormat('#,##0.###').format(toNum(v));
/// UGX has no cents, so it is shown as whole shillings: UGX 85,000
String money(dynamic v, [String currency = 'UGX']) {
  final pattern = currency == 'UGX' ? '#,##0' : '#,##0.00';
  return '$currency ${NumberFormat(pattern).format(toNum(v))}';
}

String fmtWhen(dynamic iso) {
  if (iso == null) return 'never';
  return DateFormat('d MMM, HH:mm').format(DateTime.parse('$iso').toLocal());
}

const _messages = <String, String>{
  'username_taken': 'That username is already used. Choose another one.',
  'user_limit_reached': 'You have reached the active staff limit of your plan.',
  'invalid_pin': 'The PIN must be 4 to 6 digits.',
  'product_name_or_barcode_taken': 'A product with that name or barcode already exists.',
  'already_registered': 'This account already has a business.',
  'not_allowed': 'You are not allowed to do that.',
  'reason_required': 'Please give a reason.',
  'user_not_found': 'That user no longer exists.',
  'Invalid login credentials': 'Wrong email or password.',
  'Email not confirmed': 'Please confirm your email first, then sign in.',
  'User already registered': 'That email already has an account. Try signing in.',
};

String friendly(Object e) {
  String raw;
  if (e is PostgrestException) {
    raw = e.message;
  } else if (e is AuthException) {
    raw = e.message;
  } else {
    raw = e.toString().replaceFirst('Exception: ', '');
  }
  for (final entry in _messages.entries) {
    if (raw.contains(entry.key)) return entry.value;
  }
  return raw;
}
