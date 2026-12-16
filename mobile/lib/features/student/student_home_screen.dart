import 'package:flutter_animate/flutter_animate.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/diploma_card.dart';
import '../../data/models/models.dart';
import '../../data/repositories/repositories.dart';
import '../auth/session_controller.dart';

/// ViewModel of the wallet screen (MVVM: the screen only renders this state).
class WalletViewModel extends ChangeNotifier {
  WalletViewModel(this._repo);
  final StudentRepository _repo;
  List<Diploma> diplomas = [];
  bool loading = true;
  bool fromCache = false;
  Object? error;

  Future<void> load() async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      final (list, cached) = await _repo.wallet();
      diplomas = list;
      fromCache = cached;
    } catch (e) {
      error = e;
    }
    loading = false;
    notifyListeners();
  }
}

class StudentHomeScreen extends StatelessWidget {
  const StudentHomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (c) => WalletViewModel(c.read<StudentRepository>())..load(),
      child: const _WalletView(),
    );
  }
}

class _WalletView extends StatelessWidget {
  const _WalletView();

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<WalletViewModel>();
    final user = context.watch<SessionController>().user!;
    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: vm.load,
          child: ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 40), children: [
            Row(children: [
              Avatar(user.fullName, color: AppColors.gold),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${context.t('student.hello')} ${user.firstName}', style: AppTheme.display(22)),
                  Text(user.headline, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.slate, fontSize: 13)),
                ]),
              ),
              IconButton(onPressed: () => context.push('/settings'), icon: const Icon(Icons.settings_outlined)),
            ]),
            const SizedBox(height: 8),
            SectionTitle(
              context.t('student.wallet'),
              trailing: TextButton.icon(
                onPressed: () => context.push('/student/shares'),
                icon: const Icon(Icons.qr_code_2_rounded, size: 18),
                label: Text(context.t('student.links')),
              ),
            ),
            if (vm.fromCache) Pill(context.t('common.offline'), icon: Icons.cloud_off_rounded, color: AppColors.amber),
            if (vm.loading && vm.diplomas.isEmpty)
              const Padding(padding: EdgeInsets.all(60), child: LoadingView())
            else if (vm.error != null)
              ErrorView(error: vm.error!, onRetry: vm.load)
            else if (vm.diplomas.isEmpty)
              Padding(padding: const EdgeInsets.all(40), child: Text(context.t('student.empty'), textAlign: TextAlign.center))
            else
              for (final (i, d) in vm.diplomas.indexed)
                Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: DiplomaCard(
                    diploma: d,
                    revokedLabel: context.t('diploma.revoked'),
                    onTap: () async {
                      await context.push('/student/diploma', extra: d);
                      vm.load();
                    },
                  ).animate().fadeIn(delay: (120 * i).ms, duration: 400.ms).slideY(begin: .12, curve: Curves.easeOutCubic),
                ),
            const SizedBox(height: 18),
            const _VisibilityTile(),
          ]),
        ),
      ),
    );
  }
}

class _VisibilityTile extends StatefulWidget {
  const _VisibilityTile();
  @override
  State<_VisibilityTile> createState() => _VisibilityTileState();
}

class _VisibilityTileState extends State<_VisibilityTile> {
  @override
  Widget build(BuildContext context) {
    final user = context.watch<SessionController>().user!;
    return Card(
      child: SwitchListTile(
        value: user.openToWork,
        title: Text(context.t('student.visible'), style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(context.t('student.visibleHelp')),
        secondary: const Icon(Icons.travel_explore_rounded),
        onChanged: (v) async {
          final session = context.read<SessionController>();
          try {
            await context.read<StudentRepository>().setOpenToWork(v);
            session.refreshFromPrefs();
          } catch (e) {
            if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
          }
        },
      ),
    );
  }
}
