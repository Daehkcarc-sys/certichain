import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common.dart';
import '../../data/repositories/repositories.dart';
import '../../data/services/native_bridge.dart';
import '../../data/services/prefs_service.dart';
import 'session_controller.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _server = TextEditingController(text: context.read<PrefsService>().serverUrl);
  Future<Map<String, dynamic>>? _status;

  Future<void> _test() async {
    await context.read<PrefsService>().setServerUrl(_server.text);
    setState(() => _status = context.read<SystemRepository>().status());
  }

  Future<void> _openAbout() async {
    final native = context.read<NativeBridge>();
    final prefs = context.read<PrefsService>();
    final opened = await native.openAbout(prefs.serverUrl);
    if (!mounted || opened) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(context.tr('settings.aboutError'))),
    );
  }

  Future<void> _openHistory() async {
    final picked = await context.read<NativeBridge>().openHistory(context.tr('settings.history'));
    if (!mounted || picked == null) return;
    // Result returned by the native Activity (setResult + finish)
    final token = picked['token'] ?? '';
    if (token.isNotEmpty) {
      context.push('/v/$token');
    } else if ((picked['hash'] ?? '').isNotEmpty) {
      context.push('/verify/hash/${picked['hash']}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleController>();
    final session = context.watch<SessionController>();
    final native = context.read<NativeBridge>();
    return Scaffold(
      appBar: AppBar(title: Text(context.t('common.settings'))),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 32), children: [
        SectionTitle(context.t('settings.language')),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'fr', label: Text('Français')),
            ButtonSegment(value: 'en', label: Text('English')),
          ],
          selected: {locale.lang},
          onSelectionChanged: (s) => locale.setLang(s.first),
        ),
        SectionTitle(context.t('settings.server')),
        TextField(controller: _server, keyboardType: TextInputType.url, decoration: const InputDecoration(prefixIcon: Icon(Icons.dns_outlined))),
        const SizedBox(height: 6),
        Text(context.t('settings.serverHelp'), style: const TextStyle(color: AppColors.slate, fontSize: 12.5)),
        const SizedBox(height: 12),
        OutlinedButton.icon(onPressed: _test, icon: const Icon(Icons.wifi_tethering_rounded), label: Text(context.t('settings.test'))),
        if (_status != null)
          FutureBuilder(
            future: _status,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) return const Padding(padding: EdgeInsets.all(20), child: LoadingView());
              if (snap.hasError) return Padding(padding: const EdgeInsets.only(top: 12), child: Text('${snap.error}', style: const TextStyle(color: AppColors.crimson)));
              final s = snap.data!;
              final chain = (s['chain'] as Map).cast<String, dynamic>();
              final llm = (s['llm'] as Map).cast<String, dynamic>();
              return Padding(
                padding: const EdgeInsets.only(top: 12),
                child: PaperCard(
                  child: Column(children: [
                    KeyValue(context.t('settings.chain'),
                        chain['simulated'] == true ? 'simulated' : '${chain['network']} · #${chain['latestBlock']} · ${chain['totalIssued']} ✓'),
                    if (chain['contract'] != null) KeyValue('Contract', '${chain['contract']}', mono: true, copyable: true),
                    KeyValue(context.t('settings.llm'), llm['reachable'] == true ? '${llm['provider']}' : '${llm['provider']} → rules'),
                  ]),
                ),
              );
            },
          ),
        if (native.available) ...[
          SectionTitle(context.t('settings.history')),
          PaperCard(
            onTap: _openHistory,
            child: Row(children: [
              const Icon(Icons.history_rounded),
              const SizedBox(width: 12),
              Expanded(child: Text(context.t('settings.historyHelp'))),
              const Icon(Icons.open_in_new_rounded, size: 18),
            ]),
          ),
        ],
        // Tâche L2 : bouton vers l'écran natif À propos
        if (native.available) ...[
          const SizedBox(height: 12),
          PaperCard(
            onTap: _openAbout,
            child: Row(children: [
              const Icon(Icons.info_outline_rounded),
              const SizedBox(width: 12),
              Expanded(child: Text(context.t('settings.about'))),
              const Icon(Icons.open_in_new_rounded, size: 18),
            ]),
          ),
        ],
        if (session.loggedIn) ...[
          const SizedBox(height: 28),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(foregroundColor: AppColors.crimson, side: const BorderSide(color: AppColors.crimson)),
            onPressed: () async {
              await session.logout();
              if (context.mounted) context.go('/login');
            },
            icon: const Icon(Icons.logout_rounded),
            label: Text(context.t('common.logout')),
          ),
        ],
      ]),
    );
  }
}
