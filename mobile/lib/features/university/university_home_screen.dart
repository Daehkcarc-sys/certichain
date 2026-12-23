import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/common.dart';
import '../../data/models/models.dart';
import '../../data/repositories/repositories.dart';
import '../auth/session_controller.dart';

class UniversityViewModel extends ChangeNotifier {
  UniversityViewModel(this._repo);
  final UniversityRepository _repo;
  Map<String, dynamic>? stats;
  Map<String, dynamic>? insights; // task M1, optional: the dashboard works without it
  List<Diploma> diplomas = [];
  bool loading = true;
  Object? error;
  String query = '';

  Future<void> load() async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      final results = await Future.wait([_repo.stats(), _repo.diplomas(q: query)]);
      stats = results[0] as Map<String, dynamic>;
      diplomas = results[1] as List<Diploma>;
    } catch (e) {
      error = e;
    }
    try {
      insights = await _repo.insights();
    } catch (_) {
      insights = null;
    }
    loading = false;
    notifyListeners();
  }

  Future<void> search(String q) async {
    query = q;
    diplomas = await _repo.diplomas(q: q);
    notifyListeners();
  }
}

class UniversityHomeScreen extends StatelessWidget {
  const UniversityHomeScreen({super.key});
  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
        create: (c) => UniversityViewModel(c.read<UniversityRepository>())..load(),
        child: const _UniversityView(),
      );
}

class _UniversityView extends StatelessWidget {
  const _UniversityView();

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<UniversityViewModel>();
    final user = context.watch<SessionController>().user!;
    final uni = user.university ?? {};
    final color = hexColor('${uni['color'] ?? '#1B3A6B'}');
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.gold,
        foregroundColor: AppColors.ink,
        onPressed: () async {
          final issued = await context.push<bool>('/university/issue');
          if (issued == true) vm.load();
        },
        icon: const Icon(Icons.workspace_premium_rounded),
        label: Text(context.t('uni.issue')),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: vm.load,
          child: ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 100), children: [
            Row(children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(12)),
                child: Text('${uni['code'] ?? ''}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
              ),
              const SizedBox(width: 12),
              Expanded(child: Text('${uni['name'] ?? ''}', style: AppTheme.display(18), maxLines: 2)),
              IconButton(onPressed: () => context.push('/settings'), icon: const Icon(Icons.settings_outlined)),
            ]),
            if (vm.loading && vm.stats == null) const Padding(padding: EdgeInsets.all(60), child: LoadingView()),
            if (vm.error != null) ErrorView(error: vm.error!, onRetry: vm.load),
            if (vm.stats != null) ...[
              SectionTitle(context.t('uni.dashboard')),
              Row(children: [
                _Stat(label: context.t('uni.issued'), value: '${vm.stats!['issued']}', icon: Icons.workspace_premium_outlined),
                const SizedBox(width: 10),
                _Stat(label: context.t('uni.revoked'), value: '${vm.stats!['revoked']}', icon: Icons.block_outlined, color: AppColors.crimson),
                const SizedBox(width: 10),
                _Stat(label: context.t('uni.verifications'), value: '${vm.stats!['verifications']}', icon: Icons.fact_check_outlined, color: AppColors.mint),
              ]),
              _ChainStrip(chain: (vm.stats!['chain'] as Map).cast<String, dynamic>()),
              if (vm.insights != null) ...[
                SectionTitle(context.t('uni.insights')),
                _InsightsCard(data: vm.insights!),
              ],
              if ((vm.stats!['recentVerifications'] as List).isNotEmpty) ...[
                SectionTitle(context.t('company.recent')),
                PaperCard(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  child: Column(children: [
                    for (final v in (vm.stats!['recentVerifications'] as List).take(4))
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        leading: Icon(Icons.circle, size: 12, color: AppColors.verdict('${v['verdict']}')),
                        title: Text('${v['student']}', style: const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text('${v['diploma']} · ${v['method']}'),
                        trailing: Text(niceDate('${v['at']}', context.lang), style: const TextStyle(fontSize: 12, color: AppColors.slate)),
                      ),
                  ]),
                ),
              ],
              SectionTitle(context.t('uni.registry')),
              TextField(
                onChanged: vm.search,
                decoration: InputDecoration(hintText: context.t('uni.searchHint'), prefixIcon: const Icon(Icons.search_rounded)),
              ),
              const SizedBox(height: 10),
              for (final d in vm.diplomas)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: PaperCard(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    onTap: () async {
                      final changed = await context.push<bool>('/university/diploma', extra: d);
                      if (changed == true) vm.load();
                    },
                    child: Row(children: [
                      Avatar(d.studentName, size: 40, color: d.revoked ? AppColors.crimson : color),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(d.studentName, style: const TextStyle(fontWeight: FontWeight.w700)),
                          Text('${d.publicId} · ${d.field}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.slate, fontSize: 12.5)),
                        ]),
                      ),
                      if (d.revoked) Pill(context.t('diploma.revoked'), color: AppColors.crimson) else Text('#${d.blockNumber}', style: AppTheme.mono(12)),
                    ]),
                  ),
                ),
            ],
          ]),
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, required this.icon, this.color = AppColors.ink});
  final String label;
  final String value;
  final IconData icon;
  final Color color;
  @override
  Widget build(BuildContext context) => Expanded(
        child: PaperCard(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(height: 10),
            Text(value, style: AppTheme.display(26, color: color)),
            Text(label, style: const TextStyle(color: AppColors.slate, fontSize: 12)),
          ]),
        ),
      );
}

