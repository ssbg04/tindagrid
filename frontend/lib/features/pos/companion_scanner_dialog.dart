import 'dart:async';
import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../core/constants/app_colors.dart';
import '../../core/sync/companion_scanner_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/frost_surface.dart';
import '../../core/utils/feedback_helper.dart';

class CompanionScannerDialog extends StatefulWidget {
  final CompanionScannerService service;
  final void Function(String barcode) onBarcodeReceived;
  final bool isTaglish;

  const CompanionScannerDialog({
    super.key,
    required this.service,
    required this.onBarcodeReceived,
    this.isTaglish = true,
  });

  @override
  State<CompanionScannerDialog> createState() => _CompanionScannerDialogState();
}

class _CompanionScannerDialogState extends State<CompanionScannerDialog> {
  CompanionSessionInfo? _session;
  bool _isLoading = true;
  Timer? _pollTimer;
  String? _lastScanId;
  final List<CompanionScanEvent> _scans = [];
  final TextEditingController _testBarcodeController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _initSession();
  }

  Future<void> _initSession() async {
    try {
      final session = await widget.service.createSession();
      if (mounted) {
        setState(() {
          _session = session;
          _isLoading = false;
        });
        _startPolling();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _startPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(milliseconds: 900), (_) async {
      if (_session == null || !mounted) return;

      final newScans = await widget.service.pollScans(
        sessionId: _session!.sessionId,
        sinceScanId: _lastScanId,
      );

      if (newScans.isNotEmpty && mounted) {
        for (final scan in newScans) {
          _lastScanId = scan.id;
          _scans.insert(0, scan);
          FeedbackHelper.triggerSuccessFeedback();
          widget.onBarcodeReceived(scan.barcode);
        }
        setState(() {});
      }
    });
  }

  void _pushTestBarcode() {
    final code = _testBarcodeController.text.trim();
    if (code.isNotEmpty && _session != null) {
      widget.service.pushScan(
        sessionIdOrCode: _session!.sessionId,
        barcode: code,
      );
      _testBarcodeController.clear();
    }
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _testBarcodeController.dispose();
    super.dispose();
  }

  Widget _buildQrBox(double qrSize) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.borderLight),
      ),
      child: QrImageView(
        data: _session!.pairUrl,
        version: QrVersions.auto,
        size: qrSize,
        eyeStyle: const QrEyeStyle(
          eyeShape: QrEyeShape.square,
          color: Color(0xFF0D9488),
        ),
        dataModuleStyle: const QrDataModuleStyle(
          dataModuleShape: QrDataModuleShape.circle,
          color: Color(0xFF1E293B),
        ),
      ),
    );
  }

  Widget _buildControlsColumn(bool tr, Color subTextColor) {
    final isLight = Theme.of(context).brightness == Brightness.light;
    final accentColor = isLight ? AppColors.primary : AppColors.primaryDark;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_session != null) ...[
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              decoration: BoxDecoration(
                color: isLight
                    ? AppColors.primary.withValues(alpha: 0.08)
                    : AppColors.surfaceMutedDark,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: isLight
                      ? AppColors.primary.withValues(alpha: 0.25)
                      : AppColors.borderDark,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.key_rounded, size: 15, color: accentColor),
                  const SizedBox(width: 6),
                  Text(
                    'Code: ${_session!.pairingCode}',
                    style: AppTheme.heading(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: accentColor,
                      letterSpacing: 1.0,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: const BoxDecoration(
                  color: Colors.green,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  tr
                      ? 'Naka-antabay sa camera ng phone...'
                      : 'Listening for phone camera scans...',
                  textAlign: TextAlign.center,
                  style: AppTheme.body(
                    fontSize: 12,
                    color: subTextColor,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ] else ...[
          Text(
            tr
                ? 'Hindi makagawa ng pairing session. Suriin ang koneksyon.'
                : 'Could not create pairing session. Check your connection.',
            textAlign: TextAlign.center,
            style: AppTheme.body(fontSize: 12, color: AppColors.alert),
          ),
        ],

        const SizedBox(height: 14),
        const Divider(height: 1),
        const SizedBox(height: 12),

        // Test Barcode Push
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _testBarcodeController,
                decoration: InputDecoration(
                  hintText: tr ? 'I-test ang barcode...' : 'Test barcode push...',
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onSubmitted: (_) => _pushTestBarcode(),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton.tonal(
              onPressed: _pushTestBarcode,
              child: Text(tr ? 'I-push' : 'Send'),
            ),
          ],
        ),

        if (_scans.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            tr ? 'Kamakailang Scans (${_scans.length}):' : 'Recent Scans (${_scans.length}):',
            style: AppTheme.body(fontSize: 12, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 88),
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: _scans.length > 3 ? 3 : _scans.length,
              itemBuilder: (context, i) {
                final s = _scans[i];
                return Container(
                  margin: const EdgeInsets.only(bottom: 4),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.grey.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          s.barcode,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.mono(fontSize: 12, fontWeight: FontWeight.w600),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        tr ? 'Pumasok' : 'Added',
                        style: TextStyle(
                          color: Colors.green.shade700,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final tr = widget.isTaglish;
    final media = MediaQuery.of(context);
    final isLight = Theme.of(context).brightness == Brightness.light;
    final subTextColor = isLight ? AppColors.textSecondaryLight : AppColors.textSecondaryDark;
    final isLandscapeCompact =
        media.orientation == Orientation.landscape && media.size.width >= 560;
    final maxDialogWidth = isLandscapeCompact ? 620.0 : 420.0;
    final maxDialogHeight = (media.size.height - media.viewInsets.bottom) * 0.90;
    final qrSize = isLandscapeCompact
        ? (media.size.height * 0.36).clamp(120.0, 168.0)
        : (media.size.width * 0.42).clamp(130.0, 175.0);

    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: maxDialogWidth,
          maxHeight: maxDialogHeight > 220 ? maxDialogHeight : 220,
        ),
        child: FrostSurface(
          borderRadius: BorderRadius.circular(22),
          padding: const EdgeInsets.all(18),
          child: _isLoading
              ? SizedBox(
                  height: 200,
                  child: Center(
                    child: CircularProgressIndicator(
                      color: isLight ? AppColors.primary : AppColors.primaryDark,
                    ),
                  ),
                )
              : SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Responsive Header
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: isLight
                                  ? AppColors.primary.withValues(alpha: 0.12)
                                  : AppColors.surfaceMutedDark,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              Icons.phonelink_ring_rounded,
                              color: isLight ? AppColors.primary : AppColors.primaryDark,
                              size: 22,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  tr ? 'Smartphone Scanner Gun' : 'Smartphone Companion',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTheme.heading(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  tr
                                      ? 'I-pair ang telepono sa POS'
                                      : 'Pair phone camera with POS',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTheme.body(
                                    fontSize: 12,
                                    color: subTextColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () => Navigator.of(context).pop(),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      if (isLandscapeCompact && _session != null)
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            _buildQrBox(qrSize),
                            const SizedBox(width: 18),
                            Expanded(child: _buildControlsColumn(tr, subTextColor)),
                          ],
                        )
                      else ...[
                        if (_session != null) ...[
                          Center(child: _buildQrBox(qrSize)),
                          const SizedBox(height: 14),
                        ],
                        _buildControlsColumn(tr, subTextColor),
                      ],
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}
