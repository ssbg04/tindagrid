import 'dart:convert';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import '../../core/auth/auth_provider.dart';
import '../../core/constants/api_constants.dart';
import '../../core/constants/app_colors.dart';
import '../../core/database/app_database.dart';
import '../../core/localization/language_provider.dart';
import '../../core/sync/sync_provider.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/frost_surface.dart';
import '../../core/theme/theme_provider.dart';
import '../assistant/local_llm_service.dart';
import '../storefront/storefront_settings_card.dart';


class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tr = ref.watch(stringsProvider);
    final currentLang = ref.watch(languageProvider);
    final currentTheme = ref.watch(themeModeProvider);
    final authState = ref.watch(authProvider);
    final syncState = ref.watch(syncProvider);
    final isLight = Theme.of(context).brightness == Brightness.light;
    final borderColor = isLight ? AppColors.borderLight : AppColors.borderDark;

    return Scaffold(
      appBar: FrostAppBar(
        title: Text(
          tr.settingsTitle,
          style: AppTheme.heading(fontWeight: FontWeight.w700, fontSize: 20),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // Soft UI Theme Switcher Section (Light / Dark / System)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: SoftDecorations.card(context, radius: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      isLight ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
                      color: AppColors.primary,
                      size: 22,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      tr.themeSection,
                      style: AppTheme.heading(fontWeight: FontWeight.w700, fontSize: 15),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    // Light Theme Button
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          backgroundColor: currentTheme == ThemeMode.light
                              ? AppColors.primary
                              : Colors.transparent,
                          foregroundColor: currentTheme == ThemeMode.light
                              ? Colors.white
                              : (isLight ? AppColors.textPrimaryLight : AppColors.textPrimaryDark),
                          side: BorderSide(
                            color: currentTheme == ThemeMode.light
                                ? AppColors.primary
                                : borderColor,
                            width: 1.0,
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        onPressed: () {
                          ref.read(themeModeProvider.notifier).setThemeMode(ThemeMode.light);
                        },
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.wb_sunny_rounded, size: 16),
                            const SizedBox(width: 6),
                            Text(tr.themeLight, style: AppTheme.body(fontWeight: FontWeight.w700, fontSize: 12)),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    // Dark Theme Button
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          backgroundColor: currentTheme == ThemeMode.dark
                              ? AppColors.primary
                              : Colors.transparent,
                          foregroundColor: currentTheme == ThemeMode.dark
                              ? Colors.white
                              : (isLight ? AppColors.textPrimaryLight : AppColors.textPrimaryDark),
                          side: BorderSide(
                            color: currentTheme == ThemeMode.dark
                                ? AppColors.primary
                                : borderColor,
                            width: 1.0,
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        onPressed: () {
                          ref.read(themeModeProvider.notifier).setThemeMode(ThemeMode.dark);
                        },
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.nightlight_round, size: 16),
                            const SizedBox(width: 6),
                            Text(tr.themeDark, style: AppTheme.body(fontWeight: FontWeight.w700, fontSize: 12)),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    // System Mode Button
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          backgroundColor: currentTheme == ThemeMode.system
                              ? AppColors.primary
                              : Colors.transparent,
                          foregroundColor: currentTheme == ThemeMode.system
                              ? Colors.white
                              : (isLight ? AppColors.textPrimaryLight : AppColors.textPrimaryDark),
                          side: BorderSide(
                            color: currentTheme == ThemeMode.system
                                ? AppColors.primary
                                : borderColor,
                            width: 1.0,
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        onPressed: () {
                          ref.read(themeModeProvider.notifier).setThemeMode(ThemeMode.system);
                        },
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.settings_suggest_rounded, size: 16),
                            const SizedBox(width: 6),
                            Text(tr.themeSystem, style: AppTheme.body(fontWeight: FontWeight.w700, fontSize: 12)),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Divider(height: 1, color: borderColor),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Icon(
                      Icons.battery_saver_rounded,
                      size: 18,
                      color: ref.watch(reduceBlurProvider)
                          ? AppColors.primary
                          : (isLight
                              ? AppColors.textSecondaryLight
                              : AppColors.textSecondaryDark),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Reduce Blur (Battery Saver)',
                            style: AppTheme.body(
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                            ),
                          ),
                          Text(
                            'Disables frosted glass blur to save battery & RAM',
                            style: AppTheme.body(
                              fontSize: 11,
                              color: isLight
                                  ? AppColors.textSecondaryLight
                                  : AppColors.textSecondaryDark,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Switch.adaptive(
                      value: ref.watch(reduceBlurProvider),
                      activeTrackColor: AppColors.primary,
                      onChanged: (val) {
                        ref.read(reduceBlurProvider.notifier).setEnabled(val);
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Soft UI Language Switcher Section (Taglish / English)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: SoftDecorations.card(context, radius: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.language_rounded, color: AppColors.primary, size: 22),
                    const SizedBox(width: 8),
                    Text(
                      tr.languageSection,
                      style: AppTheme.heading(fontWeight: FontWeight.w700, fontSize: 15),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          backgroundColor: currentLang == AppLanguage.taglish
                              ? AppColors.primary
                              : Colors.transparent,
                          foregroundColor: currentLang == AppLanguage.taglish
                              ? Colors.white
                              : (isLight ? AppColors.textPrimaryLight : AppColors.textPrimaryDark),
                          side: BorderSide(
                            color: currentLang == AppLanguage.taglish
                                ? AppColors.primary
                                : borderColor,
                            width: 1.0,
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        onPressed: () {
                          ref.read(languageProvider.notifier).setLanguage(AppLanguage.taglish);
                        },
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Text('🇵🇭 ', style: TextStyle(fontSize: 15)),
                            Text('Taglish', style: AppTheme.body(fontWeight: FontWeight.w700, fontSize: 13)),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          backgroundColor: currentLang == AppLanguage.english
                              ? AppColors.primary
                              : Colors.transparent,
                          foregroundColor: currentLang == AppLanguage.english
                              ? Colors.white
                              : (isLight ? AppColors.textPrimaryLight : AppColors.textPrimaryDark),
                          side: BorderSide(
                            color: currentLang == AppLanguage.english
                                ? AppColors.primary
                                : borderColor,
                            width: 1.0,
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        onPressed: () {
                          ref.read(languageProvider.notifier).setLanguage(AppLanguage.english);
                        },
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Text('🇺🇸 ', style: TextStyle(fontSize: 15)),
                            Text('English', style: AppTheme.body(fontWeight: FontWeight.w700, fontSize: 13)),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Soft UI Cloud Sync & Multi-Device Sync Card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: SoftDecorations.card(context, radius: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.cloud_sync_rounded, color: AppColors.primary, size: 22),
                        const SizedBox(width: 8),
                        Text(
                          tr.cloudBackupTitle,
                          style: AppTheme.heading(fontWeight: FontWeight.w700, fontSize: 15),
                        ),
                      ],
                    ),
                    // Online / Offline Status Badge
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: syncState.isOnline
                            ? AppColors.primaryLight.withValues(alpha: 0.3)
                            : Colors.amber.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircleAvatar(
                            radius: 4,
                            backgroundColor: syncState.isOnline ? AppColors.primary : Colors.amber.shade800,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            syncState.isOnline
                                ? (tr.isTaglish ? 'Online' : 'Online')
                                : (tr.isTaglish ? 'Offline (Ligtas)' : 'Offline (Safe)'),
                            style: AppTheme.body(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: syncState.isOnline ? AppColors.primary : Colors.amber.shade900,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  tr.cloudBackupSubtitle,
                  style: AppTheme.body(
                    fontSize: 12,
                    color: isLight ? AppColors.textSecondaryLight : AppColors.textSecondaryDark,
                  ),
                ),
                const SizedBox(height: 12),

                // Cloud Account Sign-In / Status Banner (Better Auth: Google + Email)
                _CloudAccountSection(
                  authState: authState,
                  isTaglish: tr.isTaglish,
                  isLight: isLight,
                  borderColor: borderColor,
                ),
                const SizedBox(height: 12),

                // Live Sync Status Box
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isLight ? AppColors.backgroundLight : AppColors.backgroundDark,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: borderColor, width: 0.8),
                  ),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              tr.isTaglish ? 'Mga Bagong Benta (Naka-queue):' : 'Pending Local Changes:',
                              style: AppTheme.body(fontSize: 12, fontWeight: FontWeight.w600),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: syncState.pendingCount > 0
                                  ? Colors.amber.withValues(alpha: 0.2)
                                  : AppColors.primaryLight.withValues(alpha: 0.3),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              syncState.pendingCount > 0
                                  ? '${syncState.pendingCount} ${tr.isTaglish ? "naghihintay" : "pending"}'
                                  : (tr.isTaglish ? '0 (Updated)' : '0 (Up to date)'),
                              style: AppTheme.body(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: syncState.pendingCount > 0 ? Colors.amber.shade900 : AppColors.primary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              tr.isTaglish ? 'Huling Na-sync:' : 'Last Cloud Sync:',
                              style: AppTheme.body(fontSize: 12, color: isLight ? AppColors.textSecondaryLight : AppColors.textSecondaryDark),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            syncState.lastSyncedAt != null
                                ? '${syncState.lastSyncedAt!.hour.toString().padLeft(2, '0')}:${syncState.lastSyncedAt!.minute.toString().padLeft(2, '0')} (${syncState.lastSyncedAt!.month}/${syncState.lastSyncedAt!.day})'
                                : (tr.isTaglish ? 'Hindi pa' : 'Not yet'),
                            style: AppTheme.body(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // Action Buttons: Sync Now & Disaster Recovery
                Row(
                  children: [
                    // Manual "Sync Now" Button
                    Expanded(
                      flex: 3,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          minimumSize: const Size.fromHeight(46),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: syncState.isSyncing
                            ? null
                            : () async {
                                final scaffold = ScaffoldMessenger.of(context);
                                if (!authState.isAuthenticated) {
                                  scaffold.showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        tr.isTaglish
                                            ? 'Mag-sign in muna gamit ang Google o Email para makapag-sync.'
                                            : 'Sign in with Google or Email first to sync with cloud.',
                                      ),
                                      backgroundColor: Colors.amber.shade800,
                                    ),
                                  );
                                  return;
                                }
                                try {
                                  final success = await ref.read(syncProvider.notifier).syncNow();
                                  scaffold.showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        success
                                            ? (tr.isTaglish
                                                ? 'Matagumpay na nai-sync sa Neon Cloud!'
                                                : 'Successfully synced with Neon Cloud!')
                                            : (tr.isTaglish
                                                ? 'Naka-offline. Ligtas ang benta sa lokal database.'
                                                : 'Offline. Sales safely preserved locally.'),
                                      ),
                                      backgroundColor:
                                          success ? AppColors.primary : Colors.amber.shade800,
                                    ),
                                  );
                                } catch (e) {
                                  scaffold.showSnackBar(
                                    SnackBar(
                                      content: Text('Sync Error: $e'),
                                      backgroundColor: Colors.red.shade700,
                                    ),
                                  );
                                }
                              },
                        icon: syncState.isSyncing
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : const Icon(Icons.sync_rounded, size: 18),
                        label: Text(
                          syncState.isSyncing
                              ? (tr.isTaglish ? 'Nagsi-sync...' : 'Syncing...')
                              : tr.syncNowButton,
                          style: AppTheme.heading(fontSize: 13, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),

                    // Disaster Recovery / Restore from Cloud Button
                    Expanded(
                      flex: 2,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(46),
                          side: BorderSide(color: borderColor),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: syncState.isRestoring
                            ? null
                            : () async {
                                if (!authState.isAuthenticated) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        tr.isTaglish
                                            ? 'Mag-sign in muna bago mag-restore mula sa cloud.'
                                            : 'Sign in first to restore data from cloud.',
                                      ),
                                      backgroundColor: Colors.amber.shade800,
                                    ),
                                  );
                                  return;
                                }
                                final confirm = await showDialog<bool>(
                                  context: context,
                                  builder: (ctx) => AlertDialog(
                                    title: Row(
                                      children: [
                                        const Icon(Icons.settings_backup_restore_rounded, color: AppColors.primary),
                                        const SizedBox(width: 8),
                                        Text(
                                          tr.isTaglish ? 'Disaster Recovery' : 'Disaster Recovery',
                                          style: AppTheme.heading(fontWeight: FontWeight.w700),
                                        ),
                                      ],
                                    ),
                                    content: Text(
                                      tr.isTaglish
                                          ? 'I-restore ang buong tindahan mula sa Neon Cloud?\n\nBabawiin ang lahat ng produkto, utang, at mga talaan mula sa backup. Tamang-tama ito kung bago ang iyong cellphone o nag-log in ka sa laptop.'
                                          : 'Restore entire store catalog and ledgers from Neon Cloud?\n\nThis will rehydrate your products, debts, and sales from the cloud backup. Ideal when logging in on a secondary device or replacement phone.',
                                      style: AppTheme.body(fontSize: 13),
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () => Navigator.of(ctx).pop(false),
                                        child: Text(tr.isTaglish ? 'Kanselahin' : 'Cancel'),
                                      ),
                                      ElevatedButton(
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: AppColors.primary,
                                        ),
                                        onPressed: () => Navigator.of(ctx).pop(true),
                                        child: Text(
                                          tr.isTaglish ? 'I-restore Ngayon' : 'Restore Now',
                                          style: AppTheme.heading(fontWeight: FontWeight.w700),
                                        ),
                                      ),
                                    ],
                                  ),
                                );

                                if (confirm == true && context.mounted) {
                                  final scaffold = ScaffoldMessenger.of(context);
                                  try {
                                    final counts = await ref.read(syncProvider.notifier).restoreFromCloud();
                                    scaffold.showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          tr.isTaglish
                                              ? '✅ Naibalik mula sa cloud: ${counts["products"] ?? 0} paninda, ${counts["debts"] ?? 0} utang!'
                                              : '✅ Successfully restored: ${counts["products"] ?? 0} products, ${counts["debts"] ?? 0} debts!',
                                        ),
                                        backgroundColor: AppColors.primary,
                                      ),
                                    );
                                  } catch (e) {
                                    scaffold.showSnackBar(
                                      SnackBar(
                                        content: Text('Disaster Recovery Error: $e'),
                                        backgroundColor: Colors.red.shade700,
                                      ),
                                    );
                                  }
                                }
                              },
                        icon: syncState.isRestoring
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.settings_backup_restore_rounded, size: 16),
                        label: Text(
                          tr.isTaglish ? 'I-restore' : 'Restore',
                          style: AppTheme.heading(fontSize: 12, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Public Web Storefront Card (Cloudflare Pages)
          const StorefrontSettingsCard(),
          const SizedBox(height: 14),

          // Optional On-Device Local AI (Qwen 2.5 0.5B)
          const _LocalAiSettingsCard(),
          const SizedBox(height: 14),

          // Soft UI Security & PIN Card

          Container(
            decoration: SoftDecorations.card(context, radius: 16),
            child: Material(
              color: Colors.transparent,
              child: ListTile(
                dense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                leading: CircleAvatar(
                  radius: 19,
                  backgroundColor: AppColors.primaryLight,
                  child: const Icon(Icons.lock_outline_rounded, color: AppColors.primary, size: 18),
                ),
                title: Text(
                  tr.securitySection,
                  style: AppTheme.body(fontWeight: FontWeight.w700, fontSize: 14),
                ),
                subtitle: Text(
                  tr.isTaglish ? '4-6 digit Store PIN & Fingerprint' : '4-6 digit Store PIN & Biometrics',
                  style: AppTheme.body(
                    fontSize: 12,
                    color: isLight ? AppColors.textSecondaryLight : AppColors.textSecondaryDark,
                  ),
                ),
                trailing: const Icon(Icons.chevron_right_rounded, size: 20),
                onTap: () => _showSecurityModal(context, ref, tr),
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Soft UI System Status, Diagnostics & Local Backup Card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: SoftDecorations.card(context, radius: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.info_outline_rounded, color: Colors.grey, size: 20),
                    const SizedBox(width: 8),
                    Text(
                      tr.aboutTindaGrid,
                      style: AppTheme.heading(fontWeight: FontWeight.w700, fontSize: 14),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  tr.systemStatusSubtitle,
                  style: AppTheme.body(
                    fontSize: 12,
                    color: isLight ? AppColors.textSecondaryLight : AppColors.textSecondaryDark,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'SQLite Drift (Local) + Hono API (${ApiConstants.defaultBaseUrl}) + Neon PostgreSQL + R2',
                  style: AppTheme.body(
                    fontSize: 11,
                    color: isLight ? AppColors.textSecondaryLight : AppColors.textSecondaryDark,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(color: borderColor),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: () => _testCloudConnection(context, tr),
                      icon: const Icon(Icons.network_check_rounded, size: 16),
                      label: Text(
                        tr.isTaglish ? 'I-test ang Cloud API' : 'Test Cloud Connection',
                        style: AppTheme.body(fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                    ),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(color: borderColor),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: () => _exportLocalBackupJson(context, ref, tr),
                      icon: const Icon(Icons.download_rounded, size: 16),
                      label: Text(
                        tr.isTaglish ? 'Kopyahin Local Backup (JSON)' : 'Copy Local Backup (JSON)',
                        style: AppTheme.body(fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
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

  Future<void> _showSecurityModal(BuildContext context, WidgetRef ref, AppStrings tr) async {
    const storage = FlutterSecureStorage();
    const pinKey = 'tg_local_store_pin';
    String? existingPin;
    try {
      existingPin = await storage.read(key: pinKey);
    } catch (_) {}

    if (!context.mounted) return;
    final pinCtrl = TextEditingController();

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final isLight = Theme.of(ctx).brightness == Brightness.light;
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Container(
              padding: EdgeInsets.fromLTRB(
                20,
                20,
                20,
                MediaQuery.of(ctx).viewInsets.bottom + 20,
              ),
              decoration: BoxDecoration(
                color: isLight ? Colors.white : AppColors.surfaceDark,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
              ),
              child: SafeArea(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      tr.securitySection,
                      style: AppTheme.heading(fontSize: 18, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      existingPin != null
                          ? (tr.isTaglish
                              ? 'May naka-set na Store PIN sa device na ito.'
                              : 'A local Store PIN is currently set on this device.')
                          : (tr.isTaglish
                              ? 'Magtakda ng 4-6 digit Store PIN para protektahan ang settings.'
                              : 'Set a 4-6 digit Store PIN stored in device secure storage.'),
                      style: AppTheme.body(fontSize: 12, color: Colors.grey.shade600),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: pinCtrl,
                      obscureText: true,
                      maxLength: 6,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: existingPin != null
                            ? (tr.isTaglish ? 'Bagong 4-6 digit PIN' : 'New 4-6 digit PIN')
                            : '4-6 digit Store PIN',
                        prefixIcon: const Icon(Icons.pin_outlined, size: 20),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton(
                            onPressed: () async {
                              final pin = pinCtrl.text.trim();
                              if (!RegExp(r'^\d{4,6}$').hasMatch(pin)) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      tr.isTaglish
                                          ? 'Ang PIN ay dapat 4 hanggang 6 na numero.'
                                          : 'PIN must be 4 to 6 digits.',
                                    ),
                                    backgroundColor: Colors.red.shade700,
                                  ),
                                );
                                return;
                              }
                              await storage.write(key: pinKey, value: pin);
                              if (ctx.mounted) Navigator.pop(ctx);
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      tr.isTaglish ? 'Na-save ang Store PIN!' : 'Store PIN saved!',
                                    ),
                                    backgroundColor: AppColors.primary,
                                  ),
                                );
                              }
                            },
                            child: Text(tr.isTaglish ? 'I-save ang PIN' : 'Save PIN'),
                          ),
                        ),
                        if (existingPin != null) ...[
                          const SizedBox(width: 8),
                          OutlinedButton(
                            onPressed: () async {
                              await storage.delete(key: pinKey);
                              if (ctx.mounted) Navigator.pop(ctx);
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      tr.isTaglish ? 'Tinanggal ang Store PIN.' : 'Store PIN removed.',
                                    ),
                                  ),
                                );
                              }
                            },
                            child: Text(tr.isTaglish ? 'Alisin' : 'Remove'),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final ok = await ref.read(authProvider.notifier).unlockWithBiometrics();
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                ok
                                    ? (tr.isTaglish
                                        ? 'Verified ang Biometrics!'
                                        : 'Biometrics verified!')
                                    : (tr.isTaglish
                                        ? 'Hindi available o kinansela ang Biometrics.'
                                        : 'Biometrics unavailable or canceled.'),
                              ),
                              backgroundColor: ok ? AppColors.primary : Colors.amber.shade800,
                            ),
                          );
                        }
                      },
                      icon: const Icon(Icons.fingerprint_rounded, size: 18),
                      label: Text(tr.isTaglish ? 'I-test ang Fingerprint / Face ID' : 'Test Biometrics'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _testCloudConnection(BuildContext context, AppStrings tr) async {
    final scaffold = ScaffoldMessenger.of(context);
    final sw = Stopwatch()..start();
    try {
      final res = await http
          .get(Uri.parse('${ApiConstants.defaultBaseUrl}/health'))
          .timeout(const Duration(seconds: 6));
      sw.stop();
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final dbState = data['database'] ?? 'unknown';
        scaffold.showSnackBar(
          SnackBar(
            content: Text(
              'API OK (${sw.elapsedMilliseconds}ms) • DB: $dbState',
            ),
            backgroundColor: AppColors.primary,
          ),
        );
      } else {
        scaffold.showSnackBar(
          SnackBar(
            content: Text('API HTTP ${res.statusCode} (${sw.elapsedMilliseconds}ms)'),
            backgroundColor: Colors.amber.shade800,
          ),
        );
      }
    } catch (e) {
      sw.stop();
      scaffold.showSnackBar(
        SnackBar(
          content: Text('Connection failed (${sw.elapsedMilliseconds}ms): $e'),
          backgroundColor: Colors.red.shade700,
        ),
      );
    }
  }

  Future<void> _exportLocalBackupJson(
    BuildContext context,
    WidgetRef ref,
    AppStrings tr,
  ) async {
    final scaffold = ScaffoldMessenger.of(context);
    try {
      final db = ref.read(databaseProvider);
      final products = await db.watchAllProducts().first;
      final debts = await db.watchAllDebts().first;
      final payload = {
        'exportedAt': DateTime.now().toIso8601String(),
        'counts': {
          'products': products.length,
          'debts': debts.length,
        },
        'products': products
            .map(
              (p) => {
                'id': p.id,
                'barcode': p.barcode,
                'name': p.name,
                'category': p.category,
                'costPrice': p.costPrice,
                'sellingPrice': p.sellingPrice,
                'currentStock': p.currentStock,
                'unit': p.unit,
                'isTingi': p.isTingi,
              },
            )
            .toList(),
        'debts': debts
            .map(
              (d) => {
                'id': d.id,
                'customerName': d.customerName,
                'customerPhone': d.customerPhone,
                'totalAmount': d.totalAmount,
                'remainingBalance': d.remainingBalance,
                'status': d.status,
                'notes': d.notes,
              },
            )
            .toList(),
      };
      await Clipboard.setData(
        ClipboardData(text: const JsonEncoder.withIndent('  ').convert(payload)),
      );
      scaffold.showSnackBar(
        SnackBar(
          content: Text(
            tr.isTaglish
                ? 'Nakopya ang backup JSON (${products.length} paninda, ${debts.length} utang).'
                : 'Backup JSON copied (${products.length} products, ${debts.length} debts).',
          ),
          backgroundColor: AppColors.primary,
        ),
      );
    } catch (e) {
      scaffold.showSnackBar(
        SnackBar(
          content: Text('Backup export failed: $e'),
          backgroundColor: Colors.red.shade700,
        ),
      );
    }
  }
}

