import 'dart:convert';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'cloud.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

const navy = Color(0xFF0B1F4D), gold = Color(0xFF8A5D00), cream = Color(0xFFFFF8E7);
const academy = 'Baab-e-Ilm Academy, Jamshedpur';
late SharedPreferences prefs;
Map<String, dynamic> db = {};

void fill() {
  db.putIfAbsent('classes', () => ['Nursery', '1', '2', '3', '4', '5']);
  for (final k in ['students', 'teachers', 'courses', 'marks']) { db.putIfAbsent(k, () => []); }
  for (final k in ['att', 'tatt', 'fees', 'sal']) { db.putIfAbsent(k, () => {}); }
}
void save() {
  prefs.setString('db', jsonEncode(db));
  prefs.setBool('dirty', true);
  sync();
}
String newId() => DateTime.now().microsecondsSinceEpoch.toString();
String today() => DateTime.now().toIso8601String().substring(0, 10);
String month() => today().substring(0, 7);
List list(String k) => db[k] as List;
Map bucket(String k, String key) => (db[k] as Map).putIfAbsent(key, () => {}) as Map;
List inClass(String c) => list('students').where((s) => s['class'] == c).toList();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  prefs = await SharedPreferences.getInstance();
  db = jsonDecode(prefs.getString('db') ?? '{}');
  fill();
  await Supabase.initialize(url: supabaseUrl, anonKey: supabaseKey);
  runApp(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: navy, primary: navy, secondary: gold),
      scaffoldBackgroundColor: cream,
      inputDecorationTheme: const InputDecorationTheme(border: OutlineInputBorder()),
      filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(minimumSize: const Size(48, 48))),
      appBarTheme: const AppBarTheme(backgroundColor: navy, foregroundColor: Colors.white),
    ),
    navigatorKey: navKey,
    scaffoldMessengerKey: messengerKey,
    home: const Gate(),
  ));
}

void go(BuildContext c, Widget w) => Navigator.push(c, MaterialPageRoute(builder: (_) => w));
void toast(BuildContext c, String m) => ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(m)));

Future<void> whatsapp(BuildContext c, String? phone, String msg) async {
  var p = (phone ?? '').replaceAll(RegExp(r'\D'), '');
  if (p.length == 11 && p.startsWith('0')) p = p.substring(1);
  if (p.length == 10) p = '91$p';
  final ok = await launchUrl(Uri.parse('https://wa.me/$p?text=${Uri.encodeComponent(msg)}'),
      mode: LaunchMode.externalApplication);
  if (!ok && c.mounted) toast(c, 'WhatsApp nahi khula');
}

Future<Map<String, String>?> form(BuildContext c, String title, List<String> fields, [Map? old]) {
  final t = {for (final f in fields) f: TextEditingController(text: '${old?[f] ?? ''}')};
  return showDialog<Map<String, String>>(
    context: c,
    builder: (d) => AlertDialog(
      title: Text(title),
      content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        for (final f in fields) Padding(padding: const EdgeInsets.only(top: 12), child: TextField(
          controller: t[f], textInputAction: TextInputAction.next,
          keyboardType: ['WhatsApp', 'Roll', 'Fees', 'Tankhwah', 'Marks', 'Total'].contains(f)
              ? TextInputType.number : TextInputType.text,
          decoration: InputDecoration(labelText: f))),
      ])),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
        FilledButton(
          onPressed: () => Navigator.pop(d, {for (final f in fields) f: t[f]!.text.trim()}),
          child: const Text('Save')),
      ],
    ),
  );
}

Widget classPicker(String value, ValueChanged<String> onPick) => Padding(
  padding: const EdgeInsets.all(8),
  child: Wrap(spacing: 8, children: [
    for (final String k in list('classes').cast<String>())
      ChoiceChip(label: Text(k), selected: k == value, onSelected: (_) => onPick(k)),
  ]),
);

