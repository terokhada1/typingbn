import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations(
      [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  runApp(const MaterialApp(debugShowCheckedModeBanner: false, home: Typing()));
}

const samples = {
  'bn': [
    'বাংলা আমাদের মাতৃভাষা। এই ভাষার জন্য আমরা প্রাণ দিয়েছি। একুশে ফেব্রুয়ারি আমাদের গর্বের দিন।',
    'প্রতিদিন অল্প অল্প করে অনুশীলন করলে যেকোনো দক্ষতা বাড়ে। টাইপিংও তার ব্যতিক্রম নয়। ধৈর্য ধরে নিয়মিত চর্চা করো।',
    'সকালের নরম রোদ জানালা দিয়ে ঘরে এসে পড়ল। পাখির ডাকে ঘুম ভাঙল। নদীর ধারে গাছের ছায়ায় বসে আমি বই পড়তে ভালোবাসি।',
    'গ্রামের মেঠো পথ ধরে হেঁটে গেলে ধানখেত চোখে পড়ে। দূরে নৌকা ভেসে যায় নদীর বুক চিরে। বাংলার প্রকৃতি অপরূপ সুন্দর।',
    'প্রযুক্তি আমাদের জীবনকে সহজ করেছে। মোবাইল ফোনে এখন সবকিছু করা যায়। তাই দ্রুত ও নির্ভুল টাইপ করা শেখা জরুরি।',
  ],
  'en': [
    'Typing is a skill that gets better with regular practice. Sit straight, relax your hands, and focus on accuracy before speed.',
    'The morning sun rose slowly over the quiet river. Birds sang in the trees while the villagers began their day with tea and bread.',
    'Technology has made our lives easier. We can now talk to friends across the world, read books, and learn new things on a small phone.',
    'A good habit is built one small step at a time. Practice a little every day, and soon you will type faster without even thinking.',
    'Reading and writing open many doors. Keep learning, stay curious, and never be afraid of making mistakes because they help you grow.',
  ],
};

bool isMark(int c) =>
    (c >= 0x981 && c <= 0x983) || c == 0x9BC || (c >= 0x9BE && c <= 0x9CD) || c == 0x9D7;

List<List<int>> clusters(List<int> r) {
  final out = <List<int>>[];
  int i = 0;
  while (i < r.length) {
    final s = i;
    i++;
    while (i < r.length && isMark(r[i])) {
      final v = r[i] == 0x9CD;
      i++;
      if (v && i < r.length && r[i] > 0x20 && !isMark(r[i])) i++;
    }
    out.add([s, i]);
  }
  return out;
}

List<String> makeChunks(String raw) {
  final words =
      raw.replaceAll(RegExp(r'\s+'), ' ').trim().split(' ').where((w) => w.isNotEmpty);
  final chunks = <String>[];
  var cur = '';
  for (final w in words) {
    cur = cur.isEmpty ? w : '$cur $w';
    if (cur.runes.length >= 110) {
      chunks.add(cur);
      cur = '';
    }
  }
  if (cur.isNotEmpty) chunks.add(cur);
  return chunks;
}

class Typing extends StatefulWidget {
  const Typing({super.key});
  @override
  State<Typing> createState() => _TypingState();
}

class _TypingState extends State<Typing> {
  final ctrl = TextEditingController();
  final focus = FocusNode();
  late List<String> chunks;
  int idx = 0, correct = 0, total = 0;
  String lang = 'bn';
  String fileName = '';
  int minutes = 1; // 0 = free practice
  DateTime? started;
  Timer? timer;
  bool finished = false;
  double bestBn = 0, bestEn = 0;

  @override
  void initState() {
    super.initState();
    setLang('bn', first: true);
    SharedPreferences.getInstance().then((p) {
      setState(() {
        bestBn = p.getDouble('best_bn') ?? 0;
        bestEn = p.getDouble('best_en') ?? 0;
      });
    });
    timer = Timer.periodic(const Duration(seconds: 1), (_) => tick());
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  void tick() {
    if (started == null || finished || !mounted) return;
    if (limit > 0 && elapsed >= limit) {
      finish();
    } else {
      setState(() {});
    }
  }

  int get limit => minutes * 60;
  double get elapsed {
    if (started == null) return 0;
    final e = DateTime.now().difference(started!).inMilliseconds / 1000;
    return limit > 0 && e > limit ? limit.toDouble() : e;
  }

  void setLang(String l, {bool first = false}) {
    chunks = makeChunks(samples[l]!.join(' '));
    lang = l;
    fileName = l == 'bn' ? 'বাংলা নমুনা' : 'English sample';
    if (!first) setState(reset);
  }

  void reset() {
    idx = 0;
    correct = 0;
    total = 0;
    started = null;
    finished = false;
    ctrl.clear();
  }

  Future<void> importFile() async {
    final r = await FilePicker.platform.pickFiles(type: FileType.any, withData: true);
    if (r == null || r.files.single.bytes == null) return;
    final text = utf8.decode(r.files.single.bytes!, allowMalformed: true).replaceAll('\uFEFF', '');
    final c = makeChunks(text);
    if (c.isEmpty) return;
    setState(() {
      chunks = c;
      fileName = r.files.single.name;
      lang = RegExp(r'[\u0980-\u09FF]').hasMatch(text) ? 'bn' : 'en';
      reset();
    });
    focus.requestFocus();
  }

  // returns [correct, total] including the current partial chunk
  List<int> counts() {
    int c = correct, n = total;
    final u = ctrl.text.runes.toList();
    final t = chunks[idx].runes.toList();
    for (int k = 0; k < u.length && k < t.length; k++) {
      n++;
      if (u[k] == t[k]) c++;
    }
    return [c, n];
  }

  double netWpm() {
    final m = elapsed / 60;
    if (m <= 0) return 0;
    return (counts()[0] / 5) / m;
  }

  double accuracy() {
    final c = counts();
    return c[1] == 0 ? 100 : c[0] * 100 / c[1];
  }

  Future<void> finish() async {
    if (finished) return;
    finished = true;
    final c = counts();
    final m = elapsed / 60;
    final gross = m > 0 ? (c[1] / 5) / m : 0.0;
    final net = m > 0 ? (c[0] / 5) / m : 0.0;
    final errors = c[1] - c[0];
    final acc = c[1] == 0 ? 100.0 : c[0] * 100 / c[1];
    final best = lang == 'bn' ? bestBn : bestEn;
    final record = net > best && c[1] > 0;
    if (record) {
      final p = await SharedPreferences.getInstance();
      await p.setDouble('best_$lang', net);
      if (lang == 'bn') {
        bestBn = net;
      } else {
        bestEn = net;
      }
    }
    if (!mounted) return;
    setState(() {});
    showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => AlertDialog(
              title: Text(record ? 'নতুন রেকর্ড! 🎉' : 'ফলাফল'),
              content: Text('নেট গতি: ${net.toStringAsFixed(1)} WPM\n'
                  'মোট গতি: ${gross.toStringAsFixed(1)} WPM\n'
                  'সঠিকতা: ${acc.toStringAsFixed(1)}%\n'
                  'ভুল: $errors টি\n'
                  'সেরা (${lang == 'bn' ? 'বাংলা' : 'English'}): '
                  '${(lang == 'bn' ? bestBn : bestEn).toStringAsFixed(1)} WPM'),
              actions: [
                TextButton(
                    onPressed: () {
                      Navigator.pop(context);
                      setState(reset);
                      focus.requestFocus();
                    },
                    child: const Text('আবার শুরু'))
              ],
            ));
  }

  void onChanged(String v) {
    if (finished) return;
    started ??= DateTime.now();
    final t = chunks[idx].runes.toList();
    final u = v.runes.toList();
    if (u.length >= t.length) {
      for (int k = 0; k < t.length; k++) {
        total++;
        if (u[k] == t[k]) correct++;
      }
      ctrl.clear();
      if (idx + 1 >= chunks.length) {
        if (limit > 0) {
          idx = 0;
        } else {
          finish();
          return;
        }
      } else {
        idx++;
      }
    }
    setState(() {});
  }

  List<InlineSpan> buildSpans() {
    final t = chunks[idx].runes.toList();
    final u = ctrl.text.runes.toList();
    final spans = <InlineSpan>[];
    for (final c in clusters(t)) {
      final s = c[0], e = c[1];
      final str = String.fromCharCodes(t.sublist(s, e));
      bool wrong = false;
      for (int k = s; k < e && k < u.length; k++) {
        if (u[k] != t[k]) wrong = true;
      }
      Color col = Colors.grey.shade600;
      Color? bg;
      if (wrong) {
        col = Colors.red.shade800;
        bg = Colors.red.withOpacity(0.25);
      } else if (u.length >= e) {
        col = Colors.green.shade700;
        bg = Colors.green.withOpacity(0.12);
      } else if (u.length > s) {
        col = Colors.orange.shade800;
      }
      if (u.length >= s && u.length < e && !wrong) {
        bg = Colors.yellow.withOpacity(0.5);
      }
      spans.add(TextSpan(text: str, style: TextStyle(color: col, backgroundColor: bg)));
    }
    return spans;
  }

  String timeLeft() {
    if (limit == 0) return '∞';
    final left = (limit - elapsed).ceil().clamp(0, limit);
    return '${left ~/ 60}:${(left % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final best = lang == 'bn' ? bestBn : bestEn;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(children: [
            Wrap(
              spacing: 8,
              runSpacing: 2,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ElevatedButton.icon(
                    onPressed: importFile,
                    icon: const Icon(Icons.file_open),
                    label: const Text('ইমপোর্ট')),
                ChoiceChip(
                    label: const Text('বাংলা'),
                    selected: fileName == 'বাংলা নমুনা',
                    onSelected: (_) => setLang('bn')),
                ChoiceChip(
                    label: const Text('English'),
                    selected: fileName == 'English sample',
                    onSelected: (_) => setLang('en')),
                DropdownButton<int>(
                  value: minutes,
                  items: const [
                    DropdownMenuItem(value: 1, child: Text('১ মিনিট')),
                    DropdownMenuItem(value: 2, child: Text('২ মিনিট')),
                    DropdownMenuItem(value: 5, child: Text('৫ মিনিট')),
                    DropdownMenuItem(value: 0, child: Text('মুক্ত')),
                  ],
                  onChanged: (v) => setState(() {
                    minutes = v!;
                    reset();
                  }),
                ),
                Text('⏱ ${timeLeft()}',
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                Text('${netWpm().toStringAsFixed(0)} WPM'),
                Text('সঠিকতা ${accuracy().toStringAsFixed(0)}%'),
                Text('সেরা ${best.toStringAsFixed(0)}'),
                IconButton(
                    onPressed: () {
                      setState(reset);
                      focus.requestFocus();
                    },
                    icon: const Icon(Icons.refresh)),
              ],
            ),
            Text('$fileName  •  শীট ${idx + 1}/${chunks.length}',
                style: const TextStyle(fontSize: 12, color: Colors.grey)),
            const Divider(height: 8),
            Expanded(
              child: GestureDetector(
                onTap: () => focus.requestFocus(),
                child: SingleChildScrollView(
                  child: Center(
                    child: RichText(
                      textAlign: TextAlign.center,
                      text: TextSpan(
                          style: const TextStyle(fontSize: 30, height: 1.6),
                          children: buildSpans()),
                    ),
                  ),
                ),
              ),
            ),
            TextField(
              controller: ctrl,
              focusNode: focus,
              autofocus: true,
              readOnly: finished,
              autocorrect: false,
              enableSuggestions: false,
              onChanged: onChanged,
              style: const TextStyle(fontSize: 22),
              decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  hintText: 'এখানে টাইপ করো — টাইমার প্রথম অক্ষর থেকে শুরু'),
            ),
          ]),
        ),
      ),
    );
  }
}
