import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../data/models/models.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';

/// Wallet-pass style card. The background is a guilloche (the wavy security
/// pattern printed on banknotes and paper diplomas), drawn with a CustomPainter.
class DiplomaCard extends StatelessWidget {
  const DiplomaCard({super.key, required this.diploma, this.onTap, this.compact = false, this.revokedLabel = 'REVOKED'});
  final Diploma diploma;
  final VoidCallback? onTap;
  final bool compact;
  final String revokedLabel;

  @override
  Widget build(BuildContext context) {
    final accent = hexColor(diploma.university.colorHex);
    return Hero(
      tag: 'diploma-${diploma.id}',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: onTap,
          child: AspectRatio(
            aspectRatio: compact ? 1.9 : 1.62,
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                gradient: LinearGradient(
                  colors: [Color.lerp(accent, AppColors.ink, .55)!, AppColors.ink],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                boxShadow: [BoxShadow(color: AppColors.ink.withValues(alpha: .25), blurRadius: 24, offset: const Offset(0, 12))],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: Stack(
                  children: [
                    Positioned.fill(child: CustomPaint(painter: GuillochePainter(color: AppColors.gold.withValues(alpha: .13)))),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              _UniBadge(code: diploma.university.code, color: accent),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  diploma.university.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: Colors.white70, fontSize: 12.5, fontWeight: FontWeight.w500),
                                ),
                              ),
                              const _Seal(),
                            ],
                          ),
                          const Spacer(),
                          Text(diploma.title,
                              maxLines: 2, overflow: TextOverflow.ellipsis, style: AppTheme.display(compact ? 17 : 20, color: Colors.white)),
                          const SizedBox(height: 6),
                          Text(
                            [diploma.specialization.isNotEmpty ? diploma.specialization : diploma.field, diploma.year].join(' · '),
                            style: const TextStyle(color: AppColors.goldSoft, fontSize: 13),
                          ),
                          const SizedBox(height: 14),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(diploma.studentName.toUpperCase(),
                                        style: const TextStyle(color: Colors.white, letterSpacing: 1.2, fontWeight: FontWeight.w700, fontSize: 13)),
                                    const SizedBox(height: 2),
                                    Text(shortHash(diploma.documentHash, head: 8, tail: 4), style: AppTheme.mono(11, color: Colors.white54)),
                                  ],
                                ),
                              ),
                              if (diploma.mention.isNotEmpty)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(color: AppColors.gold.withValues(alpha: .7)),
                                  ),
                                  child: Text(diploma.mention, style: const TextStyle(color: AppColors.gold, fontSize: 12, fontWeight: FontWeight.w600)),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    if (diploma.revoked)
                      Positioned.fill(
                        child: Container(
                          color: Colors.black.withValues(alpha: .45),
                          alignment: Alignment.center,
                          child: Transform.rotate(
                            angle: -0.2,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                              decoration: BoxDecoration(border: Border.all(color: AppColors.crimson, width: 3), borderRadius: BorderRadius.circular(8)),
                              child: Text(revokedLabel,
                                  style: const TextStyle(color: AppColors.crimson, fontSize: 26, fontWeight: FontWeight.w900, letterSpacing: 4)),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _UniBadge extends StatelessWidget {
  const _UniBadge({required this.code, required this.color});
  final String code;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: .12), borderRadius: BorderRadius.circular(8)),
        child: Text(code, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12, letterSpacing: 1)),
      );
}

class _Seal extends StatelessWidget {
  const _Seal();
  @override
  Widget build(BuildContext context) => Container(
        width: 34,
        height: 34,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(colors: [Color(0xFFE9CF6E), AppColors.gold]),
        ),
        child: const Icon(Icons.verified_rounded, color: AppColors.ink, size: 20),
      );
}

class GuillochePainter extends CustomPainter {
  GuillochePainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8;
    final center = Offset(size.width * 0.85, size.height * 0.15);
    // Hypotrochoid-like rosettes, as on banknotes.
    for (var ring = 0; ring < 9; ring++) {
      final path = Path();
      final r = 40.0 + ring * 18;
      for (var i = 0; i <= 720; i++) {
        final t = i * math.pi / 360;
        final rr = r + 9 * math.sin(12 * t + ring);
        final p = center + Offset(rr * math.cos(t), rr * math.sin(t));
        i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(path, paint);
    }
    for (var k = 0; k < 6; k++) {
      final path = Path();
      for (var x = 0.0; x <= size.width; x += 4) {
        final y = size.height * (0.72 + k * 0.045) + 6 * math.sin(x / 18 + k);
        x == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant GuillochePainter oldDelegate) => oldDelegate.color != color;
}
