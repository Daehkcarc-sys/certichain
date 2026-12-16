import 'package:flutter_animate/flutter_animate.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/diploma_card.dart';
import '../../data/repositories/repositories.dart';
import 'session_controller.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _obscure = true;
  String? _error;
  List<Map<String, dynamic>> _demo = const [];

  @override
  void initState() {
    super.initState();
    context.read<AuthRepository>().demoAccounts().then((d) {
      if (mounted) setState(() => _demo = d);
    }).catchError((_) {});
  }

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.read<SessionController>().login(_email.text.trim(), _password.text);
    } catch (e) {
      setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _useDemo(Map<String, dynamic> a) {
    _email.text = a['email'] as String;
    _password.text = 'demo1234';
    _submit();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(children: [
        // Header with the guilloche pattern, like the security print of a diploma
        Container(
          height: 300,
          decoration: const BoxDecoration(color: AppColors.ink),
          child: CustomPaint(painter: GuillochePainter(color: AppColors.gold.withValues(alpha: .16)), size: Size.infinite),
        ),
        SafeArea(
          child: ListView(padding: const EdgeInsets.fromLTRB(22, 12, 22, 24), children: [
            Row(children: [
              const Icon(Icons.verified_rounded, color: AppColors.gold, size: 28),
              const SizedBox(width: 8),
              Text('CertiChain', style: AppTheme.display(22, color: Colors.white)),
              const Spacer(),
              IconButton(
                onPressed: () => context.push('/settings'),
                icon: const Icon(Icons.tune_rounded, color: Colors.white70),
              ),
            ]),
            const SizedBox(height: 28),
            Text(context.t('app.tagline'), style: AppTheme.display(28, color: Colors.white))
                .animate()
                .fadeIn(duration: 500.ms)
                .slideY(begin: .15),
            const SizedBox(height: 36),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: AutofillGroup(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text(context.t('login.title'), style: AppTheme.display(22)),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _email,
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [AutofillHints.email],
                      decoration: InputDecoration(labelText: context.t('login.email'), prefixIcon: const Icon(Icons.alternate_email_rounded)),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _password,
                      obscureText: _obscure,
                      autofillHints: const [AutofillHints.password],
                      onSubmitted: (_) => _submit(),
                      decoration: InputDecoration(
                        labelText: context.t('login.password'),
                        prefixIcon: const Icon(Icons.lock_outline_rounded),
                        suffixIcon: IconButton(
                          icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                          onPressed: () => setState(() => _obscure = !_obscure),
                        ),
                      ),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 10),
                      Text(_error!, style: const TextStyle(color: AppColors.crimson, fontSize: 13)),
                    ],
                    const SizedBox(height: 18),
                    FilledButton(
                      onPressed: _busy ? null : _submit,
                      child: _busy
                          ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                          : Text(context.t('login.submit')),
                    ),
                  ]),
                ),
              ),
            ).animate().fadeIn(delay: 150.ms, duration: 450.ms).slideY(begin: .08),
            if (_demo.isNotEmpty) ...[
              const SizedBox(height: 22),
              Text(context.t('login.demo'), style: const TextStyle(color: AppColors.slate, fontWeight: FontWeight.w600)),
              const SizedBox(height: 10),
              ..._demo.map((a) => _DemoTile(account: a, onTap: () => _useDemo(a))),
            ],
            const SizedBox(height: 12),
            TextButton.icon(
              onPressed: () => context.push('/scan'),
              icon: const Icon(Icons.qr_code_scanner_rounded),
              label: Text(context.t('login.verifyOnly')),
            ),
          ]),
        ),
      ]),
    );
  }
}

class _DemoTile extends StatelessWidget {
  const _DemoTile({required this.account, required this.onTap});
  final Map<String, dynamic> account;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final role = account['role'] as String;
    final (icon, color) = switch (role) {
      'university' => (Icons.account_balance_rounded, AppColors.ink),
      'company' => (Icons.business_center_rounded, AppColors.mint),
      _ => (Icons.school_rounded, AppColors.gold),
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Card(
        child: ListTile(
          onTap: onTap,
          leading: CircleAvatar(backgroundColor: color.withValues(alpha: .12), child: Icon(icon, color: color)),
          title: Text(account['label'] as String, style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text(context.t('role.$role')),
          trailing: const Icon(Icons.arrow_forward_rounded),
        ),
      ),
    );
  }
}