class Home extends StatelessWidget {
  const Home({super.key});
  @override
  Widget build(BuildContext context) {
    final items = <(String, IconData, Widget)>[
      ('Students / Admission', Icons.school, const People('students')),
      ('Hazri', Icons.fact_check, const Attendance()),
      ('Re-admission', Icons.upgrade, const Promote()),
      ('Exam & Result', Icons.assignment, const People('students', result: true)),
      ('Khabrein / Updates', Icons.campaign, const News()),
      ('Courses', Icons.menu_book, const People('courses')),
      ('Asatiza', Icons.person, const People('teachers')),
      ('Classes & Backup', Icons.settings, const Settings()),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Baab-e-Ilm Academy'), actions: [
        if (role == 'admin') IconButton(tooltip: 'Admin Panel', icon: const Icon(Icons.admin_panel_settings),
            onPressed: () => go(context, const AdminPanel())),
        IconButton(tooltip: 'Logout', icon: const Icon(Icons.logout), onPressed: () async {
          await sync();
          if (prefs.getBool('dirty') == true) return say('Pehle internet on karke data sync karein');
          await prefs.remove('db');
          await prefs.remove('ver');
          db = {};
          fill();
          await cloud.auth.signOut();
        }),
      ]),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        Image.asset('assets/logo.jpg', height: 180),
        const SizedBox(height: 12),
        for (final (name, icon, page) in items)
          Card(color: Colors.white, child: ListTile(
            leading: Icon(icon, color: gold), title: Text(name),
            trailing: const Icon(Icons.chevron_right), onTap: () => go(context, page))),
      ]),
    );
  }
}

// Students, teachers and courses share one list screen
class People extends StatefulWidget {
  final String kind;
  final bool result;
  const People(this.kind, {this.result = false, super.key});
  @override
  State<People> createState() => _PeopleState();
}
class _PeopleState extends State<People> {
  String cls = list('classes').first;
  bool get isS => widget.kind == 'students';
  bool get isT => widget.kind == 'teachers';
  List<String> get fields => isS
      ? ['Naam', 'Walid ka naam', 'WhatsApp', 'Roll', 'Pata', 'Admission date', 'Fees']
      : isT ? ['Naam', 'WhatsApp', 'Taleem', 'Mazmoon', 'Tankhwah']
      : ['Naam', 'Muddat', 'Tafseel', 'Fees'];

  Future<void> edit([Map? old]) async {
    final r = await form(context, old == null ? 'Naya' : 'Edit', fields,
        old ?? (isS ? {'Admission date': today()} : null));
    if (r == null || r['Naam']!.isEmpty) return;
    setState(() {
      if (old != null) { old.addAll(r); }
      else { list(widget.kind).add({'id': newId(), if (isS) 'class': cls, ...r}); }
      save();
    });
  }

  @override
  Widget build(BuildContext context) {
    final rows = isS ? inClass(cls) : list(widget.kind);
    return Scaffold(
      appBar: AppBar(title: Text(widget.result ? 'Exam & Result' : isS ? 'Students' : isT ? 'Asatiza' : 'Courses')),
      floatingActionButton: widget.result ? null
          : FloatingActionButton.extended(onPressed: edit, icon: const Icon(Icons.add),
          label: Text(isS ? 'Naya admission' : isT ? 'Naye ustad' : 'Naya course')),
      body: Column(children: [
        if (isS) classPicker(cls, (k) => setState(() => cls = k)),
        if (isS) Text('Kul: ${rows.length}'),
        if (!widget.result) const Text('Delete ke liye naam ko der tak dabayein', style: TextStyle(fontSize: 12)),
        Expanded(child: ListView(padding: const EdgeInsets.only(bottom: 88), children: [
          if (rows.isEmpty) Padding(padding: const EdgeInsets.all(32), child: Text(
              isS ? 'Is class mein abhi koi bacha nahi.' : 'Abhi list khali hai.', textAlign: TextAlign.center)),
          for (final p in rows) ListTile(
            title: Text(p['Naam']),
            subtitle: Text(isS ? 'Roll ${p['Roll']}  •  ${p['Walid ka naam']}'
                : isT ? '${p['Mazmoon']}  •  ₹${p['Tankhwah']}' : '${p['Muddat']}  •  ₹${p['Fees']}\n${p['Tafseel']}'),
            onTap: () => widget.result ? go(context, Results(p)) : edit(p),
            trailing: widget.result || (!isS && !isT) ? null : TextButton.icon(
              icon: Icon(bucket(isS ? 'fees' : 'sal', month())[p['id']] == true ? Icons.check_circle : Icons.pending),
              label: Text(bucket(isS ? 'fees' : 'sal', month())[p['id']] == true
                  ? (isS ? 'Fees mili' : 'Di gayi') : (isS ? 'Fees baqi' : 'Baqi')),
              onPressed: () => setState(() {
                final m = bucket(isS ? 'fees' : 'sal', month());
                m[p['id']] = m[p['id']] != true;
                save();
              })),
            onLongPress: () async {
              final yes = await showDialog<bool>(context: context, builder: (d) => AlertDialog(
                title: Text('${p['Naam']} ko delete karein?'),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Nahi')),
                  TextButton(onPressed: () => Navigator.pop(d, true), child: const Text('Haan')),
                ]));
              if (yes == true) setState(() { list(widget.kind).remove(p); save(); });
            },
          ),
        ])),
      ]),
    );
  }
}