class _CloudAccountSection extends ConsumerWidget {
  final dynamic authState;
  final bool isTaglish;
  final bool isLight;
  final Color borderColor;

  const _CloudAccountSection({
    required this.authState,
    required this.isTaglish,
    required this.isLight,
    required this.borderColor,
  });

  bool get _supportsGoogleSignIn =>
      kIsWeb ||
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isAuthenticated = authState.isAuthenticated == true;
    final isLoading = authState.isLoading == true;

    if (isAuthenticated && authState.user != null) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.primaryLight.withValues(alpha: 0.22),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.primary.withValues(alpha: 0.35)),
        ),
        child: Row(
          children: [
            const CircleAvatar(
              radius: 18,
              backgroundColor: AppColors.primary,
              child: Icon(Icons.verified_user_rounded, color: Colors.white, size: 18),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    authState.user.fullName as String,
                    style: AppTheme.heading(fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                  Text(
                    '${authState.user.displayContact}${authState.store != null ? ' • ${authState.store.name}' : ''}',
                    style: AppTheme.body(
                      fontSize: 11,
                      color: isLight ? AppColors.textSecondaryLight : AppColors.textSecondaryDark,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            TextButton(
              onPressed: () async {
                await ref.read(authProvider.notifier).logout();
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        isTaglish ? 'Naka-sign out na sa cloud account.' : 'Signed out of cloud account.',
                      ),
                    ),
                  );
                }
              },
              child: Text(
                isTaglish ? 'Sign out' : 'Sign out',
                style: AppTheme.body(fontSize: 12, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isLight ? AppColors.backgroundLight : AppColors.backgroundDark,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor, width: 0.8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            isTaglish
                ? 'Mag-sign in para mai-save at ma-sync ang paninda sa cloud:'
                : 'Sign in to save and sync your store data to the cloud:',
            style: AppTheme.body(fontSize: 12, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 10),
          if (_supportsGoogleSignIn) ...[
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: isLight ? Colors.white : AppColors.surfaceDark,
                foregroundColor: isLight ? AppColors.textPrimaryLight : AppColors.textPrimaryDark,
                side: BorderSide(color: borderColor),
                elevation: 0,
                minimumSize: const Size.fromHeight(44),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: isLoading
                  ? null
                  : () async {
                      final scaffold = ScaffoldMessenger.of(context);
                      try {
                        await ref.read(authProvider.notifier).signInWithGoogle();
                        scaffold.showSnackBar(
                          SnackBar(
                            content: Text(
                              isTaglish
                                  ? 'Matagumpay na naka-sign in gamit ang Google!'
                                  : 'Signed in with Google! Cloud sync active.',
                            ),
                            backgroundColor: AppColors.primary,
                          ),
                        );
                      } catch (e) {
                        scaffold.showSnackBar(
                          SnackBar(
                            content: Text('Google Sign-In: $e'),
                            backgroundColor: Colors.red.shade700,
                          ),
                        );
                      }
                    },
              icon: isLoading
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.g_mobiledata_rounded, size: 24, color: AppColors.primary),
              label: Text(
                isTaglish ? 'Mag-sign in gamit ang Google' : 'Continue with Google',
                style: AppTheme.heading(fontWeight: FontWeight.w700, fontSize: 13),
              ),
            ),
            const SizedBox(height: 8),
          ],
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(40),
              side: BorderSide(color: borderColor),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: isLoading ? null : () => _showEmailAuthDialog(context, ref),
            icon: const Icon(Icons.email_outlined, size: 16),
            label: Text(
              isTaglish ? 'Gumamit ng Email at Password' : 'Sign in / Register with Email',
              style: AppTheme.body(fontWeight: FontWeight.w600, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showEmailAuthDialog(BuildContext context, WidgetRef ref) async {
    final nameCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final passwordCtrl = TextEditingController();
    bool isRegister = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(
            isRegister
                ? (isTaglish ? 'Gumawa ng Cloud Account' : 'Create Cloud Account')
                : (isTaglish ? 'Mag-sign in sa Cloud' : 'Sign in to Cloud'),
            style: AppTheme.heading(fontWeight: FontWeight.w700),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isRegister) ...[
                TextField(
                  controller: nameCtrl,
                  decoration: InputDecoration(
                    labelText: isTaglish ? 'Pangalan' : 'Full Name',
                  ),
                ),
                const SizedBox(height: 8),
              ],
              TextField(
                controller: emailCtrl,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: 'Email'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: passwordCtrl,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Password'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => setDialogState(() => isRegister = !isRegister),
              child: Text(
                isRegister
                    ? (isTaglish ? 'May account na? Sign in' : 'Have an account? Sign in')
                    : (isTaglish ? 'Walang account? Register' : 'New here? Register'),
              ),
            ),
            ElevatedButton(
              onPressed: () async {
                final navigator = Navigator.of(ctx);
                final scaffold = ScaffoldMessenger.of(context);
                try {
                  if (isRegister) {
                    await ref.read(authProvider.notifier).signUpWithEmail(
                          name: nameCtrl.text,
                          email: emailCtrl.text,
                          password: passwordCtrl.text,
                        );
                  } else {
                    await ref.read(authProvider.notifier).signInWithEmail(
                          email: emailCtrl.text,
                          password: passwordCtrl.text,
                        );
                  }
                  navigator.pop();
                  scaffold.showSnackBar(
                    SnackBar(
                      content: Text(
                        isTaglish ? 'Naka-sign in na! Nagsi-sync sa cloud.' : 'Signed in! Syncing to cloud.',
                      ),
                      backgroundColor: AppColors.primary,
                    ),
                  );
                } catch (e) {
                  scaffold.showSnackBar(
                    SnackBar(
                      content: Text('Auth Error: $e'),
                      backgroundColor: Colors.red.shade700,
                    ),
                  );
                }
              },
              child: Text(isRegister ? 'Register' : 'Sign in'),
            ),
          ],
        ),
      ),
    );
  }
}

