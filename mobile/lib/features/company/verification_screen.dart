import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common.dart';
import '../../data/models/models.dart';
import '../../data/repositories/repositories.dart';
import '../../data/services/native_bridge.dart';
import '../common/ai_summary_card.dart';
import '../common/diploma_sections.dart';

/// Result of a verification (by share token, by hash, or a document already checked).
class VerificationScreen extends StatefulWidget {
  const VerificationScreen({super.key, this.token, this.hash, this.preloaded});
  final String? token;
  final String? hash;
  final VerificationResult? preloaded;

  @override
  State<VerificationScreen> createState() => _VerificationScreenState();
}

class _VerificationScreenState extends State<VerificationScreen> {
  late Future<VerificationResult> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<VerificationResult> _load() async {
    if (widget.preloaded != null) return widget.preloaded!;
    final repo = context.read<VerifyRepository>();
    final lang = context.lang;
    // A short pause lets the "querying the blockchain" animation be seen in the demo.
    final results = await Future.wait([
      widget.token != null ? repo.byShare(widget.token!, lang) : repo.byHash(widget.hash!, lang),
      Future.delayed(const Duration(milliseconds: 900)),
    ]);
    return results.first as VerificationResult;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.t('verify.title'))),
      body: FutureBuilder<VerificationResult>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return _Querying(text: context.t('verify.checking'));
          if (snap.hasError) return ErrorView(error: snap.error!, onRetry: () => setState(() => _future = _load()));
          return _ResultView(result: snap.data!);
        },
      ),
    );
  }
}

class _Querying extends StatelessWidget {
  const _Querying({required this.text});
  final String text;
  @override
  Widget build(BuildContext context) => Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.link_rounded, size: 56, color: AppColors.ink)
              .animate(onPlay: (c) => c.repeat())
              .rotate(duration: 1400.ms, curve: Curves.easeInOut),
          const SizedBox(height: 18),
          Text(text, style: const TextStyle(color: AppColors.slate)),
        ]),
      );
}

class _ResultView extends StatelessWidget {
  const _ResultView({required this.result});
  final VerificationResult result;

  @override
  Widget build(BuildContext context) {
    final color = AppColors.verdict(result.verdict);
    final d = result.diploma;
    final icon = switch (result.verdict) {
      'authentic' => Icons.verified_rounded,
      'revoked' => Icons.block_rounded,
      'tampered' => Icons.gpp_bad_rounded,
      _ => Icons.help_outline_rounded,
    };
    return ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 40), children: [
      // The seal
      Container(
        padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
        decoration: BoxDecoration(color: color.withValues(alpha: .08), borderRadius: BorderRadius.circular(24)),
        child: Column(children: [
          Container(
            width: 96,
            height: 96,
            decoration: BoxDecoration(shape: BoxShape.circle, color: color, boxShadow: [BoxShadow(color: color.withValues(alpha: .35), blurRadius: 28)]),
            child: Icon(icon, color: Colors.white, size: 54),
          ).animate().scale(begin: const Offset(.4, .4), duration: 550.ms, curve: Curves.elasticOut).rotate(begin: -.08),
          const SizedBox(height: 16),
          Text(result.verdictText, textAlign: TextAlign.center, style: AppTheme.display(22, color: color)),
          if (d != null) ...[
            const SizedBox(height: 6),
            Text('${d.studentName} · ${d.university.name}', textAlign: TextAlign.center, style: const TextStyle(color: AppColors.slate)),
          ],
          if (result.simulated) const SimulatedBanner(),
        ]),
      ),
      const SizedBox(height: 16),
      PaperCard(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
        child: Column(children: [
          for (final (i, c) in result.checks.indexed)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(c.ok ? Icons.check_circle_rounded : Icons.cancel_rounded, color: c.ok ? AppColors.mint : AppColors.coral),
              title: Text(c.label, style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: c.detail.isEmpty || c.key == 'document_integrity' ? null : Text(c.detail),
            ).animate().fadeIn(delay: (250 + 180 * i).ms).slideX(begin: .1),
        ]),
      ),
      if ((result.chain['revokeReason'] ?? '').toString().isNotEmpty) ...[
        const SizedBox(height: 12),
        PaperCard(child: KeyValue(context.t('verify.reason'), '${result.chain['revokeReason']}')),
      ],
      if (result.changes.isNotEmpty) ...[
        SectionTitle(context.t('verify.changes')),
        PaperCard(
          child: Column(children: [
            for (final c in result.changes)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${c['field']}', style: AppTheme.mono(12.5, color: AppColors.ink)),
                  const SizedBox(height: 4),
                  Row(children: [
                    Expanded(child: Text('${context.t('verify.official')}: ${c['official']}', style: const TextStyle(color: AppColors.mint))),
                    Expanded(child: Text('${context.t('verify.submitted')}: ${c['submitted']}', style: const TextStyle(color: AppColors.coral))),
                  ]),
                ]),
              ),
          ]),
        ),
      ],
      if (d != null && result.verdict == 'authentic' && result.shareToken != null) ...[
        const SizedBox(height: 16),
        AiSummaryCard(shareToken: result.shareToken),
      ],
      if (d != null) ...[
        DiplomaSections(diploma: d, showTranscript: d.courses.isNotEmpty),
        if (result.verdict == 'authentic' && result.shareToken != null) ...[
          const SizedBox(height: 18),
          OutlinedButton.icon(
            onPressed: () => context.read<NativeBridge>().sendEmail(
                  '',
                  'CertiChain - ${d.title}',
                  '${d.studentName}\n${d.title}\n${d.university.name}\n${result.documentHash}',
                ),
            icon: const Icon(Icons.mail_outline_rounded),
            label: Text(context.t('company.contact')),
          ),
        ],
      ],
    ]);
  }
}
