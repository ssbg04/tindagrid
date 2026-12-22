import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';

import '../../core/auth/security_provider.dart';
import '../../core/constants/app_colors.dart';
import '../../core/localization/language_provider.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/feedback_helper.dart';
import '../../core/widgets/tinda_ui.dart';

/// Full-screen Store PIN + Biometrics lock overlay.
/// Keeps [MainNavigationShell] mounted underneath so active POS carts are preserved.
class PinLockScreen extends ConsumerStatefulWidget {
  const PinLockScreen({super.key});

  @override
  ConsumerState<PinLockScreen> createState() => _PinLockScreenState();
}

class _PinLockScreenState extends ConsumerState<PinLockScreen> {
  String _entered = '';
  String? _error;
  bool _verifying = false;
  bool _autoPrompted = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeTriggerBiometrics());
  }

  Future<void> _maybeTriggerBiometrics() async {
    if (_autoPrompted || !mounted) return;
    final sec = ref.read(securityProvider);
    if (sec.biometricsAvailable && sec.biometricsEnabled) {
      _autoPrompted = true;
      await _tryBiometrics();
    }
  }

  Future<void> _tryBiometrics() async {
    final tr = ref.read(stringsProvider);
    final ok = await ref.read(securityProvider.notifier).unlockWithBiometrics(
          reason: tr.isTaglish
              ? 'I-verify gamit ang Fingerprint o Face ID para buksan ang TindaGrid'
              : 'Verify with Fingerprint or Face ID to unlock TindaGrid',
        );
    if (ok) {
      await FeedbackHelper.triggerSuccessFeedback();
    }
  }

  Future<void> _onDigit(String digit) async {
    if (_verifying || _entered.length >= 6) return;
    final next = '$_entered$digit';
    setState(() {
      _entered = next;
      _error = null;
    });

    final expectedLen = ref.read(securityProvider).pinLength;
    if (next.length == expectedLen) {
      await _submitPin(next);
    }
  }

  void _onBackspace() {
    if (_verifying || _entered.isEmpty) return;
    setState(() {
      _entered = _entered.substring(0, _entered.length - 1);
      _error = null;
    });
  }

  Future<void> _submitPin(String pin) async {
    if (_verifying || pin.length < 4) return;
    setState(() => _verifying = true);
    final ok = await ref.read(securityProvider.notifier).verifyPin(pin);
    if (!mounted) return;
    if (ok) {
      await FeedbackHelper.triggerSuccessFeedback();
      setState(() {
        _entered = '';
        _error = null;
        _verifying = false;
      });
    } else {
      final tr = ref.read(stringsProvider);
      setState(() {
        _entered = '';
        _error = tr.isTaglish ? 'Maling Store PIN. Subukan muli.' : 'Incorrect Store PIN. Try again.';
        _verifying = false;
      });
    }
  }

  Future<void> _showForgotPinModal() async {
    final tr = ref.read(stringsProvider);
    final sec = ref.read(securityProvider);
    final answerCtrl = TextEditingController();
    final newPinCtrl = TextEditingController();
    final confirmPinCtrl = TextEditingController();
    bool identityVerified = false;
    String? modalError;

    await showTindaAdaptiveModal<void>(
      context,
      maxWidth: 440,
      builder: (ctx, isDialog) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final isLight = Theme.of(ctx).brightness == Brightness.light;
          final subColor = isLight ? AppColors.textSecondaryLight : AppColors.textSecondaryDark;
          final errColor = isLight ? AppColors.alert : AppColors.alertDark;

          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      tr.isTaglish ? 'Nakalimutan ang Store PIN?' : 'Forgot Store PIN?',
                      style: AppTheme.heading(fontSize: 18, fontWeight: FontWeight.w700),
                    ),
                  ),
                  if (isDialog)
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(FLucideIcons.x, size: 18),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              if (!identityVerified) ...[
                Text(
                  tr.isTaglish
                      ? 'I-verify muna ang iyong pagkakakilanlan offline para ma-reset ang Store PIN.'
                      : 'Verify your identity offline to reset or remove your Store PIN.',
                  style: AppTheme.body(fontSize: 12, color: subColor),
                ),
                const SizedBox(height: 14),
                if (sec.biometricsAvailable) ...[
                  ElevatedButton.icon(
                    onPressed: () async {
                      final ok = await ref.read(securityProvider.notifier).authenticateForAdminAction(
                            reason: tr.isTaglish
                                ? 'I-verify gamit ang Biometrics o Phone Lock para ma-reset ang Store PIN'
                                : 'Verify with Biometrics or Phone Lock to reset Store PIN',
                          );
                      if (ok) {
                        setModalState(() {
                          identityVerified = true;
                          modalError = null;
                        });
                      } else {
                        setModalState(() {
                          modalError = tr.isTaglish
                              ? 'Hindi na-verify ang Biometrics / Phone Lock.'
                              : 'Biometrics / Phone Lock verification failed.';
                        });
                      }
                    },
                    icon: const Icon(Icons.fingerprint_rounded, size: 18),
                    label: Text(
                      tr.isTaglish
                          ? 'I-reset gamit ang Biometrics / Phone Lock'
                          : 'Reset with Biometrics / Phone Lock',
                    ),
                  ),
                  if (sec.recoveryQuestion != null) const SizedBox(height: 14),
                ],
                if (sec.recoveryQuestion != null) ...[
                  if (sec.biometricsAvailable) ...[
                    const Divider(height: 1),
                    const SizedBox(height: 12),
                  ],
                  Text(
                    tr.isTaglish ? 'Tanong sa Recovery:' : 'Recovery Question:',
                    style: AppTheme.body(fontSize: 11.5, color: subColor, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    sec.recoveryQuestion!,
                    style: AppTheme.heading(fontSize: 14, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: answerCtrl,
                    decoration: InputDecoration(
                      labelText: tr.isTaglish ? 'Iyong Sagot' : 'Your Answer',
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton(
                    onPressed: () async {
                      final ok = await ref
                          .read(securityProvider.notifier)
                          .verifyRecoveryAnswer(answerCtrl.text);
                      if (ok) {
                        setModalState(() {
                          identityVerified = true;
                          modalError = null;
                        });
                      } else {
                        setModalState(() {
                          modalError = tr.isTaglish
                              ? 'Maling sagot sa recovery question.'
                              : 'Incorrect recovery answer.';
                        });
                      }
                    },
                    child: Text(tr.isTaglish ? 'I-verify ang Sagot' : 'Verify Answer'),
                  ),
                ],
                if (!sec.biometricsAvailable && sec.recoveryQuestion == null)
                  Text(
                    tr.isTaglish
                        ? 'Walang naka-setup na Biometrics o Recovery Question sa device na ito.'
                        : 'No Biometrics or Recovery Question is configured on this device.',
                    style: AppTheme.body(fontSize: 12, color: errColor),
                  ),
              ] else ...[
                Text(
                  tr.isTaglish
                      ? 'Verified! Magtakda ng bagong 4-6 digit Store PIN o alisin ang lock.'
                      : 'Verified! Set a new 4-6 digit Store PIN or remove the lock.',
                  style: AppTheme.body(fontSize: 12, color: subColor),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: newPinCtrl,
                  obscureText: true,
                  maxLength: 6,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: tr.isTaglish ? 'Bagong 4-6 digit PIN' : 'New 4-6 digit PIN',
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: confirmPinCtrl,
                  obscureText: true,
                  maxLength: 6,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: tr.isTaglish ? 'Ulitin ang Bagong PIN' : 'Confirm New PIN',
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () async {
                          await ref.read(securityProvider.notifier).removePin();
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (mounted) {
                            showTindaToast(
                              context,
                              tr.isTaglish ? 'Tinanggal ang Store PIN.' : 'Store PIN removed.',
                              type: TindaToastType.info,
                            );
                          }
                        },
                        child: Text(tr.isTaglish ? 'Alisin Lock' : 'Remove Lock'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () async {
                          final pin = newPinCtrl.text.trim();
                          final confirm = confirmPinCtrl.text.trim();
                          if (!RegExp(r'^\d{4,6}$').hasMatch(pin)) {
                            setModalState(() {
                              modalError = tr.isTaglish
                                  ? 'Ang PIN ay dapat 4 hanggang 6 na numero.'
                                  : 'PIN must be 4 to 6 digits.';
                            });
                            return;
                          }
                          if (pin != confirm) {
                            setModalState(() {
                              modalError = tr.isTaglish
                                  ? 'Hindi magkatugma ang PIN.'
                                  : 'PINs do not match.';
                            });
                            return;
                          }
                          await ref.read(securityProvider.notifier).setPin(pin);
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (mounted) {
                            showTindaToast(
                              context,
                              tr.isTaglish ? 'Na-reset ang Store PIN!' : 'Store PIN reset!',
                              type: TindaToastType.success,
                            );
                          }
                        },
                        child: Text(tr.isTaglish ? 'I-save Bagong PIN' : 'Save New PIN'),
                      ),
                    ),
                  ],
                ),
              ],
              if (modalError != null) ...[
                const SizedBox(height: 10),
                Text(
                  modalError!,
                  style: AppTheme.body(fontSize: 12, color: errColor, fontWeight: FontWeight.w600),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tr = ref.watch(stringsProvider);
    final sec = ref.watch(securityProvider);
    final isLight = Theme.of(context).brightness == Brightness.light;
    final bgColor = isLight ? AppColors.backgroundLight : AppColors.backgroundDark;
    final surfaceColor = isLight ? AppColors.surfaceLight : AppColors.surfaceDark;
    final borderColor = isLight ? AppColors.borderLight : AppColors.borderDark;
    final accentColor = isLight ? AppColors.primary : AppColors.primaryDark;
    final subColor = isLight ? AppColors.textSecondaryLight : AppColors.textSecondaryDark;
    final errorColor = isLight ? AppColors.alert : AppColors.alertDark;
    final dotCount = sec.pinLength.clamp(4, 6);
    final showBiometrics = sec.biometricsAvailable && sec.biometricsEnabled;

    Widget keyButton(String label, VoidCallback onTap) {
      return SizedBox(
        width: 72,
        height: 58,
        child: Material(
          color: surfaceColor,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: borderColor, width: 1),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onTap,
            child: Center(
              child: Text(
                label,
                style: AppTheme.heading(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return PopScope(
      canPop: false,
      child: Material(
        color: bgColor,
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 340),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        color: isLight ? AppColors.primaryLight : AppColors.surfaceMutedDark,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: borderColor),
                      ),
                      child: Icon(FLucideIcons.lock, color: accentColor, size: 26),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      tr.isTaglish ? 'Naka-lock ang TindaGrid' : 'TindaGrid Locked',
                      style: AppTheme.heading(fontSize: 20, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      tr.isTaglish
                          ? 'Ilagay ang iyong Store PIN upang magpatuloy'
                          : 'Enter your Store PIN to continue',
                      style: AppTheme.body(fontSize: 12.5, color: subColor),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 24),

                    // PIN Dots
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: List.generate(dotCount, (i) {
                        final filled = i < _entered.length;
                        return AnimatedContainer(
                          duration: const Duration(milliseconds: 120),
                          margin: const EdgeInsets.symmetric(horizontal: 7),
                          width: 14,
                          height: 14,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: filled ? accentColor : Colors.transparent,
                            border: Border.all(
                              color: _error != null
                                  ? errorColor
                                  : (filled ? accentColor : borderColor),
                              width: 1.8,
                            ),
                          ),
                        );
                      }),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 18,
                      child: _error != null
                          ? Text(
                              _error!,
                              style: AppTheme.body(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: errorColor,
                              ),
                            )
                          : null,
                    ),
                    const SizedBox(height: 16),

                    // Numeric Keypad
                    Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            keyButton('1', () => _onDigit('1')),
                            const SizedBox(width: 14),
                            keyButton('2', () => _onDigit('2')),
                            const SizedBox(width: 14),
                            keyButton('3', () => _onDigit('3')),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            keyButton('4', () => _onDigit('4')),
                            const SizedBox(width: 14),
                            keyButton('5', () => _onDigit('5')),
                            const SizedBox(width: 14),
                            keyButton('6', () => _onDigit('6')),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            keyButton('7', () => _onDigit('7')),
                            const SizedBox(width: 14),
                            keyButton('8', () => _onDigit('8')),
                            const SizedBox(width: 14),
                            keyButton('9', () => _onDigit('9')),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            SizedBox(
                              width: 72,
                              height: 58,
                              child: showBiometrics
                                  ? Material(
                                      color: surfaceColor,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(16),
                                        side: BorderSide(color: borderColor),
                                      ),
                                      child: InkWell(
                                        borderRadius: BorderRadius.circular(16),
                                        onTap: _tryBiometrics,
                                        child: Icon(
                                          Icons.fingerprint_rounded,
                                          color: accentColor,
                                          size: 26,
                                        ),
                                      ),
                                    )
                                  : const SizedBox.shrink(),
                            ),
                            const SizedBox(width: 14),
                            keyButton('0', () => _onDigit('0')),
                            const SizedBox(width: 14),
                            SizedBox(
                              width: 72,
                              height: 58,
                              child: Material(
                                color: surfaceColor,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                  side: BorderSide(color: borderColor),
                                ),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(16),
                                  onTap: _onBackspace,
                                  child: Icon(
                                    Icons.backspace_outlined,
                                    color: subColor,
                                    size: 22,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),

                    if (showBiometrics) ...[
                      const SizedBox(height: 14),
                      TextButton.icon(
                        onPressed: _tryBiometrics,
                        icon: Icon(Icons.fingerprint_rounded, size: 18, color: accentColor),
                        label: Text(
                          tr.isTaglish
                              ? 'Gamitin ang Fingerprint / Face ID'
                              : 'Unlock with Biometrics',
                          style: AppTheme.body(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: accentColor,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 4),
                    TextButton(
                      onPressed: _showForgotPinModal,
                      child: Text(
                        tr.isTaglish ? 'Nakalimutan ang PIN?' : 'Forgot PIN?',
                        style: AppTheme.body(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: subColor,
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
