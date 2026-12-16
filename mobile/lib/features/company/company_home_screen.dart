import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/diploma_card.dart';
import '../../data/repositories/repositories.dart';
import '../auth/session_controller.dart';

class CompanyHomeScreen extends StatefulWidget {
  const CompanyHomeScreen({super.key});
  @override
  State<CompanyHomeScreen> createState() => _CompanyHomeScreenState();
}

class _CompanyHomeScreenState extends State<CompanyHomeScreen> {
  final _manual = TextEditingController();

  void _verifyManual() {
    final t = VerifyRepository.parse(_manual.text);
    if (t.token != null) {
      context.push('/v/${t.token}');
    } else if (t.hash != null) {
      context.push('/verify/hash/${t.hash}');
    } else {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.tr('scan.invalid'))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<SessionController>().user!;
    return Scaffold(
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 40), children: [
          Row(children: [
            Avatar(user.companyName, color: AppColors.mint),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(user.companyName, style: AppTheme.display(22)),
                Text(user.fullName, style: const TextStyle(color: AppColors.slate, fontSize: 13)),
              ]),
            ),
            IconButton(onPressed: () => context.push('/settings'), icon: const Icon(Icons.settings_outlined)),
          ]),
          const SizedBox(height: 22),
          // Scan hero
          InkWell(
            borderRadius: BorderRadius.circular(24),
            onTap: () => context.push('/scan'),
            child: Container(
              height: 170,
              decoration: BoxDecoration(color: AppColors.ink, borderRadius: BorderRadius.circular(24)),
              child: Stack(children: [
                Positioned.fill(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(24),
                    child: CustomPaint(painter: GuillochePainter(color: AppColors.gold.withValues(alpha: .14))),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(22),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                        Text(context.t('company.scan'), style: AppTheme.display(22, color: Colors.white)),
                        const SizedBox(height: 8),
                        Text(context.t('company.scanHelp'), style: const TextStyle(color: Colors.white70)),
                      ]),
                    ),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(color: AppColors.gold, borderRadius: BorderRadius.circular(20)),
                      child: const Icon(Icons.qr_code_scanner_rounded, size: 40, color: AppColors.ink),
                    ),
                  ]),
                ),
              ]),
            ),
          ),
          SectionTitle(context.t('company.manual')),
          TextField(
            controller: _manual,
            onSubmitted: (_) => _verifyManual(),
            decoration: InputDecoration(
              hintText: context.t('company.manualHint'),
              prefixIcon: const Icon(Icons.fingerprint_rounded),
              suffixIcon: IconButton(onPressed: _verifyManual, icon: const Icon(Icons.arrow_forward_rounded)),
            ),
          ),
          SectionTitle(context.t('company.search')),
          PaperCard(
            onTap: () => context.push('/company/search'),
            child: Row(children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: AppColors.goldSoft, borderRadius: BorderRadius.circular(14)),
                child: const Icon(Icons.auto_awesome_rounded, color: AppColors.ink),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(context.t('company.searchHelp'), style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Text('« ${context.t('company.searchHint')} »', style: const TextStyle(color: AppColors.slate, fontStyle: FontStyle.italic)),
                ]),
              ),
              const Icon(Icons.chevron_right_rounded),
            ]),
          ),
          const SizedBox(height: 14),
          Text(context.t('company.onlyVerified'), style: const TextStyle(color: AppColors.slate, fontSize: 12.5)),
        ]),
      ),
    );
  }
}
