import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/lang.dart';
import '../../theme/qoima_design.dart';

/// Штрих-код / QR сканері. Бірінші оқылған кодты қайтарады:
/// `final code = await scanBarcode(context);` (жабылса — null).
///
/// Камера жоқ не рұқсат берілмесе — кодты қолмен теру өрісі қалады, сондықтан
/// экран ешқашан тығырыққа тіремейді (веб пен эмуляторда да жұмыс істейді).
Future<String?> scanBarcode(BuildContext context, {String? title}) =>
    Navigator.push<String>(
      context,
      MaterialPageRoute(
          fullscreenDialog: true,
          builder: (_) => BarcodeScannerScreen(title: title)),
    );

/// Сканер қайтарған шикі мәнді тазалайды: бос орын мен басқару таңбаларын
/// алып тастайды. Жарамсыз/бос болса — null.
String? cleanScannedCode(String? raw) {
  if (raw == null) return null;
  final s = raw.replaceAll(RegExp(r'[\s\u0000-\u001F]'), '');
  if (s.isEmpty || s.length > 64) return null;
  return s;
}

class BarcodeScannerScreen extends StatefulWidget {
  final String? title;
  const BarcodeScannerScreen({super.key, this.title});

  @override
  State<BarcodeScannerScreen> createState() => _BarcodeScannerScreenState();
}

class _BarcodeScannerScreenState extends State<BarcodeScannerScreen> {
  final _controller = MobileScannerController(
    detectionSpeed: DetectionSpeed.noDuplicates,
  );
  final _manualCtrl = TextEditingController();
  bool _done = false;

  @override
  void dispose() {
    _controller.dispose();
    _manualCtrl.dispose();
    super.dispose();
  }

  void _finish(String? raw) {
    final code = cleanScannedCode(raw);
    if (code == null || _done || !mounted) return;
    _done = true;
    HapticFeedback.mediumImpact();
    Navigator.pop(context, code);
  }

  void _onDetect(BarcodeCapture capture) {
    for (final b in capture.barcodes) {
      if (cleanScannedCode(b.rawValue) != null) {
        _finish(b.rawValue);
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Text(widget.title ?? tr('Сканировать код', 'Кодты сканерлеу'),
            style: manrope(16, FontWeight.w700, color: Colors.white)),
        actions: [
          IconButton(
            tooltip: tr('Фонарик', 'Шам'),
            icon: const Icon(Icons.flashlight_on_outlined),
            onPressed: () => _controller.toggleTorch().catchError((_) {}),
          ),
        ],
      ),
      body: Column(children: [
        Expanded(
          child: Stack(fit: StackFit.expand, children: [
            MobileScanner(
              controller: _controller,
              onDetect: _onDetect,
              errorBuilder: (_, error) => _CameraUnavailable(
                  denied: error.errorCode ==
                      MobileScannerErrorCode.permissionDenied),
            ),
            // Нысана жақтауы (тек көрнекілік: код кадрдың кез келген жерінен
            // оқылады).
            IgnorePointer(
              child: Center(
                child: Container(
                  width: 260,
                  height: 150,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                        color: Colors.white.withValues(alpha: 0.9), width: 2),
                  ),
                ),
              ),
            ),
          ]),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
                16, 12, 16, 12 + MediaQuery.of(context).viewInsets.bottom),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: _manualCtrl,
                  style: manrope(14.5, FontWeight.w600, color: Colors.white),
                  textInputAction: TextInputAction.done,
                  onSubmitted: _finish,
                  decoration: InputDecoration(
                    hintText: tr('Или введите код вручную',
                        'Не кодты қолмен теріңіз'),
                    hintStyle: manrope(13.5, FontWeight.w500,
                        color: Colors.white.withValues(alpha: 0.6)),
                    filled: true,
                    fillColor: Colors.white.withValues(alpha: 0.12),
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 12),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                style: IconButton.styleFrom(backgroundColor: cGreenFill),
                icon: const Icon(Icons.check_rounded, color: Colors.white),
                onPressed: () => _finish(_manualCtrl.text),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}

class _CameraUnavailable extends StatelessWidget {
  final bool denied;
  const _CameraUnavailable({required this.denied});

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: Colors.black,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.no_photography_outlined,
                  color: Colors.white.withValues(alpha: 0.7), size: 44),
              const SizedBox(height: 14),
              Text(
                  denied
                      ? tr('Нет доступа к камере. Разрешите его в настройках телефона или введите код вручную.',
                          'Камераға рұқсат жоқ. Телефон баптауынан рұқсат беріңіз не кодты қолмен теріңіз.')
                      : tr('Камера недоступна. Введите код вручную.',
                          'Камера қолжетімсіз. Кодты қолмен теріңіз.'),
                  textAlign: TextAlign.center,
                  style: manrope(13.5, FontWeight.w600,
                      color: Colors.white.withValues(alpha: 0.85), height: 1.45)),
            ]),
          ),
        ),
      );
}
