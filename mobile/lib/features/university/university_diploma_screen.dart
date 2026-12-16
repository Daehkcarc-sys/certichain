import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/diploma_card.dart';
import '../../data/models/models.dart';
import '../../data/repositories/repositories.dart';
import '../common/ai_summary_card.dart';
import '../common/diploma_sections.dart';

class UniversityDiplomaScreen extends StatefulWidget {
  const UniversityDiplomaScreen({super.key, required this.diploma});
  final Diploma diploma;
  @override
  State<UniversityDiplomaScreen> createState() => _UniversityDiplomaScreenState();
}

class _UniversityDiplomaScreenState extends State<UniversityDiplomaScreen> {
  late Diploma _d = widget.diploma;
  bool _changed = false;

  Future<void> _revoke() async {
    final reason = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(context.tr('uni.revoke')),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(context.tr('uni.revokeWarn'), style: const TextStyle(color: AppColors.slate)),
          const SizedBox(height: 14),
          TextField(controller: reason, autofocus: true, decoration: InputDecoration(labelText: context.tr('uni.revokeReason'))),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(context.tr('common.cancel'))),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.crimson, minimumSize: const Size(0, 44)),
            onPressed: () => Navigator.pop(ctx, reason.text.trim().length >= 3),
            child: Text(context.tr('uni.revoke')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      final d = await context.read<UniversityRepository>().revoke(_d.id, reason.text.trim());
      setState(() {
        _d = d;
        _changed = true;
      });
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) context.pop(_changed);
      },
      child: Scaffold(
        appBar: AppBar(title: Text(_d.publicId, style: AppTheme.mono(15, color: AppColors.ink))),
        body: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 40), children: [
          DiplomaCard(diploma: _d, revokedLabel: context.t('diploma.revoked')),
          const SizedBox(height: 18),
          AiSummaryCard(diplomaId: _d.id),
          DiplomaSections(diploma: _d),
          if (!_d.revoked) ...[
            const SizedBox(height: 24),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(foregroundColor: AppColors.crimson, side: const BorderSide(color: AppColors.crimson)),
              onPressed: _revoke,
              icon: const Icon(Icons.block_rounded),
              label: Text(context.t('uni.revoke')),
            ),
          ],
        ]),
      ),
    );
  }
}
