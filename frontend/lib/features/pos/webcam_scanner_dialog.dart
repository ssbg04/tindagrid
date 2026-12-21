import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../../core/constants/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/frost_surface.dart';
import '../../core/utils/feedback_helper.dart';

class WebcamScannerDialog extends StatefulWidget {
  final void Function(String barcode) onBarcodeScanned;
  final VoidCallback onOpenCompanionMode;
  final bool isTaglish;

  const WebcamScannerDialog({
    super.key,
    required this.onBarcodeScanned,
    required this.onOpenCompanionMode,
    this.isTaglish = true,
  });

  @override
  State<WebcamScannerDialog> createState() => _WebcamScannerDialogState();
}

class _WebcamScannerDialogState extends State<WebcamScannerDialog> {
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
  bool _hasDetected = false;
  bool _continuousMode = false;
  int _scannedCount = 0;
  String? _lastCode;
  DateTime? _lastAt;
  String? _cameraError;

  @override
  void initState() {
    super.initState();
    _controller = MobileScannerController(
      detectionSpeed: DetectionSpeed.normal,
      facing: CameraFacing.back,
      torchEnabled: false,
      autoZoom: true,
      formats: _retailFormats,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _emitBarcode(String code, {bool skipCooldown = false}) {
    final now = DateTime.now();
    if (_continuousMode) {
      if (!skipCooldown &&
          _lastCode == code &&
          _lastAt != null &&
          now.difference(_lastAt!) < const Duration(milliseconds: 1500)) {
        return;
      }
      FeedbackHelper.triggerSuccessFeedback();
      widget.onBarcodeScanned(code);
      setState(() {
        _lastCode = code;
        _lastAt = now;
        _scannedCount += 1;
      });
      return;
    }

    if (_hasDetected) return;
    setState(() => _hasDetected = true);
    FeedbackHelper.triggerSuccessFeedback();
    widget.onBarcodeScanned(code);
    Navigator.of(context).pop();
  }

  void _onDetect(BarcodeCapture capture) {
    final barcodes = capture.barcodes;
    if (barcodes.isEmpty) return;

    final code = barcodes.first.rawValue?.trim();
    if (code != null && code.isNotEmpty) {
      _emitBarcode(code);
    }
  }

  Future<void> _showManualEntry() async {
    final code = await showDialog<String>(
      context: context,
      builder: (_) => _WebcamManualCodeDialog(isTaglish: widget.isTaglish),
    );

    if (code != null && code.isNotEmpty && mounted) {
      _emitBarcode(code, skipCooldown: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tr = widget.isTaglish;

    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 500, maxHeight: 560),
        child: FrostSurface(
          borderRadius: BorderRadius.circular(22),
          color: const Color(0xE60D1320),
          child: Column(
            children: [
              // Top Bar
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 8, 10),
                child: Row(
                  children: [
                    const Icon(Icons.videocam_rounded, color: AppColors.primary, size: 22),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        tr ? 'Webcam / Laptop Scanner' : 'Webcam Barcode Scanner',
                        style: AppTheme.heading(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: tr ? 'Palitan ang Camera' : 'Switch Camera',
                      icon: const Icon(Icons.flip_camera_ios_rounded, color: Colors.white70, size: 20),
                      onPressed: () => _controller.switchCamera(),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, color: Colors.white70),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),

              // Camera Area / Fallback
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 16),
                    color: Colors.black,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        if (_cameraError == null)
                          MobileScanner(
                            controller: _controller,
                            onDetect: _onDetect,
                            errorBuilder: (context, error) {
                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                if (mounted && _cameraError == null) {
                                  setState(() {
                                    _cameraError = error.errorCode.name;
                                  });
                                }
                              });
                              return const SizedBox.shrink();
                            },
                          ),

                        if (_cameraError != null)
                          Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(Icons.no_photography_rounded, size: 48, color: Colors.amber),
                                const SizedBox(height: 12),
                                Text(
                                  tr
                                      ? 'Hindi ma-access ang webcam ng laptop.'
                                      : 'Cannot access laptop webcam.',
                                  style: AppTheme.heading(color: Colors.white, fontWeight: FontWeight.w700),
                                  textAlign: TextAlign.center,
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  tr
                                      ? 'Kadalasan, malabo ang webcam ng laptop para sa barcode. Gamitin ang smartphone bilang wireless scanner gun!'
                                      : 'Laptop webcams often struggle with barcode focus. Use your smartphone as a wireless scanner gun instead!',
                                  style: AppTheme.body(color: Colors.grey.shade400, fontSize: 12),
                                  textAlign: TextAlign.center,
                                ),
                                const SizedBox(height: 16),
                                FilledButton.icon(
                                  style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
                                  icon: const Icon(Icons.phonelink_ring_rounded, size: 18),
                                  label: Text(
                                    tr ? 'Buksan ang Phone Companion' : 'Open Smartphone Companion',
                                  ),
                                  onPressed: () {
                                    Navigator.of(context).pop();
                                    widget.onOpenCompanionMode();
                                  },
                                ),
                              ],
                            ),
                          )
                        else ...[
                          Container(
                            width: 220,
                            height: 160,
                            decoration: BoxDecoration(
                              border: Border.all(color: AppColors.primary, width: 2.5),
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          if (_scannedCount > 0)
                            Positioned(
                              bottom: 12,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                decoration: BoxDecoration(
                                  color: Colors.green.shade900.withValues(alpha: 0.9),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: Colors.greenAccent.withValues(alpha: 0.5)),
                                ),
                                child: Text(
                                  '$_scannedCount scanned • $_lastCode',
                                  style: AppTheme.mono(color: Colors.white, fontSize: 11),
                                ),
                              ),
                            ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),

              // Bottom controls
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 14),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    TextButton.icon(
                      icon: const Icon(Icons.phonelink_rounded, size: 16, color: AppColors.primary),
                      label: Text(
                        tr ? 'Pair Phone' : 'Pair Phone',
                        style: const TextStyle(color: AppColors.primary, fontSize: 12.5),
                      ),
                      onPressed: () {
                        Navigator.of(context).pop();
                        widget.onOpenCompanionMode();
                      },
                    ),
                    TextButton.icon(
                      icon: const Icon(Icons.dialpad_rounded, size: 16, color: Colors.white70),
                      label: Text(
                        tr ? 'Type Code' : 'Type Code',
                        style: const TextStyle(color: Colors.white70, fontSize: 12.5),
                      ),
                      onPressed: _showManualEntry,
                    ),
                    FilterChip(
                      selected: _continuousMode,
                      onSelected: (val) => setState(() => _continuousMode = val),
                      label: Text(
                        _continuousMode ? 'Rapid: ON' : 'Rapid Scan',
                        style: AppTheme.body(
                          color: Colors.white,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      backgroundColor: Colors.white10,
                      selectedColor: AppColors.primary,
                      checkmarkColor: Colors.white,
                      side: const BorderSide(color: Colors.white24),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WebcamManualCodeDialog extends StatefulWidget {
  final bool isTaglish;

  const _WebcamManualCodeDialog({required this.isTaglish});

  @override
  State<_WebcamManualCodeDialog> createState() => _WebcamManualCodeDialogState();
}

class _WebcamManualCodeDialogState extends State<_WebcamManualCodeDialog> {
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
        widget.isTaglish ? 'I-type ang Barcode' : 'Type Barcode',
        style: AppTheme.heading(fontWeight: FontWeight.w700),
      ),
      content: TextField(
        controller: _controller,
        autofocus: true,
        keyboardType: TextInputType.number,
        decoration: const InputDecoration(
          labelText: 'Barcode Digits',
          hintText: '4800016644801',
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
          child: const Text('Add'),
        ),
      ],
    );
  }
}
