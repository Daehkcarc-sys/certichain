import 'package:material_ui/material_ui.dart';

import '../../core/l10n/strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/common.dart';
import '../../data/models/models.dart';

/// Transcript + blockchain proof, reused by the student, company and university screens.
class DiplomaSections extends StatelessWidget {
  const DiplomaSections({super.key, required this.diploma, this.showTranscript = true});
  final Diploma diploma;
  final bool showTranscript;

  @override
  Widget build(BuildContext context) {
    final d = diploma;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionTitle(d.title),
      PaperCard(
        child: Column(children: [
          KeyValue(context.t('uni.student'), d.studentName),
          KeyValue(context.t('uni.field'), [d.field, if (d.specialization.isNotEmpty) d.specialization].join(' · ')),
          if (d.mention.isNotEmpty) KeyValue(context.t('diploma.mention'), d.mention),
          if (d.gpa > 0) KeyValue(context.t('diploma.gpa'), '${grade(d.gpa)} / 20'),
          KeyValue(context.t('diploma.graduated'), niceDate(d.graduationDate, context.lang)),
          KeyValue('N°', d.publicId),
        ]),
      ),
      if (showTranscript && d.courses.isNotEmpty) ...[
        SectionTitle(context.t('diploma.courses')),
        PaperCard(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
          child: Column(
            children: [
              for (final c in d.courses)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  child: Row(children: [
                    Expanded(child: Text(c.name, style: const TextStyle(fontSize: 14))),
                    _GradeChip(c.grade),
                  ]),
                ),
            ],
          ),
        ),
      ],
      if (showTranscript && d.projects.isNotEmpty) ...[
        SectionTitle(context.t('diploma.projects')),
        PaperCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: d.projects
                .map((p) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const Padding(padding: EdgeInsets.only(top: 2), child: Icon(Icons.rocket_launch_outlined, size: 18, color: AppColors.gold)),
                        const SizedBox(width: 10),
                        Expanded(child: Text(p)),
                      ]),
                    ))
                .toList(),
          ),
        ),
      ],
      SectionTitle(context.t('diploma.proof')),
      ChainProof(diploma: d),
    ]);
  }
}

class ChainProof extends StatelessWidget {
  const ChainProof({super.key, required this.diploma});
  final Diploma diploma;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(color: AppColors.ink, borderRadius: BorderRadius.circular(20)),
        child: DefaultTextStyle(
          style: const TextStyle(color: Colors.white),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Icon(Icons.link_rounded, color: AppColors.gold),
              const SizedBox(width: 8),
              Text(diploma.network.isEmpty ? 'blockchain' : diploma.network, style: const TextStyle(fontWeight: FontWeight.w700)),
              const Spacer(),
              Text('${context.t('diploma.block')} #${diploma.blockNumber}', style: const TextStyle(color: AppColors.goldSoft)),
            ]),
            const SizedBox(height: 14),
            Text(context.t('diploma.hash'), style: const TextStyle(color: Colors.white60, fontSize: 12)),
            const SizedBox(height: 4),
            SelectableText(diploma.documentHash, style: AppTheme.mono(12, color: Colors.white)),
            if (diploma.txHash.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(context.t('diploma.tx'), style: const TextStyle(color: Colors.white60, fontSize: 12)),
              const SizedBox(height: 4),
              SelectableText(diploma.txHash, style: AppTheme.mono(12, color: Colors.white70)),
            ],
          ]),
        ),
      );
}

class _GradeChip extends StatelessWidget {
  const _GradeChip(this.g);
  final double? g;
  @override
  Widget build(BuildContext context) {
    final v = g ?? 0;
    final color = v >= 16 ? AppColors.mint : (v >= 12 ? AppColors.ink : AppColors.amber);
    return Container(
      width: 54,
      padding: const EdgeInsets.symmetric(vertical: 5),
      alignment: Alignment.center,
      decoration: BoxDecoration(color: color.withValues(alpha: .08), borderRadius: BorderRadius.circular(10)),
      child: Text(grade(g), style: TextStyle(color: color, fontWeight: FontWeight.w700)),
    );
  }
}