class Attendance extends StatefulWidget {
  const Attendance({super.key});
  @override
  State<Attendance> createState() => _AttendanceState();
}
class _AttendanceState extends State<Attendance> {
  String cls = list('classes').first, date = today();
  bool teachers = false;
  @override
  Widget build(BuildContext context) {
    final m = bucket(teachers ? 'tatt' : 'att', date);
    final rows = teachers ? list('teachers') : inClass(cls);
    return Scaffold(
      appBar: AppBar(title: Text('Hazri $date'), actions: [
        IconButton(tooltip: 'Tareekh chunein', icon: const Icon(Icons.calendar_month), onPressed: () async {
          final d = await showDatePicker(context: context, initialDate: DateTime.parse(date),
              firstDate: DateTime(2025), lastDate: DateTime.now());
          if (d != null) setState(() => date = d.toIso8601String().substring(0, 10));
        }),
      ]),
      body: Column(children: [
        SwitchListTile(title: const Text('Asatiza ki hazri'), value: teachers,
            onChanged: (v) => setState(() => teachers = v)),
        if (!teachers) classPicker(cls, (k) => setState(() => cls = k)),
        Expanded(child: ListView(children: [
          for (final p in rows) ListTile(
            title: Text(p['Naam']),
            subtitle: Wrap(spacing: 8, children: [
              for (final (label, val) in [('Hazir', true), ('Ghair-hazir', false)])
                ChoiceChip(label: Text(label), selected: m[p['id']] == val,
                    onSelected: (_) => setState(() { m[p['id']] = val; save(); })),
            ]),
            trailing: m[p['id']] != false ? null : IconButton(
              tooltip: 'WhatsApp pe ittila', icon: const Icon(Icons.send, color: Colors.green),
              onPressed: () => whatsapp(context, p['WhatsApp'],
                  'Assalamu Alaikum,\n${p['Naam']} $date ko ghair-hazir hain.\n- $academy')),
          ),
        ])),
      ]),
    );
  }
}

class Promote extends StatefulWidget {
  const Promote({super.key});
  @override
  State<Promote> createState() => _PromoteState();
}
class _PromoteState extends State<Promote> {
  String from = list('classes').first;
  String? to;
  final picked = <String>{};
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Re-admission')),
    body: ListView(children: [
      const ListTile(title: Text('Purani class')),
      classPicker(from, (k) => setState(() { from = k; picked.clear(); })),
      const ListTile(title: Text('Nayi class')),
      classPicker(to ?? '', (k) => setState(() => to = k)),
      for (final s in inClass(from)) CheckboxListTile(
        title: Text(s['Naam']), value: picked.contains(s['id']),
        onChanged: (v) => setState(() => v! ? picked.add(s['id']) : picked.remove(s['id']))),
      Padding(padding: const EdgeInsets.all(16), child: FilledButton(
        onPressed: to == null || to == from || picked.isEmpty ? null : () {
          setState(() {
            for (final s in list('students')) { if (picked.contains(s['id'])) s['class'] = to; }
            save();
          });
          toast(context, '${picked.length} bache class $to mein');
          picked.clear();
        },
        child: const Text('Kamyab bachon ko promote karein'))),
    ]),
  );
}

