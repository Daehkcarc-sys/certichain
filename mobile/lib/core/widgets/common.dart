import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/strings.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 22, bottom: 10),
        child: Row(children: [
          Expanded(child: Text(text, style: AppTheme.display(18))),
          ?trailing,
        ]),
      );
}

class LoadingView extends StatelessWidget {
  const LoadingView({super.key, this.message});
  final String? message;
  @override
  Widget build(BuildContext context) => Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 2.6, color: AppColors.ink)),
          if (message != null) ...[
            const SizedBox(height: 14),
            Text(message!, style: const TextStyle(color: AppColors.slate), textAlign: TextAlign.center),
          ],
        ]),
      );
}

class ErrorView extends StatelessWidget {
  const ErrorView({super.key, required this.error, this.onRetry});
  final Object error;
  final VoidCallback? onRetry;
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.cloud_off_rounded, size: 44, color: AppColors.slate),
            const SizedBox(height: 12),
            Text('$error', textAlign: TextAlign.center, style: const TextStyle(color: AppColors.slate)),
            if (onRetry != null) ...[
              const SizedBox(height: 16),
              OutlinedButton(onPressed: onRetry, child: Text(context.t('common.retry'))),
            ],
          ]),
        ),
      );
}

class Pill extends StatelessWidget {
  const Pill(this.text, {super.key, this.color = AppColors.ink, this.icon});
  final String text;
  final Color color;
  final IconData? icon;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(color: color.withValues(alpha: .1), borderRadius: BorderRadius.circular(999)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, size: 14, color: color), const SizedBox(width: 4)],
          Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w600, fontSize: 12)),
        ]),
      );
}

class KeyValue extends StatelessWidget {
  const KeyValue(this.label, this.value, {super.key, this.mono = false, this.copyable = false});
  final String label;
  final String value;
  final bool mono;
  final bool copyable;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 110, child: Text(label, style: const TextStyle(color: AppColors.slate, fontSize: 13))),
          Expanded(
            child: GestureDetector(
              onLongPress: copyable ? () => _copy(context, value) : null,
              child: Text(mono ? shortHash(value, head: 14, tail: 8) : value,
                  style: mono ? AppTheme.mono(12.5, color: AppColors.ink) : const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
            ),
          ),
          if (copyable)
            InkWell(onTap: () => _copy(context, value), child: const Icon(Icons.copy_rounded, size: 16, color: AppColors.slate)),
        ]),
      );

  void _copy(BuildContext context, String v) {
    Clipboard.setData(ClipboardData(text: v));
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.tr('common.copied')), duration: const Duration(seconds: 1)));
  }
}

class Avatar extends StatelessWidget {
  const Avatar(this.name, {super.key, this.size = 44, this.color = AppColors.ink});
  final String name;
  final double size;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: color.withValues(alpha: .1), shape: BoxShape.circle),
        child: Text(initials(name), style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: size * .36)),
      );
}

class PaperCard extends StatelessWidget {
  const PaperCard({super.key, required this.child, this.padding = const EdgeInsets.all(18), this.onTap});
  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
      );
}

class SimulatedBanner extends StatelessWidget {
  const SimulatedBanner({super.key});
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(top: 12),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(color: AppColors.amber.withValues(alpha: .1), borderRadius: BorderRadius.circular(12)),
        child: Row(children: [
          const Icon(Icons.science_outlined, size: 16, color: AppColors.amber),
          const SizedBox(width: 8),
          Expanded(child: Text(context.t('common.simulated'), style: const TextStyle(color: AppColors.amber, fontSize: 12.5))),
        ]),
      );
}
