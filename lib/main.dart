import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations(
      [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  runApp(const MaterialApp(debugShowCheckedModeBanner: false, home: Typing()));
}

const sample =
    'বাংলা আমাদের মাতৃভাষা। এই ভাষার জন্য আমরা প্রাণ দিয়েছি। টাইপিং অনুশীলনের জন্য উপরের ইমপোর্ট বোতাম চেপে নিজের টেক্সট ফাইল নির্বাচন করো।';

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
  List<String> chunks = makeChunks(sample);
  int idx = 0, correct = 0, total = 0;
  String fileName = 'নমুনা টেক্সট';
  DateTime? started;

  Future<void> importFile() async {
    final r = await FilePicker.platform
        .pickFiles(type: FileType.any, withData: true);
    if (r == null || r.files.single.bytes == null) return;
    final text = utf8.decode(r.files.single.bytes!, allowMalformed: true);
    final c = makeChunks(text.replaceAll('\uFEFF', ''));
    if (c.isEmpty) return;
    setState(() {
      chunks = c;
      fileName = r.files.single.name;
      reset();
    });
    focus.requestFocus();
  }

  void reset() {
    idx = 0;
    correct = 0;
    total = 0;
    started = null;
    ctrl.clear();
  }

  double get wpm {
    if (started == null) return 0;
    final m = DateTime.now().difference(started!).inMilliseconds / 60000;
    if (m <= 0) return 0;
    final typed = total + ctrl.text.runes.length;
    return (typed / 5) / m;
  }

  double get acc {
    final u = ctrl.text.runes.toList();
    final t = chunks[idx].runes.toList();
    int c = correct, n = total;
    for (int k = 0; k < u.length && k < t.length; k++) {
      n++;
      if (u[k] == t[k]) c++;
    }
    return n == 0 ? 100 : c * 100 / n;
  }

  void onChanged(String v) {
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
        final w = wpm, a = total == 0 ? 100 : correct * 100 / total;
        showDialog(
            context: context,
            builder: (_) => AlertDialog(
                  title: const Text('সম্পন্ন!'),
                  content: Text(
                      'গতি: ${w.toStringAsFixed(1)} WPM\nসঠিকতা: ${a.toStringAsFixed(1)}%'),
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
      spans.add(TextSpan(
          text: str, style: TextStyle(color: col, backgroundColor: bg)));
    }
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(children: [
            Row(children: [
              ElevatedButton.icon(
                  onPressed: importFile,
                  icon: const Icon(Icons.file_open),
                  label: const Text('ইমপোর্ট')),
              const SizedBox(width: 10),
              Expanded(
                  child: Text('$fileName  •  শীট ${idx + 1}/${chunks.length}',
                      overflow: TextOverflow.ellipsis)),
              Text('গতি ${wpm.toStringAsFixed(0)} WPM   সঠিকতা ${acc.toStringAsFixed(0)}%'),
              IconButton(
                  onPressed: () {
                    setState(reset);
                    focus.requestFocus();
                  },
                  icon: const Icon(Icons.refresh)),
            ]),
            const Divider(),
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
              autocorrect: false,
              enableSuggestions: false,
              onChanged: onChanged,
              style: const TextStyle(fontSize: 22),
              decoration: const InputDecoration(
                  border: OutlineInputBorder(), hintText: 'এখানে টাইপ করো'),
            ),
          ]),
        ),
      ),
    );
  }
}