class _LocalAiSettingsCard extends ConsumerWidget {
  const _LocalAiSettingsCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tr = ref.watch(stringsProvider);
    final llm = ref.watch(localLlmProvider);
    final isLight = Theme.of(context).brightness == Brightness.light;
    final borderColor = isLight ? AppColors.borderLight : AppColors.borderDark;
    final subTextColor =
        isLight ? AppColors.textSecondaryLight : AppColors.textSecondaryDark;
    final sizeMb = llm.modelSizeBytes > 0
        ? '${(llm.modelSizeBytes / (1024 * 1024)).toStringAsFixed(0)} MB'
        : '~400 MB';
    final downloadedMb = (llm.downloadedBytes / (1024 * 1024)).toStringAsFixed(1);
    final totalMb = llm.totalBytes > 0
        ? (llm.totalBytes / (1024 * 1024)).toStringAsFixed(0)
        : '400';

    final statusLabel = !llm.isSupported
        ? 'Android Only'
        : llm.isDownloading
            ? '${(llm.downloadProgress * 100).toStringAsFixed(0)}%'
            : llm.isDownloaded
                ? (llm.isEnabled ? 'Active • $sizeMb' : 'Ready • $sizeMb')
                : 'Optional';

    final statusColor = !llm.isSupported
        ? subTextColor
        : llm.isDownloaded && llm.isEnabled
            ? AppColors.success
            : AppColors.primary;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: SoftDecorations.card(context, radius: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.memory_rounded, color: AppColors.primary, size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Offline Local AI (Qwen 2.5 0.5B)',
                      style: AppTheme.heading(fontWeight: FontWeight.w700, fontSize: 15),
                    ),
                    Text(
                      tr.isTaglish
                          ? 'Opsyonal • Maglo-load lang kapag bukas si TindaBot'
                          : 'Optional • Loads only while TindaBot is open to save RAM',
                      style: AppTheme.body(fontSize: 11.5, color: subTextColor),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  statusLabel,
                  style: AppTheme.heading(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: statusColor,
                  ),
                ),
              ),
            ],
          ),
          if (llm.isDownloading) ...[
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: llm.downloadProgress > 0 ? llm.downloadProgress : null,
                minHeight: 7,
                backgroundColor: borderColor,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Downloading Qwen 2.5 ($downloadedMb / $totalMb MB)...',
                  style: AppTheme.body(fontSize: 11.5, color: subTextColor),
                ),
                TextButton(
                  style: TextButton.styleFrom(
                    minimumSize: Size.zero,
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () => ref.read(localLlmProvider.notifier).cancelDownload(),
                  child: const Text('Cancel', style: TextStyle(color: AppColors.alert)),
                ),
              ],
            ),
          ],
          if (llm.error != null) ...[
            const SizedBox(height: 8),
            Text(
              llm.error!,
              style: AppTheme.body(fontSize: 11.5, color: AppColors.alert),
            ),
          ],
          const SizedBox(height: 12),
          if (!llm.isSupported)
            Text(
              tr.isTaglish
                  ? 'Available ang on-device Qwen 2.5 download sa Android app. Gumagana pa rin ang 0ms offline SQLite TindaBot dito.'
                  : 'On-device Qwen 2.5 GGUF inference runs on Android. Instant 0ms offline SQLite TindaBot still works here.',
              style: AppTheme.body(fontSize: 12, color: subTextColor),
            )
          else if (!llm.isDownloaded)
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: llm.isDownloading
                    ? null
                    : () => ref.read(localLlmProvider.notifier).downloadModel(),
                icon: const Icon(Icons.download_rounded, size: 18),
                label: Text(
                  tr.isTaglish
                      ? 'I-download ang Qwen 2.5 0.5B (~400 MB)'
                      : 'Download Qwen 2.5 0.5B (~400 MB)',
                  style: AppTheme.body(fontSize: 13, fontWeight: FontWeight.w600),
                ),
              ),
            )
          else ...[
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr.isTaglish ? 'Gamitin si Qwen 2.5 sa TindaBot' : 'Use Qwen 2.5 in TindaBot',
                        style: AppTheme.body(fontSize: 13, fontWeight: FontWeight.w600),
                      ),
                      Text(
                        tr.isTaglish
                            ? 'Natural Taglish/English replies gamit ang lokal na datos'
                            : 'Natural Taglish/English replies grounded on SQLite data',
                        style: AppTheme.body(fontSize: 11, color: subTextColor),
                      ),
                    ],
                  ),
                ),
                Switch.adaptive(
                  value: llm.isEnabled,
                  activeTrackColor: AppColors.primary,
                  onChanged: (val) => ref.read(localLlmProvider.notifier).setEnabled(val),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.alert,
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: () => ref.read(localLlmProvider.notifier).deleteModel(),
                icon: const Icon(Icons.delete_outline_rounded, size: 16),
                label: Text(
                  tr.isTaglish ? 'Burahin ang Model ($sizeMb)' : 'Delete Model ($sizeMb)',
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