// Har mazmoon mein 50 mein se 17 pass (total alag ho to isi nisbat se)
bool passed(Map m) => num.parse(m['Marks']) * 50 >= 17 * num.parse(m['Total']);
String grade(double p, bool pass) => !pass ? 'F'
    : p >= 80 ? 'A+' : p >= 70 ? 'A' : p >= 60 ? 'B' : p >= 50 ? 'C' : 'D';

class Results extends StatefulWidget {
  final Map s;
  const Results(this.s, {super.key});
  @override
  State<Results> createState() => _ResultsState();
}
class _ResultsState extends State<Results> {
  Future<void> add() async {
    final r = await form(context, 'Test ke marks', ['Exam', 'Mazmoon', 'Marks', 'Total'], {'Total': '50'});
    if (r == null) return;
    final got = num.tryParse(r['Marks']!), total = num.tryParse(r['Total']!);
    if (r['Exam']!.isEmpty || r['Mazmoon']!.isEmpty || got == null || total == null || total <= 0 || got < 0 || got > total) {
      if (mounted) toast(context, 'Sab khane sahi bharein');
      return;
    }
    setState(() {
      // wahi mazmoon dobara likha to purana badal jaye
      list('marks').removeWhere((m) => m['sid'] == widget.s['id'] && m['Exam'] == r['Exam'] && m['Mazmoon'] == r['Mazmoon']);
      list('marks').add({'sid': widget.s['id'], ...r});
      save();
    });
  }
  @override
  Widget build(BuildContext context) {
    final mine = list('marks').where((m) => m['sid'] == widget.s['id']).toList();
    return Scaffold(
      appBar: AppBar(title: Text(widget.s['Naam'])),
      floatingActionButton: FloatingActionButton(onPressed: add, child: const Icon(Icons.add)),
      body: ListView(children: [
        for (final String e in mine.map((m) => m['Exam'] as String).toSet())
          ListTile(
            title: Text(e),
            subtitle: const Text('Dabayein: report card. Der tak dabayein: delete.'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => go(context, ReportCard(widget.s, e, mine.where((m) => m['Exam'] == e).toList())),
            onLongPress: () => setState(() {
              list('marks').removeWhere((m) => m['sid'] == widget.s['id'] && m['Exam'] == e);
              save();
            }),
          ),
      ]),
    );
  }
}

class ReportCard extends StatelessWidget {
  final Map s;
  final String exam;
  final List rows;
  ReportCard(this.s, this.exam, this.rows, {super.key});
  final card = GlobalKey();

  Future<void> share() async {
    final box = card.currentContext!.findRenderObject() as RenderRepaintBoundary;
    final image = await box.toImage(pixelRatio: 3);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    await Share.shareXFiles([XFile.fromData(png!.buffer.asUint8List(), mimeType: 'image/png')],
        fileNameOverrides: ['report_card.png']);
  }

  TableRow row(List<String> cells, [bool bold = false]) => TableRow(children: [
    for (final c in cells) Padding(padding: const EdgeInsets.all(6),
        child: Text(c, style: TextStyle(fontWeight: bold ? FontWeight.bold : FontWeight.normal))),
  ]);