class _ChainStrip extends StatelessWidget {
  const _ChainStrip({required this.chain});
  final Map<String, dynamic> chain;
  @override
  Widget build(BuildContext context) {
    final simulated = chain['simulated'] == true;
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: AppColors.ink, borderRadius: BorderRadius.circular(16)),
      child: Row(children: [
        Icon(Icons.circle, size: 10, color: simulated ? AppColors.amber : AppColors.mint),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            simulated ? context.t('common.simulated') : '${chain['network']} · chainId ${chain['chainId']} · ${context.t('diploma.block')} #${chain['latestBlock']}',
            style: const TextStyle(color: Colors.white, fontSize: 13),
          ),
        ),
        if (chain['contract'] != null) Text(shortHash('${chain['contract']}', head: 6, tail: 4), style: AppTheme.mono(11, color: AppColors.goldSoft)),
      ]),
    );
  }
}

/// Task M1 (Maryem): last 14 days of verifications from GET /api/university/insights.
/// One bar per day (green = authentic, red = a problem was found), then the split by method.
class _InsightsCard extends StatelessWidget {
  const _InsightsCard({required this.data});
  final Map<String, dynamic> data;

  @override
  Widget build(BuildContext context) {
    final days = (data['days'] as List).cast<Map>();
    final byMethod = (data['byMethod'] as Map).cast<String, dynamic>();
    final peak = days.fold<int>(1, (m, d) => (d['total'] as int) > m ? d['total'] as int : m);
    return PaperCard(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text('${data['total']}', style: AppTheme.display(26)),
          const SizedBox(width: 8),
          Expanded(child: Text(context.t('uni.insightsSub'), style: const TextStyle(color: AppColors.slate, fontSize: 12.5))),
        ]),
        const SizedBox(height: 14),
        SizedBox(
          height: 72,
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (final d in days)
              Expanded(
                child: Tooltip(
                  message: '${d['date']} : ${d['total']}',
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                      _bar((d['total'] as int) - (d['authentic'] as int), peak, AppColors.crimson),
                      _bar(d['authentic'] as int, peak, AppColors.mint),
                      if (d['total'] == 0) Container(height: 2, color: AppColors.line),
                    ]),
                  ),
                ),
              ),
          ]),
        ),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 6, children: [
          for (final m in const ['qr', 'hash', 'document'])
            Pill('${context.t('uni.method.$m')} · ${byMethod[m] ?? 0}', color: AppColors.inkSoft),
        ]),
      ]),
    );
  }

  static Widget _bar(int count, int peak, Color color) => count <= 0
      ? const SizedBox.shrink()
      : Container(
          height: 64 * count / peak,
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
        );
}
