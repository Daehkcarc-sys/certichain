import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/canonical_hash.dart';
import '../../core/widgets/common.dart';
import '../../data/models/models.dart';
import '../../data/repositories/repositories.dart';
import '../company/verification_screen.dart';

/// Live demo for the jury: edit the official document and watch the SHA-256
/// fingerprint (computed on the phone) stop matching the one on the blockchain.
class ForgeLabScreen extends StatefulWidget {
  const ForgeLabScreen({super.key, required this.diploma});
  final Diploma diploma;
  @override
  State<ForgeLabScreen> createState() => _ForgeLabScreenState();
}

class _ForgeLabScreenState extends State<ForgeLabScreen> {
  Map<String, dynamic>? _doc;
  Object? _error;
  final _name = TextEditingController();
  final _mention = TextEditingController();
  final _gpa = TextEditingController();
  bool _asking = false;

  @override
  void initState() {
    super.initState();
    context.read<StudentRepository>().document(widget.diploma.id).then((doc) {
      final degree = doc['degree'] as Map;
      _name.text = (doc['student'] as Map)['fullName'] as String;
      _mention.text = degree['mention'] as String;
      _gpa.text = '${degree['gpa']}';
      setState(() => _doc = doc);
    }).catchError((Object e) => setState(() => _error = e));
  }

  Map<String, dynamic> get _edited {
    final doc = _deepCopy(_doc!);
    (doc['student'] as Map)['fullName'] = _name.text;
    final degree = doc['degree'] as Map;
    degree['mention'] = _mention.text;
    final original = degree['gpa'];
    final parsed = double.tryParse(_gpa.text.replaceAll(',', '.'));
    // The backend writes numbers as fixed strings ("16.42"), so we do the same.
    final edited = parsed?.toStringAsFixed(2);
    degree['gpa'] = (edited == null || edited == '$original') ? original : edited;
    return doc;
  }

  Map<String, dynamic> _deepCopy(Map<String, dynamic> m) =>
      m.map((k, v) => MapEntry(k, v is Map<String, dynamic> ? _deepCopy(v) : (v is List ? List.of(v) : v)));

  Future<void> _ask() async {
    setState(() => _asking = true);
    try {
      final r = await context.read<VerifyRepository>().byDocument(_edited, context.lang);
      if (!mounted) return;
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => VerificationScreen(preloaded: r)));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) setState(() => _asking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.t('forge.title'))),
      body: _error != null
          ? ErrorView(error: _error!)
          : _doc == null
              ? const LoadingView()
              : ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 40), children: [
                  Text(context.t('forge.intro'), style: const TextStyle(color: AppColors.slate, height: 1.4)),
                  const SizedBox(height: 18),
                  TextField(controller: _name, onChanged: (_) => setState(() {}), decoration: InputDecoration(labelText: context.t('uni.studentName'))),
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(child: TextField(controller: _mention, onChanged: (_) => setState(() {}), decoration: InputDecoration(labelText: context.t('diploma.mention')))),
                    const SizedBox(width: 10),
                    SizedBox(
                      width: 110,
                      child: TextField(
                        controller: _gpa,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(labelText: context.t('diploma.gpa')),
                      ),
                    ),
                  ]),
                  const SizedBox(height: 22),
                  _HashPanel(local: fingerprint(_edited), anchored: widget.diploma.documentHash),
                  const SizedBox(height: 22),
                  FilledButton.icon(
                    onPressed: _asking ? null : _ask,
                    icon: const Icon(Icons.travel_explore_rounded),
                    label: Text(context.t('forge.ask')),
                  ),
                ]),
    );
  }
}

class _HashPanel extends StatelessWidget {
  const _HashPanel({required this.local, required this.anchored});
  final String local;
  final String anchored;

  @override
  Widget build(BuildContext context) {
    final same = local == anchored;
    final color = same ? AppColors.mint : AppColors.coral;
    return PaperCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(context.t('forge.anchored'), style: const TextStyle(color: AppColors.slate, fontSize: 12.5)),
        const SizedBox(height: 4),
        Text(anchored, style: AppTheme.mono(12, color: AppColors.ink)),
        const SizedBox(height: 14),
        Text(context.t('forge.local'), style: const TextStyle(color: AppColors.slate, fontSize: 12.5)),
        const SizedBox(height: 4),
        // Characters that differ from the anchored hash are highlighted
        Text.rich(TextSpan(children: [
          for (var i = 0; i < local.length; i++)
            TextSpan(
              text: local[i],
              style: AppTheme.mono(12, color: i < anchored.length && anchored[i] == local[i] ? AppColors.ink : AppColors.coral),
            ),
        ])),
        const SizedBox(height: 14),
        Row(children: [
          Icon(same ? Icons.check_circle_rounded : Icons.error_rounded, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              same ? context.t('forge.match') : '${context.t('forge.mismatch')} (${hexDistance(local, anchored)}/66)',
              style: TextStyle(color: color, fontWeight: FontWeight.w700),
            ),
          ),
        ]).animate(key: ValueKey(same)).shake(hz: same ? 0 : 4, duration: 350.ms),
      ]),
    );
  }
}
