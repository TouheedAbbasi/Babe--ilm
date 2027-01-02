import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'main.dart';

// Supabase Dashboard > Project Settings > API se yahan likhein.
// Sirf anon / publishable key. service_role key KABHI nahi.
const supabaseUrl = 'https://YOUR-PROJECT.supabase.co';
const supabaseKey = 'YOUR-ANON-KEY';

SupabaseClient get cloud => Supabase.instance.client;
final navKey = GlobalKey<NavigatorState>();
final messengerKey = GlobalKey<ScaffoldMessengerState>();
String role = 'pending';
void say(String m) => messengerKey.currentState?.showSnackBar(SnackBar(content: Text(m)));

Future<void> _chain = Future.value();
Future<void> sync() => _chain = _chain.then((_) => _push());

Future<void> _push() async {
  if (prefs.getBool('dirty') != true || cloud.auth.currentUser == null) return;
  final v = prefs.getInt('ver') ?? 0;
  await prefs.setBool('dirty', false);
  try {
    final res = await cloud.from('academy')
        .update({'data': jsonDecode(jsonEncode(db)), 'version': v + 1})
        .eq('id', 1).eq('version', v).select('version');
    if (res.isEmpty) {
      await pull();
      navKey.currentState?.popUntil((r) => r.isFirst);
      say('Kisi aur phone se data badla tha. Aap ki aakhri tabdeeli dobara karein.');
    } else {
      await prefs.setInt('ver', v + 1);
    }
  } catch (_) {
    await prefs.setBool('dirty', true);
    say('Internet nahi. Data phone mein mehfooz hai, baad mein sync hoga.');
  }
}

Future<void> pull() async {
  final row = await cloud.from('academy').select('data, version').eq('id', 1).single();
  final server = Map<String, dynamic>.from(row['data'] as Map);
  // pehli dafa: phone ka purana data online chadhao
  if (row['version'] == 0 && (db['students'] as List).isNotEmpty) {
    await prefs.setInt('ver', 0);
    await prefs.setBool('dirty', true);
    sync();
    return;
  }
  db = server;
  fill();
  await prefs.setString('db', jsonEncode(db));
  await prefs.setInt('ver', row['version'] as int);
  await prefs.setBool('dirty', false);
}

class Gate extends StatelessWidget {
  const Gate({super.key});
  @override
  Widget build(BuildContext context) => StreamBuilder<AuthState>(
    stream: cloud.auth.onAuthStateChange,
    builder: (_, __) {
      final user = cloud.auth.currentUser;
      return user == null ? const Login() : Loader(key: ValueKey(user.id));
    },
  );
}

class Login extends StatefulWidget {
  const Login({super.key});
  @override
  State<Login> createState() => _LoginState();
}
class _LoginState extends State<Login> {
  final email = TextEditingController(), pass = TextEditingController();
  bool signup = false, busy = false;

  Future<void> submit() async {
    if (!email.text.contains('@') || pass.text.length < 6) {
      return say('Sahi email aur kam az kam 6 harf ka password likhein');
    }
    setState(() => busy = true);
    try {
      if (signup) {
        final r = await cloud.auth.signUp(email: email.text.trim(), password: pass.text);
        if (r.session == null) say('Email check karke confirm karein, phir login karein');
      } else {
        await cloud.auth.signInWithPassword(email: email.text.trim(), password: pass.text);
      }
    } on AuthException catch (e) {
      say(e.message);
    } catch (_) {
      say('Internet check karein');
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(child: ListView(padding: const EdgeInsets.all(24), children: [
      Image.asset('assets/logo.jpg', height: 200),
      const SizedBox(height: 24),
      TextField(controller: email, keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(labelText: 'Email')),
      const SizedBox(height: 12),
      TextField(controller: pass, obscureText: true, decoration: const InputDecoration(labelText: 'Password')),
      const SizedBox(height: 16),
      FilledButton(onPressed: busy ? null : submit,
          child: Text(busy ? 'Intezar karein...' : signup ? 'Account banayein' : 'Login')),
      TextButton(onPressed: () => setState(() => signup = !signup),
          child: Text(signup ? 'Account hai? Login karein' : 'Naya account banayein')),
    ])),
  );
}

class Loader extends StatefulWidget {
  const Loader({super.key});
  @override
  State<Loader> createState() => _LoaderState();
}
class _LoaderState extends State<Loader> {
  late Future<void> job = load();

  Future<void> load() async {
    final id = cloud.auth.currentUser!.id;
    try {
      final me = await cloud.from('profiles').select('role').eq('id', id).single();
      role = me['role'] as String;
      await prefs.setString('role_$id', role);
    } catch (_) {
      role = prefs.getString('role_$id') ?? 'pending';
    }
    if (role == 'pending') return;
    try {
      if (prefs.getBool('dirty') == true) {
        await sync();
      } else {
        await pull();
      }
    } catch (_) {
      say('Offline: phone mein mehfooz data dikh raha hai');
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: job,
    builder: (_, snap) {
      if (snap.connectionState != ConnectionState.done) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      if (role != 'pending') return const Home();
      return Scaffold(body: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Text('Admin ki manzoori ka intezar hai'),
        TextButton(onPressed: () => setState(() { job = load(); }), child: const Text('Dobara check karein')),
        TextButton(onPressed: () => cloud.auth.signOut(), child: const Text('Logout')),
      ])));
    },
  );
}

class AdminPanel extends StatefulWidget {
  const AdminPanel({super.key});
  @override
  State<AdminPanel> createState() => _AdminPanelState();
}
class _AdminPanelState extends State<AdminPanel> {
  Future<List<Map<String, dynamic>>> fetch() => cloud.from('profiles').select().order('email');
  late var users = fetch();

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Admin Panel')),
    body: FutureBuilder(future: users, builder: (_, snap) {
      if (snap.hasError) return const Center(child: Text('Users load nahi hue. Internet check karein.'));
      if (!snap.hasData) return const Center(child: CircularProgressIndicator());
      return ListView(children: [
        for (final u in snap.data!) ListTile(
          title: Text(u['email'] ?? ''),
          trailing: u['id'] == cloud.auth.currentUser!.id ? const Text('Aap (admin)') : DropdownButton<String>(
            value: u['role'] as String,
            items: const [
              DropdownMenuItem(value: 'pending', child: Text('Band / pending')),
              DropdownMenuItem(value: 'staff', child: Text('Staff')),
              DropdownMenuItem(value: 'admin', child: Text('Admin')),
            ],
            onChanged: (v) async {
              try {
                await cloud.from('profiles').update({'role': v!}).eq('id', u['id']);
                setState(() { users = fetch(); });
              } catch (_) {
                say('Role nahi badla. Internet check karein.');
              }
            },
          ),
        ),
      ]);
    }),
  );
}
