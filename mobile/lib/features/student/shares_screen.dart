import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/common.dart';
import '../../data/models/models.dart';
import '../../data/repositories/repositories.dart';

class SharesScreen extends StatefulWidget {
  const SharesScreen({super.key});
  @override
  State<SharesScreen> createState() => _SharesScreenState();
}

class _SharesScreenState extends State<SharesScreen> {
  late Future<List<ShareLink>> _future = context.read<StudentRepository>().shares();

  void _reload() => setState(() => _future = context.read<StudentRepository>().shares());

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.t('student.links'))),
      body: FutureBuilder<List<ShareLink>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const LoadingView();
          if (snap.hasError) return ErrorView(error: snap.error!, onRetry: _reload);
          final links = snap.data!;
          if (links.isEmpty) return Center(child: Text(context.t('student.empty')));
          return ListView.separated(
            padding: const EdgeInsets.all(20),
            itemCount: links.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, i) {
              final l = links[i];
              return PaperCard(
                child: Row(children: [
                  Icon(Icons.qr_code_2_rounded, size: 36, color: l.active ? AppColors.ink : AppColors.slate),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(l.label.isEmpty ? l.diploma : l.label, style: const TextStyle(fontWeight: FontWeight.w700)),
                      Text(l.diplomaTitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.slate, fontSize: 12.5)),
                      const SizedBox(height: 6),
                      Row(children: [
                        Pill(l.active ? context.t('student.active') : context.t('student.expired'),
                            color: l.active ? AppColors.mint : AppColors.slate),
                        const SizedBox(width: 8),
                        Text('${l.views} ${context.t('student.views')} · ${niceDate(l.expiresAt, context.lang)}',
                            style: const TextStyle(color: AppColors.slate, fontSize: 12)),
                      ]),
                    ]),
                  ),
                  if (l.active)
                    IconButton(
                      tooltip: context.t('student.disable'),
                      icon: const Icon(Icons.link_off_rounded, color: AppColors.crimson),
                      onPressed: () async {
                        await context.read<StudentRepository>().disableShare(l.token);
                        _reload();
                      },
                    ),
                ]),
              );
            },
          );
        },
      ),
    );
  }
}
