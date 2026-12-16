import 'package:flutter_animate/flutter_animate.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common.dart';
import '../../data/models/models.dart';
import '../../data/repositories/repositories.dart';

class _CourseRow {
  final name = TextEditingController();
  final grade = TextEditingController();
}

class IssueDiplomaScreen extends StatefulWidget {
  const IssueDiplomaScreen({super.key});
  @override
  State<IssueDiplomaScreen> createState() => _IssueDiplomaScreenState();
}

class _IssueDiplomaScreenState extends State<IssueDiplomaScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _title = TextEditingController(text: "Diplôme National d'Ingénieur en Informatique");
  final _field = TextEditingController();
  final _spec = TextEditingController();
  final _date = TextEditingController(text: '${DateTime.now().year}-07-10');
  final _project = TextEditingController();
  String _level = 'Ingénieur';
  String _mention = 'Bien';
  final _courses = [_CourseRow()];
  bool _busy = false;

  double get _gpa {
    final grades = _courses.map((c) => double.tryParse(c.grade.text.replaceAll(',', '.'))).whereType<double>().toList();
    return grades.isEmpty ? 0 : grades.reduce((a, b) => a + b) / grades.length;
  }

  String? _required(String? v) => (v == null || v.trim().isEmpty) ? context.tr('uni.required') : null;

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      final d = await context.read<UniversityRepository>().issue({
        'student_name': _name.text.trim(),
        'student_email': _email.text.trim(),
        'title': _title.text.trim(),
        'level': _level,
        'field': _field.text.trim(),
        'specialization': _spec.text.trim(),
        'mention': _mention,
        'gpa': double.parse(_gpa.toStringAsFixed(2)),
        'graduation_date': _date.text.trim(),
        'courses': [
          for (final c in _courses)
            if (c.name.text.trim().isNotEmpty)
              {'name': c.name.text.trim(), 'grade': double.tryParse(c.grade.text.replaceAll(',', '.')), 'credits': 4},
        ],
        'projects': [if (_project.text.trim().isNotEmpty) _project.text.trim()],
      });
      if (!mounted) return;
      await _success(d);
      if (mounted) context.pop(true);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _success(Diploma d) => showDialog(
        context: context,
        builder: (_) => AlertDialog(
          icon: const Icon(Icons.verified_rounded, color: AppColors.mint, size: 56).animate().scale(curve: Curves.elasticOut, duration: 700.ms),
          title: Text('${context.tr('uni.issuedOk')} #${d.blockNumber}', textAlign: TextAlign.center),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            KeyValue('N°', d.publicId),
            KeyValue('SHA-256', d.documentHash, mono: true, copyable: true),
            KeyValue(context.tr('diploma.tx'), d.txHash, mono: true, copyable: true),
          ]),
          actions: [FilledButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('common.close')))],
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.t('uni.issue'))),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 40), children: [
          SectionTitle(context.t('uni.student')),
          TextFormField(controller: _name, validator: _required, decoration: InputDecoration(labelText: context.t('uni.studentName'))),
          const SizedBox(height: 10),
          TextFormField(
            controller: _email,
            validator: (v) => (v == null || !v.contains('@')) ? context.tr('uni.required') : null,
            keyboardType: TextInputType.emailAddress,
            decoration: InputDecoration(labelText: context.t('uni.studentEmail')),
          ),
          SectionTitle(context.t('uni.degree')),
          TextFormField(controller: _title, validator: _required, decoration: InputDecoration(labelText: context.t('uni.title'))),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: _level,
                decoration: InputDecoration(labelText: context.t('uni.level')),
                items: const ['Licence', 'Ingénieur', 'Master', 'Doctorat', 'Certificat'].map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
                onChanged: (v) => setState(() => _level = v!),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: _mention,
                decoration: InputDecoration(labelText: context.t('diploma.mention')),
                items: const ['Passable', 'Assez Bien', 'Bien', 'Très Bien'].map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
                onChanged: (v) => setState(() => _mention = v!),
              ),
            ),
          ]),
          const SizedBox(height: 10),
          TextFormField(controller: _field, validator: _required, decoration: InputDecoration(labelText: context.t('uni.field'))),
          const SizedBox(height: 10),
          TextFormField(controller: _spec, decoration: InputDecoration(labelText: context.t('uni.spec'))),
          const SizedBox(height: 10),
          TextFormField(
            controller: _date,
            validator: (v) => RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(v ?? '') ? null : 'AAAA-MM-JJ',
            decoration: InputDecoration(labelText: context.t('uni.date')),
          ),
          SectionTitle(context.t('diploma.courses'), trailing: Text('${context.t('diploma.gpa')} ${_gpa.toStringAsFixed(2)}/20', style: const TextStyle(fontWeight: FontWeight.w700))),
          for (final (i, c) in _courses.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(children: [
                Expanded(child: TextFormField(controller: c.name, decoration: InputDecoration(labelText: '${context.t('uni.courseName')} ${i + 1}'))),
                const SizedBox(width: 8),
                SizedBox(
                  width: 92,
                  child: TextFormField(
                    controller: c.grade,
                    onChanged: (_) => setState(() {}),
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    validator: (v) {
                      if (v == null || v.isEmpty) return null;
                      final g = double.tryParse(v.replaceAll(',', '.'));
                      return (g == null || g < 0 || g > 20) ? '0–20' : null;
                    },
                    decoration: InputDecoration(labelText: context.t('uni.grade')),
                  ),
                ),
                if (_courses.length > 1)
                  IconButton(onPressed: () => setState(() => _courses.removeAt(i)), icon: const Icon(Icons.remove_circle_outline, color: AppColors.slate)),
              ]),
            ),
          TextButton.icon(onPressed: () => setState(() => _courses.add(_CourseRow())), icon: const Icon(Icons.add_rounded), label: Text(context.t('uni.addCourse'))),
          const SizedBox(height: 10),
          TextFormField(controller: _project, maxLines: 2, decoration: InputDecoration(labelText: context.t('uni.project'))),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: _busy ? null : _submit,
            icon: _busy
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                : const Icon(Icons.draw_rounded),
            label: Text(_busy ? context.t('uni.anchoring') : context.t('uni.sign')),
          ),
        ]),
      ),
    );
  }
}
