import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../api.dart';
import '../features/home_shell.dart';
import '../widgets.dart';

/// Signed out -> AuthScreen. Signed in -> BusinessGate.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AuthState>(
      stream: db.auth.onAuthStateChange,
      builder: (context, _) {
        final user = db.auth.currentUser;
        if (user == null) return const AuthScreen();
        return BusinessGate(key: ValueKey(user.id));
      },
    );
  }
}

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _signUp = false, _busy = false;
  String? _error, _info;

  Future<void> _submit() async {
    final email = _email.text.trim();
    final password = _password.text;
    if (!email.contains('@') || password.length < 8) {
      setState(() => _error = 'Enter a valid email and a password of at least 8 characters.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    try {
      if (_signUp) {
        final res = await db.auth.signUp(email: email, password: password);
        if (res.session == null && mounted) {
          setState(() {
            _signUp = false;
            _info = 'Account created. Check your email to confirm it, then sign in.';
          });
        }
      } else {
        await db.auth.signInWithPassword(email: email, password: password);
      }
    } catch (e) {
      if (mounted) setState(() => _error = friendly(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Icon(Icons.storefront, size: 56, color: scheme.primary),
                gap(),
                Text('Business Admin',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineMedium),
                gap(4),
                Text(_signUp ? 'Create your owner account' : 'Sign in to manage your business',
                    textAlign: TextAlign.center),
                gap(24),
                TextField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'Email', border: OutlineInputBorder()),
                ),
                gap(),
                TextField(
                  controller: _password,
                  obscureText: true,
                  onSubmitted: (_) => _submit(),
                  decoration: const InputDecoration(
                      labelText: 'Password', helperText: 'At least 8 characters', border: OutlineInputBorder()),
                ),
                if (_error != null) ...[gap(), Text(_error!, style: TextStyle(color: scheme.error))],
                if (_info != null) ...[gap(), Text(_info!, style: TextStyle(color: scheme.primary))],
                gap(20),
                FilledButton(
                  onPressed: _busy ? null : _submit,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(_busy ? 'Please wait...' : (_signUp ? 'Create account' : 'Sign in')),
                  ),
                ),
                TextButton(
                  onPressed: _busy
                      ? null
                      : () => setState(() {
                            _signUp = !_signUp;
                            _error = null;
                            _info = null;
                          }),
                  child: Text(_signUp ? 'I already have an account' : 'New business owner? Create account'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Signed in: does this account already have a business?
class BusinessGate extends StatefulWidget {
  const BusinessGate({super.key});
  @override
  State<BusinessGate> createState() => _BusinessGateState();
}

class _BusinessGateState extends State<BusinessGate> {
  late Future<Map<String, dynamic>?> _future = _load();

  Future<Map<String, dynamic>?> _load() async {
    final uid = db.auth.currentUser!.id;
    return await db.from('admin_users').select().eq('user_id', uid).maybeSingle();
  }

  void _reload() {
    setState(() {
      _future = _load();
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>?>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        if (snap.hasError) {
          return Scaffold(
            body: EmptyState(icon: Icons.cloud_off, text: 'Could not load your account.\n${friendly(snap.error!)}'),
            floatingActionButton: FloatingActionButton.extended(
                onPressed: _reload, icon: const Icon(Icons.refresh), label: const Text('Try again')),
          );
        }
        final admin = snap.data;
        if (admin == null) return RegisterBusinessScreen(onDone: _reload);
        return HomeShell(admin: admin);
      },
    );
  }
}

class RegisterBusinessScreen extends StatefulWidget {
  final VoidCallback onDone;
  const RegisterBusinessScreen({super.key, required this.onDone});
  @override
  State<RegisterBusinessScreen> createState() => _RegisterBusinessScreenState();
}

class _RegisterBusinessScreenState extends State<RegisterBusinessScreen> {
  final _business = TextEditingController();
  final _name = TextEditingController();
  bool _busy = false;
  String? _error;

  Future<void> _create() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await db.rpc('register_business', params: {
        'p_business_name': _business.text.trim(),
        'p_full_name': _name.text.trim(),
        'p_currency': 'UGX',
      });
      widget.onDone();
    } catch (e) {
      if (mounted) setState(() => _error = friendly(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Set up your business'),
        actions: [TextButton(onPressed: () => db.auth.signOut(), child: const Text('Sign out'))],
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('You will get a business code to give to your sales staff.'),
                gap(20),
                TextField(
                    controller: _business,
                    decoration: const InputDecoration(labelText: 'Business name', border: OutlineInputBorder())),
                gap(),
                TextField(
                    controller: _name,
                    decoration: const InputDecoration(labelText: 'Your full name', border: OutlineInputBorder())),
                gap(),
                const Text('Currency: Uganda Shillings (UGX)'),
                if (_error != null) ...[gap(), Text(_error!, style: TextStyle(color: scheme.error))],
                gap(20),
                FilledButton(
                  onPressed: _busy ? null : _create,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(_busy ? 'Creating...' : 'Create business'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
