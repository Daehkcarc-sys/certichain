import 'package:flutter_animate/flutter_animate.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/strings.dart';
import '../../core/theme/app_theme.dart';
import '../../data/services/prefs_service.dart';

/// Tâche L1 (Lina) : écran d'accueil en 3 pages, montré une seule fois.
/// Le drapeau "onboarding_done" est gardé dans SharedPreferences (Chapitre 5).
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});
  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _pages = PageController();
  int _index = 0;
  bool _finishing = false;

  static const _slides = [
    (Icons.workspace_premium_rounded, 'onb.1.title', 'onb.1.body'),
    (Icons.qr_code_2_rounded, 'onb.2.title', 'onb.2.body'),
    (Icons.auto_awesome_rounded, 'onb.3.title', 'onb.3.body'),
  ];

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    if (_finishing) return;
    setState(() => _finishing = true);
    try {
      await context.read<PrefsService>().setOnboardingDone();
      if (mounted) context.go('/login');
    } catch (_) {
      if (!mounted) return;
      setState(() => _finishing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.tr('onb.saveError'))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final last = _index == _slides.length - 1;
    final locale = context.watch<LocaleController>();
    return Scaffold(
      backgroundColor: AppColors.ink,
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(children: [
              TextButton(
                onPressed: _finishing
                    ? null
                    : () => locale.setLang(locale.lang == 'fr' ? 'en' : 'fr'),
                child: Text(
                  locale.lang == 'fr' ? 'English' : 'Français',
                  style: const TextStyle(color: AppColors.gold),
                ),
              ),
              const Spacer(),
              TextButton(
                onPressed: _finishing ? null : _finish,
                child: Text(context.t('onb.skip'), style: const TextStyle(color: Colors.white70)),
              ),
            ]),
          ),
          Expanded(
            child: PageView.builder(
              controller: _pages,
              itemCount: _slides.length,
              onPageChanged: (i) => setState(() => _index = i),
              itemBuilder: (context, i) {
                final (icon, title, body) = _slides[i];
                // Sur un petit ecran, le contenu peut defiler verticalement.
                return LayoutBuilder(
                  builder: (context, constraints) => SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: constraints.maxHeight),
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Container(
                          width: 128,
                          height: 128,
                          decoration: const BoxDecoration(color: AppColors.gold, shape: BoxShape.circle),
                          child: Icon(icon, size: 64, color: AppColors.ink),
                        ).animate(key: ValueKey(i)).scale(curve: Curves.easeOutBack, duration: 500.ms),
                        const SizedBox(height: 40),
                        Text(context.t(title), textAlign: TextAlign.center, style: AppTheme.display(28, color: Colors.white)),
                        const SizedBox(height: 16),
                        Text(context.t(body), textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, fontSize: 16, height: 1.5)),
                      ]),
                    ),
                  ),
                );
              },
            ),
          ),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 0; i < _slides.length; i++)
              AnimatedContainer(
                duration: 250.ms,
                margin: const EdgeInsets.all(4),
                width: i == _index ? 24 : 8,
                height: 8,
                decoration: BoxDecoration(color: i == _index ? AppColors.gold : Colors.white24, borderRadius: BorderRadius.circular(4)),
              ),
          ]),
          Padding(
            padding: const EdgeInsets.all(24),
            child: FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.gold, foregroundColor: AppColors.ink),
              onPressed: _finishing
                  ? null
                  : last
                      ? _finish
                      : () => _pages.nextPage(duration: 350.ms, curve: Curves.easeOut),
              child: Text(context.t(last ? 'onb.start' : 'onb.next')),
            ),
          ),
        ]),
      ),
    );
  }
}
