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

  Widget _buildQrBox(double qrSize, Color borderColor) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor, width: 1.0),
      ),
      child: QrImageView(
        data: _session!.pairUrl,
        version: QrVersions.auto,
        size: qrSize,
        eyeStyle: const QrEyeStyle(
          eyeShape: QrEyeShape.square,
          color: AppColors.primary,
        ),
        dataModuleStyle: const QrDataModuleStyle(
          dataModuleShape: QrDataModuleShape.circle,
          color: AppColors.textPrimaryLight,
        ),
      ),
    );
  }

  Widget _buildControlsColumn(bool tr, bool isLight) {
    final surfaceMuted = isLight ? AppColors.surfaceMutedLight : AppColors.surfaceMutedDark;
    final borderColor = isLight ? AppColors.borderLight : AppColors.borderDark;
    final textPrimary = isLight ? AppColors.textPrimaryLight : AppColors.textPrimaryDark;
    final textSecondary = isLight ? AppColors.textSecondaryLight : AppColors.textSecondaryDark;
    final primaryBg = isLight ? AppColors.primary : AppColors.primaryDark;
    final primaryFg = isLight ? Colors.white : const Color(0xFF09090B);
    final successColor = isLight ? AppColors.success : AppColors.successDark;
    final alertColor = isLight ? AppColors.alert : AppColors.alertDark;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_session != null) ...[
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: surfaceMuted,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: borderColor, width: 1.0),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.key_rounded, size: 15, color: textPrimary),
                  const SizedBox(width: 6),
                  Text(
                    'Code: ${_session!.pairingCode}',
                    style: AppTheme.mono(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: textPrimary,
                      letterSpacing: 0.8,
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
                decoration: BoxDecoration(
                  color: successColor,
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
                    color: textSecondary,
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
            style: AppTheme.body(fontSize: 12, color: alertColor),
          ),
        ],

        const SizedBox(height: 12),
        Divider(height: 1, thickness: 1, color: borderColor),
        const SizedBox(height: 12),

        // Test Barcode Push
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _testBarcodeController,
                style: AppTheme.body(fontSize: 13, color: textPrimary),
                decoration: InputDecoration(
                  hintText: tr ? 'I-test ang barcode...' : 'Test barcode push...',
                  hintStyle: AppTheme.body(fontSize: 13, color: textSecondary),
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: borderColor, width: 1.0),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: primaryBg, width: 1.2),
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onSubmitted: (_) => _pushTestBarcode(),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: primaryBg,
                foregroundColor: primaryFg,
                elevation: 0,
                shadowColor: Colors.transparent,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: _pushTestBarcode,
              child: Text(
                tr ? 'I-push' : 'Send',
                style: AppTheme.body(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: primaryFg,
                ),
              ),
            ),
          ],
        ),

        if (_scans.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            tr ? 'Kamakailang Scans (${_scans.length}):' : 'Recent Scans (${_scans.length}):',
            style: AppTheme.body(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 96),
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: _scans.length > 3 ? 3 : _scans.length,
              itemBuilder: (context, i) {
                final s = _scans[i];
                return Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: surfaceMuted,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: borderColor, width: 1.0),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          s.barcode,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.mono(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: textPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        tr ? 'Pumasok' : 'Added',
                        style: AppTheme.body(
                          color: successColor,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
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
    final borderColor = isLight ? AppColors.borderLight : AppColors.borderDark;
    final textPrimary = isLight ? AppColors.textPrimaryLight : AppColors.textPrimaryDark;
    final textSecondary = isLight ? AppColors.textSecondaryLight : AppColors.textSecondaryDark;
    final primaryBg = isLight ? AppColors.primary : AppColors.primaryDark;
    final primaryFg = isLight ? Colors.white : const Color(0xFF09090B);
    final isLandscapeCompact =
        media.orientation == Orientation.landscape && media.size.width >= 560;
    final maxDialogWidth = isLandscapeCompact ? 620.0 : 420.0;
    final maxDialogHeight = (media.size.height - media.viewInsets.bottom) * 0.90;
    final qrSize = isLandscapeCompact
        ? (media.size.height * 0.36).clamp(120.0, 168.0)
        : (media.size.width * 0.42).clamp(130.0, 175.0);

    return Dialog(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: maxDialogWidth,
          maxHeight: maxDialogHeight > 220 ? maxDialogHeight : 220,
        ),
        child: FrostSurface(
          borderRadius: BorderRadius.circular(12),
          padding: const EdgeInsets.all(16),
          child: _isLoading
              ? SizedBox(
                  height: 180,
                  child: Center(
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: primaryBg,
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
                              color: primaryBg,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              Icons.phonelink_ring_rounded,
                              color: primaryFg,
                              size: 20,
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
                                    color: textPrimary,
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
                                    color: textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            icon: Icon(Icons.close_rounded, color: textSecondary),
                            onPressed: () => Navigator.of(context).pop(),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),

                      if (isLandscapeCompact && _session != null)
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            _buildQrBox(qrSize, borderColor),
                            const SizedBox(width: 16),
                            Expanded(child: _buildControlsColumn(tr, isLight)),
                          ],
                        )
                      else ...[
                        if (_session != null) ...[
                          Center(child: _buildQrBox(qrSize, borderColor)),
                          const SizedBox(height: 12),
                        ],
                        _buildControlsColumn(tr, isLight),
                      ],
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}
