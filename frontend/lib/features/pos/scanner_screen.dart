import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../../core/constants/app_colors.dart';
import '../../core/sync/companion_scanner_service.dart';
import '../../core/utils/feedback_helper.dart';

class BarcodeScannerScreen extends StatefulWidget {
  final CompanionScannerService? companionService;

  const BarcodeScannerScreen({super.key, this.companionService});

  @override
  State<BarcodeScannerScreen> createState() => _BarcodeScannerScreenState();
}

class _BarcodeScannerScreenState extends State<BarcodeScannerScreen>
    with SingleTickerProviderStateMixin {
  late final MobileScannerController _controller;
  late final AnimationController _scanAnimationController;
  late final CompanionScannerService _companionService;
  bool _hasDetected = false;
  bool _isTorchOn = false;

  // Companion Web POS pairing state
  String? _pairedSessionId;
  String? _pairedCode;
  int _sentCount = 0;
  String? _lastSentBarcode;
  DateTime? _lastSentAt;
  bool _isPushing = false;

  @override
  void initState() {
    super.initState();
    _companionService = widget.companionService ?? CompanionScannerService();
    _controller = MobileScannerController(
      detectionSpeed: DetectionSpeed.normal,
      facing: CameraFacing.back,
      torchEnabled: false,
    );

    _scanAnimationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    _scanAnimationController.dispose();
    super.dispose();
  }

  ({String sessionId, String code})? _parsePairingQr(String raw) {
    final uri = Uri.tryParse(raw);
    if (uri != null && uri.scheme == 'tindagrid' && uri.host == 'pair-scanner') {
      final sessionId = uri.queryParameters['sessionId'];
      final code = uri.queryParameters['code'] ?? sessionId;
      if (sessionId != null && sessionId.isNotEmpty) {
        return (sessionId: sessionId, code: code ?? sessionId);
      }
    }
    return null;
  }

  void _enterPairedMode(String sessionId, String code) {
    FeedbackHelper.triggerSuccessFeedback();
    setState(() {
      _pairedSessionId = sessionId;
      _pairedCode = code;
      _sentCount = 0;
      _lastSentBarcode = null;
      _lastSentAt = null;
      _hasDetected = false;
    });
  }

  Future<void> _onDetect(BarcodeCapture capture) async {
    final barcodes = capture.barcodes;
    if (barcodes.isEmpty) return;

    final raw = barcodes.first.rawValue?.trim();
    if (raw == null || raw.isEmpty) return;

    // 1. Check if user scanned a Web POS pairing QR
    final pairing = _parsePairingQr(raw);
    if (pairing != null) {
      if (_pairedSessionId != pairing.sessionId) {
        _enterPairedMode(pairing.sessionId, pairing.code);
      }
      return;
    }

    // 2. If paired to Web POS, stream scanned barcode continuously via HTTP relay
    if (_pairedSessionId != null) {
      final now = DateTime.now();
      if (_isPushing) return;
      if (_lastSentBarcode == raw &&
          _lastSentAt != null &&
          now.difference(_lastSentAt!) < const Duration(milliseconds: 1500)) {
        return;
      }

      setState(() => _isPushing = true);
      final ok = await _companionService.pushScan(
        sessionIdOrCode: _pairedSessionId!,
        barcode: raw,
      );
      if (!mounted) return;

      if (ok) {
        FeedbackHelper.triggerSuccessFeedback();
        setState(() {
          _sentCount += 1;
          _lastSentBarcode = raw;
          _lastSentAt = DateTime.now();
          _isPushing = false;
        });
      } else {
        setState(() => _isPushing = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Failed to push scan. Session may have expired.'),
            backgroundColor: Colors.red.shade700,
          ),
        );
      }
      return;
    }

    // 3. Standard single-scan mode: return barcode to phone POS
    if (_hasDetected) return;
    setState(() => _hasDetected = true);
    FeedbackHelper.triggerSuccessFeedback();
    Navigator.of(context).pop(raw);
  }

  Future<void> _showManualPairDialog() async {
    final controller = TextEditingController();
    final code = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          'Pair to Web POS',
          style: GoogleFonts.outfit(fontWeight: FontWeight.w700),
        ),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(
            labelText: 'Pairing Code',
            hintText: 'SCAN-1234',
          ),
          onSubmitted: (v) => Navigator.of(ctx).pop(v.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text.trim()),
            child: const Text('Pair'),
          ),
        ],
      ),
    );

    if (code != null && code.isNotEmpty && mounted) {
      final normalized = code.toUpperCase().startsWith('SCAN-')
          ? code.toUpperCase()
          : 'SCAN-$code';
      _enterPairedMode(normalized, normalized);
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final scanAreaSize = (size.width * 0.72).clamp(240.0, 320.0);

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // 1. Mobile Camera Scanner
          MobileScanner(
            controller: _controller,
            onDetect: _onDetect,
          ),

          // 2. Custom Dark Viewfinder Overlay with Cutout
          CustomPaint(
            size: size,
            painter: _ViewfinderOverlayPainter(
              scanAreaSize: scanAreaSize,
              borderColor: AppColors.primary,
            ),
          ),

          // 3. Animated Laser Scanline
          Center(
            child: SizedBox(
              width: scanAreaSize - 16,
              height: scanAreaSize - 16,
              child: AnimatedBuilder(
                animation: _scanAnimationController,
                builder: (context, child) {
                  return Align(
                    alignment: Alignment(0, (_scanAnimationController.value * 2) - 1),
                    child: Container(
                      height: 2.5,
                      width: double.infinity,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            AppColors.primary.withValues(alpha: 0.1),
                            AppColors.primary,
                            AppColors.primary.withValues(alpha: 0.1),
                          ],
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.primary.withValues(alpha: 0.8),
                            blurRadius: 8,
                            spreadRadius: 1,
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),

          // 4. Top Action Controls (Close, Flash Toggle, Camera Flip)
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Close Button
                  CircleAvatar(
                    backgroundColor: Colors.black.withValues(alpha: 0.5),
                    child: IconButton(
                      icon: const Icon(Icons.close_rounded, color: Colors.white),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ),

                  // Title Tag
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: Colors.white24, width: 0.8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _pairedSessionId != null
                              ? Icons.phonelink_ring_rounded
                              : Icons.barcode_reader,
                          color: _pairedSessionId != null ? Colors.greenAccent : AppColors.primary,
                          size: 16,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          _pairedSessionId != null
                              ? 'Web POS: $_pairedCode'
                              : 'Scan Barcode',
                          style: GoogleFonts.outfit(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Flash & Flip Actions
                  Row(
                    children: [
                      // Torch Toggle
                      CircleAvatar(
                        backgroundColor: _isTorchOn
                            ? AppColors.primary
                            : Colors.black.withValues(alpha: 0.5),
                        child: IconButton(
                          icon: Icon(
                            _isTorchOn
                                ? Icons.flash_on_rounded
                                : Icons.flash_off_rounded,
                            color: Colors.white,
                            size: 20,
                          ),
                          onPressed: () async {
                            await _controller.toggleTorch();
                            setState(() => _isTorchOn = !_isTorchOn);
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      // Camera Switch
                      CircleAvatar(
                        backgroundColor: Colors.black.withValues(alpha: 0.5),
                        child: IconButton(
                          icon: const Icon(Icons.flip_camera_ios_rounded, color: Colors.white, size: 20),
                          onPressed: () => _controller.switchCamera(),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          // 5. Bottom Helper Hint & Companion Pairing Controls
          Positioned(
            bottom: 36,
            left: 20,
            right: 20,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_pairedSessionId != null) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: Colors.green.shade900.withValues(alpha: 0.85),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.greenAccent.withValues(alpha: 0.5)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.check_circle_rounded, color: Colors.greenAccent, size: 18),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Paired to Web POS ($_pairedCode) • $_sentCount sent',
                                style: GoogleFonts.outfit(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              if (_lastSentBarcode != null)
                                Text(
                                  'Last sent: $_lastSentBarcode',
                                  style: GoogleFonts.sourceCodePro(
                                    color: Colors.greenAccent.shade100,
                                    fontSize: 11,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        TextButton(
                          onPressed: () {
                            setState(() {
                              _pairedSessionId = null;
                              _pairedCode = null;
                              _sentCount = 0;
                              _lastSentBarcode = null;
                            });
                          },
                          child: const Text(
                            'Unpair',
                            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                  ),
                ] else ...[
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.65),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.white12, width: 0.8),
                    ),
                    child: Text(
                      'Point camera at a product barcode or Web POS pairing QR',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.inter(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  FilledButton.tonalIcon(
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.black.withValues(alpha: 0.7),
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Colors.white24),
                    ),
                    onPressed: _showManualPairDialog,
                    icon: const Icon(Icons.phonelink_ring_rounded, size: 16),
                    label: const Text('Enter Web POS Code (SCAN-XXXX)'),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Custom Viewfinder Painter with dark semi-transparent mask and corner brackets
class _ViewfinderOverlayPainter extends CustomPainter {
  final double scanAreaSize;
  final Color borderColor;

  _ViewfinderOverlayPainter({
    required this.scanAreaSize,
    required this.borderColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final rect = Rect.fromCenter(
      center: center,
      width: scanAreaSize,
      height: scanAreaSize,
    );

    // 1. Semi-transparent backdrop mask
    final backgroundPath = Path()
      ..addRect(Rect.fromLTWH(0, 0, size.width, size.height));
    final cutoutPath = Path()
      ..addRRect(RRect.fromRectAndRadius(rect, const Radius.circular(18)));

    final overlayPath = Path.combine(
      PathOperation.difference,
      backgroundPath,
      cutoutPath,
    );

    canvas.drawPath(
      overlayPath,
      Paint()..color = Colors.black.withValues(alpha: 0.68),
    );

    // 2. Neon Corner brackets
    final cornerPaint = Paint()
      ..color = borderColor
      ..strokeWidth = 3.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    const cornerLength = 26.0;
    const cornerRadius = 14.0;

    // Top-Left
    final topLeft = Path()
      ..moveTo(rect.left, rect.top + cornerLength)
      ..lineTo(rect.left, rect.top + cornerRadius)
      ..arcToPoint(
        Offset(rect.left + cornerRadius, rect.top),
        radius: const Radius.circular(cornerRadius),
      )
      ..lineTo(rect.left + cornerLength, rect.top);
    canvas.drawPath(topLeft, cornerPaint);

    // Top-Right
    final topRight = Path()
      ..moveTo(rect.right - cornerLength, rect.top)
      ..lineTo(rect.right - cornerRadius, rect.top)
      ..arcToPoint(
        Offset(rect.right, rect.top + cornerRadius),
        radius: const Radius.circular(cornerRadius),
      )
      ..lineTo(rect.right, rect.top + cornerLength);
    canvas.drawPath(topRight, cornerPaint);

    // Bottom-Left
    final bottomLeft = Path()
      ..moveTo(rect.left, rect.bottom - cornerLength)
      ..lineTo(rect.left, rect.bottom - cornerRadius)
      ..arcToPoint(
        Offset(rect.left + cornerRadius, rect.bottom),
        radius: const Radius.circular(cornerRadius),
      )
      ..lineTo(rect.left + cornerLength, rect.bottom);
    canvas.drawPath(bottomLeft, cornerPaint);

    // Bottom-Right
    final bottomRight = Path()
      ..moveTo(rect.right - cornerLength, rect.bottom)
      ..lineTo(rect.right - cornerRadius, rect.bottom)
      ..arcToPoint(
        Offset(rect.right, rect.bottom - cornerRadius),
        radius: const Radius.circular(cornerRadius),
      )
      ..lineTo(rect.right, rect.bottom - cornerLength);
    canvas.drawPath(bottomRight, cornerPaint);
  }

  @override
  bool shouldRepaint(covariant _ViewfinderOverlayPainter oldDelegate) {
    return oldDelegate.scanAreaSize != scanAreaSize ||
        oldDelegate.borderColor != borderColor;
  }
}
