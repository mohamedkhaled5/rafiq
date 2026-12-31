import 'package:rafiq/core/help/help_button.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:rafiq/features/exams/data/exam_sheet_settings.dart';

/// Lets the user choose the teacher name and the logo that are printed on
/// every exported exam (PDF and Word).
class ExamSheetSettingsScreen extends StatefulWidget {
  const ExamSheetSettingsScreen({super.key});

  @override
  State<ExamSheetSettingsScreen> createState() => _ExamSheetSettingsScreenState();
}

class _ExamSheetSettingsScreenState extends State<ExamSheetSettingsScreen> {
  final _name = TextEditingController();
  ExamSheet _sheet = const ExamSheet();
  bool _loading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final s = await ExamSheetSettings.load();
    if (!mounted) return;
    setState(() {
      _sheet = s;
      _name.text = s.teacherName;
      _loading = false;
    });
  }

  void _toast(String m) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _run(Future<void> Function() job) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await job();
      final s = await ExamSheetSettings.load();
      if (mounted) setState(() => _sheet = s);
    } catch (e) {
      _toast('حصلت مشكلة: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickLogo() => _run(() async {
        final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
        if (picked == null) return;
        final bytes = await picked.readAsBytes();
        await ExamSheetSettings.saveLogo(bytes, removeDarkBackground: _sheet.removeDarkBackground);
      });

  Future<void> _saveName() => _run(() async {
        await ExamSheetSettings.saveName(_name.text);
        _toast(_name.text.trim().isEmpty ? 'اتشال اسم المعلم من الورقة' : 'اتحفظ اسم المعلم');
      });

  @override
  Widget build(BuildContext context) {
    final logo = _sheet.logo;
    return Scaffold(
      appBar: AppBar(title: const Text('شكل ورقة الاختبار'), actions: const [HelpButton(helpKey: 'exam_sheet_settings')]),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                const Text(
                  'الاسم واللوجو بيظهروا في كل اختبار بتصدره (PDF وWord). الاتنين اختياريين.',
                  textDirection: TextDirection.rtl,
                ),
                const SizedBox(height: 20),
                TextField(
                  controller: _name,
                  textDirection: TextDirection.rtl,
                  decoration: const InputDecoration(
                    labelText: 'اسم المعلم (بيظهر تحت العنوان)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: FilledButton.icon(
                    onPressed: _busy ? null : _saveName,
                    icon: const Icon(Icons.check),
                    label: const Text('حفظ الاسم'),
                  ),
                ),
                const Divider(height: 40),
                const Text('اللوجو (بيظهر فوق الشمال في كل صفحة)',
                    style: TextStyle(fontWeight: FontWeight.bold), textDirection: TextDirection.rtl),
                const SizedBox(height: 12),
                Center(
                  child: Container(
                    width: 120,
                    height: 120,
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    alignment: Alignment.center,
                    child: logo == null
                        ? const Text('مفيش لوجو')
                        : Padding(padding: const EdgeInsets.all(8), child: Image.memory(logo)),
                  ),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _busy ? null : _pickLogo,
                  icon: const Icon(Icons.image_outlined),
                  label: Text(logo == null ? 'اختار لوجو من الموبايل' : 'غيّر اللوجو'),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('شيل الخلفية السودا حوالين اللوجو'),
                  subtitle: const Text('مفيدة لو اللوجو دايرة وحواليها أسود'),
                  value: _sheet.removeDarkBackground,
                  onChanged: _busy
                      ? null
                      : (v) => _run(() => ExamSheetSettings.setRemoveBackground(v)),
                ),
                if (logo != null)
                  TextButton.icon(
                    onPressed: _busy ? null : () => _run(ExamSheetSettings.clearLogo),
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('امسح اللوجو'),
                  ),
              ],
            ),
    );
  }
}