  @override
  Widget build(BuildContext context) {
    final got = rows.fold<num>(0, (a, m) => a + num.parse(m['Marks']));
    final total = rows.fold<num>(0, (a, m) => a + num.parse(m['Total']));
    final p = got * 100 / total;
    final pass = rows.every((m) => passed(m));
    return Scaffold(
      appBar: AppBar(title: const Text('Report Card'), actions: [
        IconButton(tooltip: 'Report card bhejein', icon: const Icon(Icons.share), onPressed: share),
      ]),
      body: SingleChildScrollView(child: RepaintBoundary(key: card, child: Container(
        color: Colors.white,
        padding: const EdgeInsets.all(16),
        child: Column(children: [
          Image.asset('assets/logo.jpg', height: 110),
          const Text(academy, style: TextStyle(color: navy, fontSize: 18, fontWeight: FontWeight.bold)),
          Text('$exam - Report Card', style: const TextStyle(color: gold, fontSize: 16)),
          const SizedBox(height: 8),
          Text('Naam: ${s['Naam']}\nWalid: ${s['Walid ka naam']}\nClass: ${s['class']}   Roll: ${s['Roll']}', textAlign: TextAlign.center),
          const SizedBox(height: 12),
          Table(border: TableBorder.all(color: navy), children: [
            row(['Mazmoon', 'Marks', 'Total', 'Nateeja'], true),
            for (final m in rows) row([m['Mazmoon'], m['Marks'], m['Total'], passed(m) ? 'Pass' : 'Fail']),
            row(['Kul', '$got', '$total', ''], true),
          ]),
          const SizedBox(height: 12),
          Text('Percentage: ${p.toStringAsFixed(1)}%   Grade: ${grade(p, pass)}', style: const TextStyle(fontSize: 16)),
          Text(pass ? 'PASS' : 'FAIL', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold,
              color: pass ? Colors.green : Colors.red)),
        ]),
      ))),
    );
  }
}

class News extends StatefulWidget {
  const News({super.key});
  @override
  State<News> createState() => _NewsState();
}
class _NewsState extends State<News> {
  final text = TextEditingController();
  String cls = list('classes').first;
  String get msg => '${text.text}\n- $academy';
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Khabrein')),
    body: ListView(padding: const EdgeInsets.all(12), children: [
      TextField(controller: text, maxLines: 4, decoration: const InputDecoration(
          labelText: 'Exam, meeting ya koi khabar', border: OutlineInputBorder())),
      const SizedBox(height: 8),
      FilledButton.icon(icon: const Icon(Icons.group), label: const Text('WhatsApp group chunein'),
          onPressed: () => whatsapp(context, '', msg)),
      classPicker(cls, (k) => setState(() => cls = k)),
      for (final s in inClass(cls)) ListTile(
        title: Text(s['Naam']), trailing: const Icon(Icons.send),
        onTap: () => whatsapp(context, s['WhatsApp'], msg)),
    ]),
  );
}

class Settings extends StatefulWidget {
  const Settings({super.key});
  @override
  State<Settings> createState() => _SettingsState();
}
class _SettingsState extends State<Settings> {
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Classes & Backup')),
    body: ListView(children: [
      ListTile(title: const Text('Nayi class add karein'), subtitle: Text(list('classes').join(', ')),
        onTap: () async {
          final r = await form(context, 'Class', ['Naam']);
          final n = r?['Naam'] ?? '';
          if (n.isNotEmpty && !list('classes').contains(n)) setState(() { list('classes').add(n); save(); });
        }),
      ListTile(title: const Text('Backup copy karein'), subtitle: const Text('Copy karke WhatsApp pe khud ko bhej dein'),
        onTap: () async {
          await Clipboard.setData(ClipboardData(text: jsonEncode(db)));
          if (context.mounted) toast(context, 'Backup copy ho gaya');
        }),
      ListTile(title: const Text('Backup restore karein'), subtitle: const Text('Pehle backup text copy karein. Mojooda data badal jayega.'),
        onTap: () async {
          try {
            final d = jsonDecode((await Clipboard.getData('text/plain'))!.text!) as Map<String, dynamic>;
            if (d['students'] is! List) throw const FormatException();
            setState(() { db = d; fill(); save(); });
            if (context.mounted) toast(context, 'Restore ho gaya');
          } catch (_) {
            if (context.mounted) toast(context, 'Backup text sahi nahi');
          }
        }),
    ]),
  );
}
