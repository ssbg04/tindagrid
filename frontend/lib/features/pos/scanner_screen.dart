import 'dart:async';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../../core/constants/app_colors.dart';
import '../../core/sync/companion_scanner_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/feedback_helper.dart';

class BarcodeScannerScreen extends StatefulWidget {
  final CompanionScannerService? companionService;

  /// Optional continuous scan callback (used by POS rapid-scan mode).
  /// Return a short status string (e.g. "+1 Lucky Me • ₱18.00") to display in the live pill.
  final Future<String?> Function(String barcode)? onBarcodeScanned;

  /// If true (and [onBarcodeScanned] is set), camera stays open for rapid multi-item scanning.
  final bool initialContinuousMode;

  const BarcodeScannerScreen({
    super.key,
    this.companionService,
    this.onBarcodeScanned,
    this.initialContinuousMode = false,
  });

  @override
  State<BarcodeScannerScreen> createState() => _BarcodeScannerScreenState();
}

class _BarcodeScannerScreenState extends State<BarcodeScannerScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static const List<BarcodeFormat> _retailFormats = [
    BarcodeFormat.ean13,
    BarcodeFormat.ean8,
    BarcodeFormat.upcA,
    BarcodeFormat.upcE,
    BarcodeFormat.code128,
    BarcodeFormat.code39,
    BarcodeFormat.qrCode,
  ];

  late final MobileScannerController _controller;
  late final AnimationController _scanAnimationController;
  late final CompanionScannerService _companionService;

  bool _hasDetected = false;
  bool _isTorchOn = false;
  bool _continuousMode = false;
  bool _isProcessingScan = false;
  bool _flashSuccess = false;
  Timer? _flashTimer;

  // Zoom state (Auto ML Kit autoZoom + manual 1.5x / 2x + pinch-to-zoom)
  double _zoomScale = 0.0;
  double _baseZoomScale = 0.0;
  int _zoomPresetIndex = 0; // 0 = Auto, 1 = 1.5x, 2 = 2x

  // Rapid-scan local counter & feedback
  int _scannedCount = 0;
  String? _lastScannedLabel;
  String? _lastLocalBarcode;
  DateTime? _lastLocalAt;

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
    WidgetsBinding.instance.addObserver(this);
    _continuousMode = widget.initialContinuousMode && widget.onBarcodeScanned != null;
    _companionService = widget.companionService ?? CompanionScannerService();
    _controller = MobileScannerController(
      detectionSpeed: DetectionSpeed.normal,
      facing: CameraFacing.back,
      torchEnabled: false,
      autoZoom: true,
      formats: _retailFormats,
    );

    _scanAnimationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    )..repeat(reverse: true);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_controller.value.hasCameraPermission) return;
    switch (state) {
      case AppLifecycleState.resumed:
        unawaited(_controller.start());
        break;
      case AppLifecycleState.inactive:
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
      case AppLifecycleState.hidden:
        unawaited(_controller.stop());
        break;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _flashTimer?.cancel();
    _controller.dispose();
    _scanAnimationController.dispose();
    super.dispose();
  }

  void _triggerSuccessFlash() {
    _flashTimer?.cancel();
    if (mounted) setState(() => _flashSuccess = true);
    _flashTimer = Timer(const Duration(milliseconds: 350), () {
      if (mounted) setState(() => _flashSuccess = false);
    });
  }

  Future<void> _cycleZoomPreset() async {
    final next = (_zoomPresetIndex + 1) % 3;
    final targetScale = switch (next) {
      1 => 0.35, // ~1.5x
      2 => 0.65, // ~2x
      _ => 0.0, // Auto (ML Kit autoZoom active)
    };
    setState(() {
      _zoomPresetIndex = next;
      _zoomScale = targetScale;
    });
    if (next == 0) {
      await _controller.resetZoomScale();
    } else {
      await _controller.setZoomScale(targetScale);
    }
  }

  String get _zoomLabel => switch (_zoomPresetIndex) {
        1 => '1.5x',
        2 => '2x',
        _ => 'Auto',
      };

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
    _triggerSuccessFlash();
    setState(() {
      _pairedSessionId = sessionId;
      _pairedCode = code;
      _sentCount = 0;
      _lastSentBarcode = null;
      _lastSentAt = null;
      _hasDetected = false;
    });
  }

  Future<void> _handleCode(String raw, {bool skipCooldown = false}) async {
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
      if (!skipCooldown &&
          _lastSentBarcode == raw &&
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
        _triggerSuccessFlash();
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

    // 3. Continuous rapid-scan mode for local POS cart
    if (_continuousMode && widget.onBarcodeScanned != null) {
      final now = DateTime.now();
      if (_isProcessingScan) return;
      if (!skipCooldown &&
          _lastLocalBarcode == raw &&
          _lastLocalAt != null &&
          now.difference(_lastLocalAt!) < const Duration(milliseconds: 1500)) {
        return;
      }

      setState(() => _isProcessingScan = true);
      _lastLocalBarcode = raw;
      _lastLocalAt = now;
      _triggerSuccessFlash();

      final label = await widget.onBarcodeScanned!(raw);
      if (!mounted) return;
      setState(() {
        _isProcessingScan = false;
        _scannedCount += 1;
        _lastScannedLabel = label ?? raw;
      });
      return;
    }

    // 4. Standard single-scan mode: return barcode to caller
    if (_hasDetected) return;
    setState(() => _hasDetected = true);
    FeedbackHelper.triggerSuccessFeedback();
    Navigator.of(context).pop(raw);
  }

  Future<void> _onDetect(BarcodeCapture capture) async {
    final barcodes = capture.barcodes;
    if (barcodes.isEmpty) return;

    final raw = barcodes.first.rawValue?.trim();
    if (raw == null || raw.isEmpty) return;

    await _handleCode(raw);
  }

  Future<void> _showManualBarcodeDialog() async {
    final code = await showDialog<String>(
      context: context,
      builder: (_) => const _ScannerInputDialog(
        title: 'Type Barcode',
        labelText: 'Barcode Digits',
        hintText: '4800016644801',
        confirmLabel: 'Add',
        keyboardType: TextInputType.number,
      ),
    );

    if (code != null && code.isNotEmpty && mounted) {
      await _handleCode(code, skipCooldown: true);
    }
  }

  Future<void> _showManualPairDialog() async {
    final code = await showDialog<String>(
      context: context,
      builder: (_) => const _ScannerInputDialog(
        title: 'Pair to Web POS',
        labelText: 'Pairing Code',
        hintText: 'SCAN-1234',
        confirmLabel: 'Pair',
        textCapitalization: TextCapitalization.characters,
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
    final scanRect = Rect.fromCenter(
      center: Offset(size.width / 2, size.height / 2),
      width: scanAreaSize,
      height: scanAreaSize,
    );
    final activeBorderColor = _flashSuccess ? AppColors.successDark : AppColors.primaryDark;

    return Scaffold(
      backgroundColor: Colors.black,
      body: GestureDetector(
        onScaleStart: (_) => _baseZoomScale = _zoomScale,
        onScaleUpdate: (details) {
          if (details.pointerCount < 2) return;
          final next = (_baseZoomScale + (details.scale - 1.0) * 0.5).clamp(0.0, 1.0);
          if ((next - _zoomScale).abs() > 0.02) {
            setState(() {
              _zoomScale = next;
              _zoomPresetIndex = next < 0.05 ? 0 : (next < 0.5 ? 1 : 2);
            });
            unawaited(_controller.setZoomScale(next));
          }
        },
        child: Stack(
          children: [
            // 1. Mobile Camera Scanner (Auto-Zoom + Retail Formats + Center Scan Window)
            MobileScanner(
              controller: _controller,
              scanWindow: scanRect,
              onDetect: _onDetect,
            ),

            // 2. Custom Dark Viewfinder Overlay with Cutout
            CustomPaint(
              size: size,
              painter: _ViewfinderOverlayPainter(
                scanAreaSize: scanAreaSize,
                borderColor: activeBorderColor,
              ),
            ),

            // 3. Animated Flat Solid Scanline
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
                        height: 2.0,
                        width: double.infinity,
                        color: activeBorderColor,
                      ),
                    );
                  },
                ),
              ),
            ),

            // 4. Top Action Controls (Close, Mode/Title, Zoom, Flash, Flip)
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        color: AppColors.surfaceDark,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.borderDark, width: 1.0),
                      ),
                      child: IconButton(
                        icon: const Icon(Icons.close_rounded, color: AppColors.textPrimaryDark, size: 20),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ),

                    // Title / Mode Pill
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceDark,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.borderDark, width: 1.0),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _pairedSessionId != null
                                ? Icons.phonelink_ring_rounded
                                : Icons.barcode_reader,
                            color: _pairedSessionId != null
                                ? AppColors.successDark
                                : AppColors.primaryDark,
                            size: 16,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            _pairedSessionId != null
                                ? 'Web POS: $_pairedCode'
                                : (_continuousMode ? 'Rapid Scan' : 'Scan Barcode'),
                            style: AppTheme.heading(
                              color: AppColors.textPrimaryDark,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Zoom, Flash & Flip Actions
                    Row(
                      children: [
                        InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: _cycleZoomPreset,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                            decoration: BoxDecoration(
                              color: _zoomPresetIndex > 0
                                  ? AppColors.primaryDark
                                  : AppColors.surfaceDark,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: _zoomPresetIndex > 0
                                    ? AppColors.primaryDark
                                    : AppColors.borderDark,
                                width: 1.0,
                              ),
                            ),
                            child: Text(
                              _zoomLabel,
                              style: AppTheme.heading(
                                color: _zoomPresetIndex > 0
                                    ? AppColors.backgroundDark
                                    : AppColors.textPrimaryDark,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          decoration: BoxDecoration(
                            color: _isTorchOn ? AppColors.primaryDark : AppColors.surfaceDark,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: _isTorchOn ? AppColors.primaryDark : AppColors.borderDark,
                              width: 1.0,
                            ),
                          ),
                          child: IconButton(
                            icon: Icon(
                              _isTorchOn
                                  ? Icons.flash_on_rounded
                                  : Icons.flash_off_rounded,
                              color: _isTorchOn
                                  ? AppColors.backgroundDark
                                  : AppColors.textPrimaryDark,
                              size: 19,
                            ),
                            onPressed: () async {
                              await _controller.toggleTorch();
                              setState(() => _isTorchOn = !_isTorchOn);
                            },
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          decoration: BoxDecoration(
                            color: AppColors.surfaceDark,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppColors.borderDark, width: 1.0),
                          ),
                          child: IconButton(
                            icon: const Icon(
                              Icons.flip_camera_ios_rounded,
                              color: AppColors.textPrimaryDark,
                              size: 19,
                            ),
                            onPressed: () => _controller.switchCamera(),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            // 5. Bottom Control Bar: Flat Opaque Surface + Hairline Border + 12px Radius Buttons
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: Container(
                decoration: const BoxDecoration(
                  color: AppColors.surfaceDark,
                  border: Border(
                    top: BorderSide(color: AppColors.borderDark, width: 1.0),
                  ),
                ),
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_pairedSessionId != null) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            decoration: BoxDecoration(
                              color: AppColors.surfaceMutedDark,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: AppColors.successDark, width: 1.0),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.check_circle_rounded,
                                  color: AppColors.successDark,
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Paired to Web POS ($_pairedCode) • $_sentCount sent',
                                        style: AppTheme.heading(
                                          color: AppColors.textPrimaryDark,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      if (_lastSentBarcode != null)
                                        Text(
                                          'Last sent: $_lastSentBarcode',
                                          style: AppTheme.mono(
                                            color: AppColors.successDark,
                                            fontSize: 11,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                TextButton(
                                  style: TextButton.styleFrom(
                                    foregroundColor: AppColors.textPrimaryDark,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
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
                                    style: TextStyle(fontWeight: FontWeight.w700),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ] else ...[
                          if (_lastScannedLabel != null && _continuousMode) ...[
                            Container(
                              margin: const EdgeInsets.only(bottom: 10),
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              decoration: BoxDecoration(
                                color: AppColors.surfaceMutedDark,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: AppColors.successDark, width: 1.0),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.check_circle_rounded,
                                    color: AppColors.successDark,
                                    size: 18,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      _lastScannedLabel!,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTheme.body(
                                        color: AppColors.textPrimaryDark,
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ] else ...[
                            Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: Text(
                                'Auto-zoom active • Aim at barcode or Web POS QR',
                                textAlign: TextAlign.center,
                                style: AppTheme.body(
                                  color: AppColors.textSecondaryDark,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],

                          // Action Row: Type Barcode, Continuous Toggle / Done, Pair Web POS
                          Wrap(
                            alignment: WrapAlignment.center,
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              FilledButton.tonalIcon(
                                style: FilledButton.styleFrom(
                                  backgroundColor: AppColors.surfaceMutedDark,
                                  foregroundColor: AppColors.textPrimaryDark,
                                  elevation: 0,
                                  side: const BorderSide(color: AppColors.borderDark, width: 1.0),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                ),
                                onPressed: _showManualBarcodeDialog,
                                icon: const Icon(Icons.dialpad_rounded, size: 16),
                                label: const Text('Type Code'),
                              ),
                              if (widget.onBarcodeScanned != null)
                                FilledButton.tonalIcon(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: _continuousMode
                                        ? AppColors.primaryDark
                                        : AppColors.surfaceMutedDark,
                                    foregroundColor: _continuousMode
                                        ? AppColors.backgroundDark
                                        : AppColors.textPrimaryDark,
                                    elevation: 0,
                                    side: BorderSide(
                                      color: _continuousMode
                                          ? AppColors.primaryDark
                                          : AppColors.borderDark,
                                      width: 1.0,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                  ),
                                  onPressed: () =>
                                      setState(() => _continuousMode = !_continuousMode),
                                  icon: Icon(
                                    _continuousMode ? Icons.bolt_rounded : Icons.looks_one_rounded,
                                    size: 16,
                                  ),
                                  label: Text(_continuousMode ? 'Rapid: ON' : 'Single'),
                                ),
                              FilledButton.tonalIcon(
                                style: FilledButton.styleFrom(
                                  backgroundColor: AppColors.surfaceMutedDark,
                                  foregroundColor: AppColors.textPrimaryDark,
                                  elevation: 0,
                                  side: const BorderSide(color: AppColors.borderDark, width: 1.0),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                ),
                                onPressed: _showManualPairDialog,
                                icon: const Icon(Icons.phonelink_ring_rounded, size: 16),
                                label: const Text('Pair Web'),
                              ),
                            ],
                          ),

                          if (_continuousMode && _scannedCount > 0) ...[
                            const SizedBox(height: 10),
                            SizedBox(
                              width: double.infinity,
                              child: ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.primaryDark,
                                  foregroundColor: AppColors.backgroundDark,
                                  elevation: 0,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  padding: const EdgeInsets.symmetric(vertical: 12),
                                ),
                                onPressed: () => Navigator.of(context).pop(),
                                icon: const Icon(Icons.check_rounded, size: 18),
                                label: Text('Done ($_scannedCount scanned)'),
                              ),
                            ),
                          ],
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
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

    final backgroundPath = Path()
      ..addRect(Rect.fromLTWH(0, 0, size.width, size.height));
    final cutoutPath = Path()
      ..addRRect(RRect.fromRectAndRadius(rect, const Radius.circular(12)));

    final overlayPath = Path.combine(
      PathOperation.difference,
      backgroundPath,
      cutoutPath,
    );

    canvas.drawPath(
      overlayPath,
      Paint()..color = Colors.black.withValues(alpha: 0.68),
    );

    final cornerPaint = Paint()
      ..color = borderColor
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    const cornerLength = 24.0;
    const cornerRadius = 12.0;

    final topLeft = Path()
      ..moveTo(rect.left, rect.top + cornerLength)
      ..lineTo(rect.left, rect.top + cornerRadius)
      ..arcToPoint(
        Offset(rect.left + cornerRadius, rect.top),
        radius: const Radius.circular(cornerRadius),
      )
      ..lineTo(rect.left + cornerLength, rect.top);
    canvas.drawPath(topLeft, cornerPaint);

    final topRight = Path()
      ..moveTo(rect.right - cornerLength, rect.top)
      ..lineTo(rect.right - cornerRadius, rect.top)
      ..arcToPoint(
        Offset(rect.right, rect.top + cornerRadius),
        radius: const Radius.circular(cornerRadius),
      )
      ..lineTo(rect.right, rect.top + cornerLength);
    canvas.drawPath(topRight, cornerPaint);

    final bottomLeft = Path()
      ..moveTo(rect.left, rect.bottom - cornerLength)
      ..lineTo(rect.left, rect.bottom - cornerRadius)
      ..arcToPoint(
        Offset(rect.left + cornerRadius, rect.bottom),
        radius: const Radius.circular(cornerRadius),
      )
      ..lineTo(rect.left + cornerLength, rect.bottom);
    canvas.drawPath(bottomLeft, cornerPaint);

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

class _ScannerInputDialog extends StatefulWidget {
  final String title;
  final String labelText;
  final String hintText;
  final String confirmLabel;
  final TextInputType keyboardType;
  final TextCapitalization textCapitalization;

  const _ScannerInputDialog({
    required this.title,
    required this.labelText,
    required this.hintText,
    required this.confirmLabel,
    this.keyboardType = TextInputType.text,
    this.textCapitalization = TextCapitalization.none,
  });

  @override
  State<_ScannerInputDialog> createState() => _ScannerInputDialogState();
}

class _ScannerInputDialogState extends State<_ScannerInputDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.title,
        style: AppTheme.heading(fontWeight: FontWeight.w700),
      ),
      content: TextField(
        controller: _controller,
        autofocus: true,
        keyboardType: widget.keyboardType,
        textCapitalization: widget.textCapitalization,
        decoration: InputDecoration(
          labelText: widget.labelText,
          hintText: widget.hintText,
        ),
        onSubmitted: (v) => Navigator.of(context).pop(v.trim()),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: () => Navigator.of(context).pop(_controller.text.trim()),
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}
