import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common.dart';
import '../../data/models/models.dart';
import '../../data/repositories/repositories.dart';

/// Shows the LLM skill analysis of a diploma (by id, or through a share token).
class AiSummaryCard extends StatefulWidget {
  const AiSummaryCard({super.key, this.diplomaId, this.shareToken});
  final int? diplomaId;
  final String? shareToken;

  @override
  State<AiSummaryCard> createState() => _AiSummaryCardState();
}

class _AiSummaryCardState extends State<AiSummaryCard> {
  late Future<SkillAnalysis> _future;
  String? _lang;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final lang = context.watch<LocaleController>().lang;
    if (lang != _lang) {
      _lang = lang;
      _future = _load();
    }
  }

  Future<SkillAnalysis> _load({bool refresh = false}) {
    final repo = context.read<AiRepository>();
    return widget.shareToken != null
        ? repo.sharedSummary(widget.shareToken!, _lang!)
        : repo.summary(widget.diplomaId!, _lang!, refresh: refresh);
  }

  @override
  Widget build(BuildContext context) {
    return PaperCard(
      child: FutureBuilder<SkillAnalysis>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return SizedBox(height: 120, child: LoadingView(message: context.t('ai.loading')));
          }
          if (snap.hasError) return ErrorView(error: snap.error!, onRetry: () => setState(() => _future = _load()));
          final a = snap.data!;
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: AppColors.goldSoft, borderRadius: BorderRadius.circular(12)),
                child: const Icon(Icons.auto_awesome_rounded, color: AppColors.ink, size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(child: Text(context.t('ai.title'), style: AppTheme.display(17))),
              if (widget.diplomaId != null)
                IconButton(
                  tooltip: 'refresh',
                  onPressed: () => setState(() => _future = _load(refresh: true)),
                  icon: const Icon(Icons.refresh_rounded, color: AppColors.slate),
                ),
            ]),
            const SizedBox(height: 12),
            Text(a.summary, style: const TextStyle(fontSize: 15, height: 1.5)),
            const SizedBox(height: 16),
            ...a.categories.take(5).map((c) => _ScoreBar(label: '${c['label']}', score: (c['score'] as num).toDouble(), evidence: (c['evidence'] as List).first.toString())),
            if (a.jobTitles.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(context.t('ai.jobs'), style: const TextStyle(color: AppColors.slate, fontSize: 13, fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: a.jobTitles.map((j) => Chip(label: Text(j), avatar: const Icon(Icons.work_outline_rounded, size: 16))).toList()),
            ],
            const SizedBox(height: 14),
            Text('${context.t('ai.by')} ${a.usedLlm ? a.provider : context.t('ai.rules')}',
                style: const TextStyle(color: AppColors.slate, fontSize: 11.5)),
          ]).animate().fadeIn(duration: 350.ms);
        },
      ),
    );
  }
}

class _ScoreBar extends StatelessWidget {
  const _ScoreBar({required this.label, required this.score, required this.evidence});
  final String label;
  final double score;
  final String evidence;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600))),
            Text('${(score * 100).round()}%', style: const TextStyle(color: AppColors.slate, fontWeight: FontWeight.w600)),
          ]),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: score),
              duration: const Duration(milliseconds: 900),
              curve: Curves.easeOutCubic,
              builder: (_, v, _) => LinearProgressIndicator(
                value: v,
                minHeight: 7,
                backgroundColor: AppColors.line,
                color: Color.lerp(AppColors.gold, AppColors.mint, v)!,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(evidence, style: const TextStyle(color: AppColors.slate, fontSize: 12)),
        ]),
      );
}
