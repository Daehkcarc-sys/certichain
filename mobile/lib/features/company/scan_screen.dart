import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/l10n/strings.dart';
import '../../core/theme/app_theme.dart';
import '../../data/repositories/repositories.dart';

/// Camera QR scanner (mobile_scanner = CameraX + ML Kit on Android).
/// Needs the CAMERA permission declared in AndroidManifest.xml.
class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key});
  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  final _controller = MobileScannerController(detectionSpeed: DetectionSpeed.noDuplicates, formats: const [BarcodeFormat.qrCode]);
  bool _handled = false;

  void _onDetect(BarcodeCapture capture) {
    if (_handled) return;
    final raw = capture.barcodes.firstOrNull?.rawValue;
    if (raw == null) return;
    final target = VerifyRepository.parse(raw);
    if (target.token != null) {
      _handled = true;
      context.pushReplacement('/v/${target.token}');
    } else if (target.hash != null) {
      _handled = true;
      context.pushReplacement('/verify/hash/${target.hash}');
    } else {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.tr('scan.invalid')), duration: const Duration(seconds: 2)));
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(context.t('scan.title'), style: AppTheme.display(20, color: Colors.white)),
        actions: [
          IconButton(onPressed: _controller.toggleTorch, icon: const Icon(Icons.flashlight_on_outlined)),
        ],
      ),
      body: Stack(alignment: Alignment.center, children: [
        MobileScanner(controller: _controller, onDetect: _onDetect),
        // Viewfinder
        Container(
          width: 250,
          height: 250,
          decoration: BoxDecoration(border: Border.all(color: AppColors.gold, width: 3), borderRadius: BorderRadius.circular(28)),
        ),
        Positioned(
          bottom: 60,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(999)),
            child: Text(context.t('scan.aim'), style: const TextStyle(color: Colors.white)),
          ),
        ),
      ]),
    );
  }
}
