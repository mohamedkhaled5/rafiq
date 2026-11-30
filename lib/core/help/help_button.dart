import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:rafiq/core/help/help_texts.dart';

/// Which help pages the user has already seen (saved in a small file).
class HelpSeenStore {
  static Set<String>? _cache;

  static Future<File> _file() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/help_seen.json');
  }

  static Future<Set<String>> _load() async {
    final cached = _cache;
    if (cached != null) return cached;
    final seen = <String>{};
    try {
      final f = await _file();
      if (await f.exists()) {
        final data = jsonDecode(await f.readAsString());
        if (data is List) seen.addAll(data.map((e) => e.toString()));
      }
    } catch (_) {}
    _cache = seen;
    return seen;
  }

  /// Forgets everything: each page explains itself again on its next opening.
  static Future<void> reset() async {
    _cache = <String>{};
    try {
      final f = await _file();
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }

  static Future<bool> wasSeen(String key) async => (await _load()).contains(key);

  static Future<void> markSeen(String key) async {
    final seen = await _load();
    if (!seen.add(key)) return;
    try {
      await (await _file()).writeAsString(jsonEncode(seen.toList()), flush: true);
    } catch (_) {}
  }
}

/// The "!" button for an AppBar. Tap: a dialog in the middle of the screen
/// explains the page. The first time the page opens it shows by itself.
class HelpButton extends StatefulWidget {
  const HelpButton({super.key, required this.helpKey});

  /// Key of the text in help_texts.dart.
  final String helpKey;

  static Future<void> show(BuildContext context, String helpKey, {bool firstTime = false}) {
    final info = helpTexts[helpKey];
    if (info == null) return Future.value();
    return showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(info.title, textDirection: TextDirection.rtl),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (firstTime) ...[
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Theme.of(ctx).colorScheme.secondaryContainer,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Text(
                    'ملحوظة: الشرح ده بيظهر مرة واحدة بس. لو عايز تشوفه تاني، دوس على علامة ( ! ) اللي فوق في شريط الصفحة.',
                    textDirection: TextDirection.rtl,
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                const SizedBox(height: 14),
              ],
              Text(info.what, textDirection: TextDirection.rtl),
              const SizedBox(height: 12),
              const Text('إزاي تستخدمها:', textDirection: TextDirection.rtl, style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              for (var i = 0; i < info.steps.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text('${i + 1}. ${info.steps[i]}', textDirection: TextDirection.rtl),
                ),
              const SizedBox(height: 8),
              Text('نصيحة: ${info.tip}', textDirection: TextDirection.rtl, style: TextStyle(color: Theme.of(ctx).colorScheme.primary)),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('تمام')),
        ],
      ),
    );
  }

  @override
  State<HelpButton> createState() => _HelpButtonState();
}

class _HelpButtonState extends State<HelpButton> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _autoShow());
  }

  Future<void> _autoShow() async {
    if (await HelpSeenStore.wasSeen(widget.helpKey)) return;
    if (!mounted) return;
    // Marked first, so a rebuild or a quick reopen never shows it twice.
    await HelpSeenStore.markSeen(widget.helpKey);
    if (!mounted) return;
    await HelpButton.show(context, widget.helpKey, firstTime: true);
  }

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return IconButton(
      tooltip: 'شرح الصفحة',
      onPressed: () => HelpButton.show(context, widget.helpKey),
      icon: Container(
        width: 26,
        height: 26,
        alignment: Alignment.center,
        decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: color, width: 2)),
        child: Text('!', style: TextStyle(color: color, fontWeight: FontWeight.w900, fontSize: 16, height: 1.1)),
      ),
    );
  }
}
