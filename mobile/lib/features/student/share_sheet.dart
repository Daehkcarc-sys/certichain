import 'dart:convert';

import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/l10n/strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common.dart';
import '../../data/models/models.dart';
import '../../data/repositories/repositories.dart';
import '../../data/services/native_bridge.dart';

Future<void> showShareSheet(BuildContext context, Diploma diploma) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: AppColors.parchment,
      builder: (_) => _ShareSheet(diploma: diploma),
    );

class _ShareSheet extends StatefulWidget {
  const _ShareSheet({required this.diploma});
  final Diploma diploma;
  @override
  State<_ShareSheet> createState() => _ShareSheetState();
}

class _ShareSheetState extends State<_ShareSheet> {
  final _label = TextEditingController();
  int _days = 30;
  ShareLink? _link;
  bool _busy = false;

  Future<void> _create() async {
    setState(() => _busy = true);
    try {
      final link = await context.read<StudentRepository>().share(widget.diploma.id, days: _days, label: _label.text.trim());
      setState(() => _link = link);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _send() async {
    final text = '${widget.diploma.title} - ${widget.diploma.studentName}\n${_link!.url}';
    // Native implicit intent first (ACTION_SEND), share_plus as a fallback (web, iOS).
    final ok = await context.read<NativeBridge>().shareText(text, subject: widget.diploma.title);
    if (!ok) await SharePlus.instance.share(ShareParams(text: text));
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(22, 0, 22, MediaQuery.viewInsetsOf(context).bottom + 28),
      child: _link == null ? _form(context) : _qr(context),
    );
  }

  Widget _form(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(context.t('student.share'), style: AppTheme.display(22)),
        const SizedBox(height: 16),
        TextField(controller: _label, decoration: InputDecoration(labelText: context.t('student.shareFor'))),
        const SizedBox(height: 16),
        Text('${context.t('student.validity')} : $_days ${context.t('student.days')}', style: const TextStyle(fontWeight: FontWeight.w600)),
        Slider(value: _days.toDouble(), min: 1, max: 90, divisions: 89, label: '$_days', onChanged: (v) => setState(() => _days = v.round())),
        const SizedBox(height: 8),
        FilledButton(
          onPressed: _busy ? null : _create,
          child: _busy
              ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
              : Text(context.t('student.createLink')),
        ),
      ]);

  Widget _qr(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, children: [
        Text(context.t('student.scanMe'), style: AppTheme.display(20)),
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24), border: Border.all(color: AppColors.line)),
          child: QrImageView(
            data: _link!.url,
            size: 230,
            eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.circle, color: AppColors.ink),
            dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.circle, color: AppColors.ink),
            embeddedImageStyle: const QrEmbeddedImageStyle(size: Size(40, 40)),
            errorCorrectionLevel: QrErrorCorrectLevel.M,
            // The same QR is also rendered by the backend (PNG) for printing.
            errorStateBuilder: (_, _) => Image.memory(base64Decode(_link!.qrPngBase64)),
          ),
        ).animate().scale(duration: 400.ms, curve: Curves.easeOutBack),
        const SizedBox(height: 14),
        KeyValue('URL', _link!.url, copyable: true),
        const SizedBox(height: 8),
        FilledButton.icon(onPressed: _send, icon: const Icon(Icons.send_rounded), label: Text(context.t('student.sendLink'))),
      ]);
}
