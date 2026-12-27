import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'core/theme/app_theme.dart';
import 'data/models/models.dart';
import 'features/auth/login_screen.dart';
import 'features/auth/session_controller.dart';
import 'features/auth/settings_screen.dart';
import 'data/services/prefs_service.dart';
import 'features/onboarding/onboarding_screen.dart';
import 'features/company/company_home_screen.dart';
import 'features/company/scan_screen.dart';
import 'features/company/search_screen.dart';
import 'features/company/verification_screen.dart';
import 'features/student/diploma_detail_screen.dart';
import 'features/student/forge_lab_screen.dart';
import 'features/student/shares_screen.dart';
import 'features/student/student_home_screen.dart';
import 'features/university/issue_diploma_screen.dart';
import 'features/university/university_diploma_screen.dart';
import 'features/university/university_home_screen.dart';

/// Ne bloque jamais un lien de verification, meme au premier lancement.
String? onboardingRedirect({
  required bool onboardingDone,
  required String location,
}) {
  if (location.startsWith('/v/') || location.startsWith('/verify/')) {
    return null;
  }
  if (!onboardingDone && location != '/onboarding') {
    return '/onboarding';
  }
  if (onboardingDone && location == '/onboarding') {
    return '/login';
  }
  return null;
}

class CertiChainApp extends StatefulWidget {
  const CertiChainApp({super.key});
  @override
  State<CertiChainApp> createState() => _CertiChainAppState();
}

class _CertiChainAppState extends State<CertiChainApp> {
  late final GoRouter _router;

  @override
  void initState() {
    super.initState();
    final session = context.read<SessionController>();
    _router = GoRouter(
      initialLocation: session.loggedIn ? session.homeFor(session.user!) : '/login',
      refreshListenable: session,
      redirect: (context, state) {
        final loc = state.matchedLocation;
        // Tâche L1 : premier lancement -> écran d'accueil (sauf lien profond de vérification)
        final prefs = context.read<PrefsService>();
        final onboarding = onboardingRedirect(
          onboardingDone: prefs.onboardingDone,
          location: loc,
        );
        if (onboarding != null) return onboarding;
        // Public pages: verification (deep link certichain://app/v/<token>), scanner, settings.
        final public = loc == '/onboarding' || loc == '/login' || loc == '/settings' || loc.startsWith('/v/') || loc.startsWith('/verify') || loc == '/scan';
        if (!session.loggedIn && !public) return '/login';
        if (session.loggedIn && loc == '/login') return session.homeFor(session.user!);
        return null;
      },
      routes: [
        GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
        GoRoute(path: '/onboarding', builder: (_, _) => const OnboardingScreen()),
        GoRoute(path: '/settings', builder: (_, _) => const SettingsScreen()),
        GoRoute(path: '/scan', builder: (_, _) => const ScanScreen()),
        GoRoute(path: '/v/:token', builder: (_, s) => VerificationScreen(token: s.pathParameters['token'])),
        GoRoute(path: '/verify/hash/:hash', builder: (_, s) => VerificationScreen(hash: s.pathParameters['hash'])),
        GoRoute(path: '/student', builder: (_, _) => const StudentHomeScreen(), routes: [
          GoRoute(path: 'diploma', builder: (_, s) => DiplomaDetailScreen(diploma: s.extra! as Diploma)),
          GoRoute(path: 'forge', builder: (_, s) => ForgeLabScreen(diploma: s.extra! as Diploma)),
          GoRoute(path: 'shares', builder: (_, _) => const SharesScreen()),
        ]),
        GoRoute(path: '/company', builder: (_, _) => const CompanyHomeScreen(), routes: [
          GoRoute(path: 'search', builder: (_, _) => const SearchScreen()),
        ]),
        GoRoute(path: '/university', builder: (_, _) => const UniversityHomeScreen(), routes: [
          GoRoute(path: 'issue', builder: (_, _) => const IssueDiplomaScreen()),
          GoRoute(path: 'diploma', builder: (_, s) => UniversityDiplomaScreen(diploma: s.extra! as Diploma)),
        ]),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'CertiChain',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      routerConfig: _router,
    );
  }
}
