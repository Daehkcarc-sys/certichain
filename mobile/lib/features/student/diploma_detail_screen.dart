import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/l10n/strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/diploma_card.dart';
import '../../data/models/models.dart';
import '../../data/repositories/repositories.dart';
import '../common/ai_summary_card.dart';
import '../common/diploma_sections.dart';
import 'share_sheet.dart';

class DiplomaDetailScreen extends StatelessWidget {
  const DiplomaDetailScreen({super.key, required this.diploma});
  final Diploma diploma;

  /// Writes the official JSON credential to the app's internal storage
  /// (/data/data/tn.ensi.certichain/app_flutter) then opens the share sheet.
  Future<void> _export(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final doc = await context.read<StudentRepository>().document(diploma.id);
      final pretty = const JsonEncoder.withIndent('  ').convert(doc);
      if (kIsWeb) {
        await SharePlus.instance.share(ShareParams(text: pretty));
        return;
      }
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/${diploma.publicId}.json');
      await file.writeAsString(pretty);
      await SharePlus.instance.share(ShareParams(files: [XFile(file.path, mimeType: 'application/json')], subject: diploma.title));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(diploma.publicId, style: AppTheme.mono(15, color: AppColors.ink))),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 40), children: [
        DiplomaCard(diploma: diploma, revokedLabel: context.t('diploma.revoked')),
        const SizedBox(height: 18),
        if (!diploma.revoked)
          FilledButton.icon(
            onPressed: () => showShareSheet(context, diploma),
            icon: const Icon(Icons.qr_code_2_rounded),
            label: Text(context.t('student.share')),
          ),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => _export(context),
              icon: const Icon(Icons.file_download_outlined, size: 20),
              label: const Text('JSON'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => context.push('/student/forge', extra: diploma),
              icon: const Icon(Icons.science_outlined, size: 20),
              label: Text(context.t('student.forge'), overflow: TextOverflow.ellipsis),
            ),
          ),
        ]),
        const SizedBox(height: 22),
        AiSummaryCard(diplomaId: diploma.id),
        DiplomaSections(diploma: diploma),
      ]),
    );
  }
}
