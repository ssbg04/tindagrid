import 'dart:convert';
import 'package:drift/drift.dart' as drift;
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import '../../core/auth/auth_provider.dart';
import '../../core/auth/security_provider.dart';
import '../../core/constants/api_constants.dart';
import '../../core/constants/app_colors.dart';
import '../../core/database/app_database.dart';
import '../../core/localization/language_provider.dart';
import '../../core/sync/sync_provider.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/frost_surface.dart';
import '../../core/theme/theme_provider.dart';
import '../../core/widgets/tinda_ui.dart';
import '../storefront/storefront_settings_card.dart';
import 'store_profile_provider.dart';


class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  int _selectedTab = 0; // 0: General, 1: Storefront, 2: System

  @override
  Widget build(BuildContext context) {
    final tr = ref.watch(stringsProvider);
    final currentLang = ref.watch(languageProvider);
    final currentTheme = ref.watch(themeModeProvider);
    final profile = ref.watch(storeProfileProvider);
    final authState = ref.watch(authProvider);
    final syncState = ref.watch(syncProvider);
    final isLight = Theme.of(context).brightness == Brightness.light;
    final accentColor = isLight ? AppColors.primary : AppColors.primaryDark;
    final borderColor = isLight ? AppColors.borderLight : AppColors.borderDark;
    final subColor = isLight ? AppColors.textSecondaryLight : AppColors.textSecondaryDark;

    final preferencesCard = _buildPreferencesCard(
      context,
      ref,
      tr: tr,
      currentTheme: currentTheme,
      currentLang: currentLang,
      profile: profile,
      isLight: isLight,
      borderColor: borderColor,
      subColor: subColor,
    );

    final cloudSyncCard = _buildCloudSyncCard(
      context,
      ref,
      tr: tr,
      authState: authState,
      syncState: syncState,
      isLight: isLight,
      borderColor: borderColor,
      subColor: subColor,
    );

    final securityAndSystemCard = _buildSecurityAndSystemCard(
      context,
      ref,
      tr: tr,
      borderColor: borderColor,
      subColor: subColor,
    );

    final isSignedIn = authState.isAuthenticated;
    final effectiveTab = (!isSignedIn && _selectedTab == 1) ? 0 : _selectedTab;

    Widget buildCompactProfileHeader() {
      final userEmail = authState.user?.email ?? '';
      final storeTitle = profile.storeName.trim().isNotEmpty
          ? profile.storeName.trim()
          : (authState.user?.fullName ?? 'TindaGrid Store');
      final initial = storeTitle.isNotEmpty ? storeTitle[0].toUpperCase() : 'T';
      final isSynced = syncState.pendingCount == 0;
      final dotColor = isSynced
          ? (isLight ? AppColors.success : AppColors.successDark)
          : (isLight ? AppColors.warning : AppColors.warningDark);

      return TindaCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: isLight ? AppColors.surfaceMutedLight : AppColors.surfaceMutedDark,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: borderColor, width: 1.0),
              ),
              alignment: Alignment.center,
              child: Text(
                initial,
                style: AppTheme.heading(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: accentColor,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    storeTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.heading(fontSize: 14.5, fontWeight: FontWeight.w700),
                  ),
                  if (userEmail.isNotEmpty)
                    Text(
                      userEmail,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.body(fontSize: 11.5, color: subColor),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: isLight ? AppColors.surfaceMutedLight : AppColors.surfaceMutedDark,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: borderColor, width: 1.0),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    isSynced ? 'Synced' : '${syncState.pendingCount} pending',
                    style: AppTheme.body(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: isSynced ? subColor : dotColor,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    List<Widget> activeSectionWidgets() {
      switch (effectiveTab) {
        case 1:
          return const [
            StorefrontSettingsCard(),
          ];
        case 2:
          return [securityAndSystemCard];
        default:
          return [
            if (isSignedIn) ...[
              buildCompactProfileHeader(),
              const SizedBox(height: 12),
            ],
            preferencesCard,
            const SizedBox(height: 14),
            cloudSyncCard,
          ];
      }
    }

    final categories = [
      (
        id: 0,
        icon: Icons.tune_rounded,
        label: tr.isTaglish ? 'Pangkalahatan' : 'General',
        shortLabel: tr.isTaglish ? 'General' : 'General',
        subtitle: syncState.pendingCount > 0
            ? '${syncState.pendingCount} pending sync'
            : (tr.isTaglish ? 'Tema, Wika at Sync' : 'Theme, Sound & Sync'),
      ),
      if (isSignedIn)
        (
          id: 1,
          icon: Icons.storefront_rounded,
          label: 'Storefront',
          shortLabel: 'Storefront',
          subtitle: tr.isTaglish ? 'Profile at Web Storefront' : 'Store Profile & Web Link',
        ),
      (
        id: 2,
        icon: Icons.shield_outlined,
        label: tr.isTaglish ? 'Seguridad at Backup' : 'Security & Data',
        shortLabel: tr.isTaglish ? 'Seguridad' : 'Security',
        subtitle: tr.isTaglish ? 'PIN, Backup at About' : 'PIN, Backup & About',
      ),
    ];

    return Scaffold(
      appBar: FrostAppBar(
        title: Text(
          tr.settingsTitle,
          style: AppTheme.heading(fontWeight: FontWeight.w700, fontSize: 20),
        ),
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 900;
          if (isWide) {
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1080),
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 248,
                        child: TindaCard(
                          clipBehavior: Clip.antiAlias,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (int i = 0; i < categories.length; i++) ...[
                                if (i > 0)
                                  Divider(height: 1, thickness: 1, color: borderColor),
                                Material(
                                  color: effectiveTab == categories[i].id
                                      ? accentColor.withValues(alpha: 0.10)
                                      : Colors.transparent,
                                  child: InkWell(
                                    onTap: () => setState(() => _selectedTab = categories[i].id),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 12,
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(
                                            categories[i].icon,
                                            size: 19,
                                            color: effectiveTab == categories[i].id
                                                ? accentColor
                                                : subColor,
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  categories[i].label,
                                                  style: AppTheme.heading(
                                                    fontSize: 13.5,
                                                    fontWeight: FontWeight.w700,
                                                    color: effectiveTab == categories[i].id
                                                        ? accentColor
                                                        : null,
                                                  ),
                                                ),
                                                Text(
                                                  categories[i].subtitle,
                                                  style: AppTheme.body(
                                                    fontSize: 11,
                                                    color: subColor,
                                                  ),
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 18),
                      Expanded(
                        child: ListView(
                          children: activeSectionWidgets(),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }

          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                    child: Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: isLight ? AppColors.surfaceMutedLight : AppColors.surfaceMutedDark,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: borderColor, width: 0.8),
                      ),
                      child: Row(
                        children: [
                          for (int i = 0; i < categories.length; i++)
                            Expanded(
                              child: InkWell(
                                borderRadius: BorderRadius.circular(10),
                                onTap: () => setState(() => _selectedTab = categories[i].id),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                                  decoration: BoxDecoration(
                                    color: effectiveTab == categories[i].id
                                        ? (isLight ? AppColors.surfaceLight : AppColors.surfaceDark)
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        categories[i].icon,
                                        size: 14,
                                        color: effectiveTab == categories[i].id
                                            ? accentColor
                                            : subColor,
                                      ),
                                      const SizedBox(width: 5),
                                      Flexible(
                                        child: Text(
                                          categories[i].shortLabel,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppTheme.heading(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                            color: effectiveTab == categories[i].id
                                                ? accentColor
                                                : subColor,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
                      children: activeSectionWidgets(),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildPreferencesCard(
    BuildContext context,
    WidgetRef ref, {
    required AppStrings tr,
    required ThemeMode currentTheme,
    required AppLanguage currentLang,
    required StoreProfile profile,
    required bool isLight,
    required Color borderColor,
    required Color subColor,
  }) {
    final activeBg = isLight ? AppColors.primary : AppColors.primaryDark;
    final activeFg = isLight ? Colors.white : AppColors.backgroundDark;

    Widget modePill({
      required bool active,
      required IconData icon,
      required String label,
      required VoidCallback onTap,
    }) {
      return Expanded(
        child: OutlinedButton(
          style: OutlinedButton.styleFrom(
            backgroundColor: active ? activeBg : Colors.transparent,
            foregroundColor: active
                ? activeFg
                : (isLight ? AppColors.textPrimaryLight : AppColors.textPrimaryDark),
            side: BorderSide(color: active ? activeBg : borderColor),
            padding: const EdgeInsets.symmetric(vertical: 10),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          onPressed: onTap,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 15),
              const SizedBox(width: 5),
              Text(label, style: AppTheme.body(fontWeight: FontWeight.w700, fontSize: 12)),
            ],
          ),
        ),
      );
    }

    Widget langPill({
      required bool active,
      required String label,
      required VoidCallback onTap,
    }) {
      return Expanded(
        child: OutlinedButton(
          style: OutlinedButton.styleFrom(
            backgroundColor: active ? activeBg : Colors.transparent,
            foregroundColor: active
                ? activeFg
                : (isLight ? AppColors.textPrimaryLight : AppColors.textPrimaryDark),
            side: BorderSide(color: active ? activeBg : borderColor),
            padding: const EdgeInsets.symmetric(vertical: 10),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          onPressed: onTap,
          child: Text(label, style: AppTheme.body(fontWeight: FontWeight.w700, fontSize: 12.5)),
        ),
      );
    }

    return TindaCard(
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  isLight ? Icons.tune_rounded : Icons.dark_mode_outlined,
                  color: isLight ? AppColors.primary : AppColors.primaryDark,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Text(
                  tr.isTaglish ? 'Mga Kagustuhan (Preferences)' : 'Preferences',
                  style: AppTheme.heading(fontWeight: FontWeight.w700, fontSize: 15),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(tr.themeSection, style: AppTheme.body(fontSize: 12, fontWeight: FontWeight.w600, color: subColor)),
            const SizedBox(height: 8),
            Row(
              children: [
                modePill(
                  active: currentTheme == ThemeMode.light,
                  icon: Icons.wb_sunny_rounded,
                  label: tr.themeLight,
                  onTap: () => ref.read(themeModeProvider.notifier).setThemeMode(ThemeMode.light),
                ),
                const SizedBox(width: 8),
                modePill(
                  active: currentTheme == ThemeMode.dark,
                  icon: Icons.nightlight_round,
                  label: tr.themeDark,
                  onTap: () => ref.read(themeModeProvider.notifier).setThemeMode(ThemeMode.dark),
                ),
                const SizedBox(width: 8),
                modePill(
                  active: currentTheme == ThemeMode.system,
                  icon: Icons.settings_suggest_rounded,
                  label: tr.themeSystem,
                  onTap: () => ref.read(themeModeProvider.notifier).setThemeMode(ThemeMode.system),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(tr.languageSection, style: AppTheme.body(fontSize: 12, fontWeight: FontWeight.w600, color: subColor)),
            const SizedBox(height: 8),
            Row(
              children: [
                langPill(
                  active: currentLang == AppLanguage.taglish,
                  label: 'Taglish',
                  onTap: () => ref.read(languageProvider.notifier).setLanguage(AppLanguage.taglish),
                ),
                const SizedBox(width: 8),
                langPill(
                  active: currentLang == AppLanguage.english,
                  label: 'English',
                  onTap: () => ref.read(languageProvider.notifier).setLanguage(AppLanguage.english),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Divider(height: 1, thickness: 1, color: borderColor),
            const SizedBox(height: 6),
            Material(
              type: MaterialType.transparency,
              child: Column(
                children: [
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    value: profile.soundEnabled,
                    onChanged: (val) => ref.read(storeProfileProvider.notifier).setSoundEnabled(val),
                    title: Text(
                      tr.isTaglish ? 'Tunog ng POS Scanner (Beep)' : 'POS Scanner Beep Sound',
                      style: AppTheme.body(fontWeight: FontWeight.w600, fontSize: 13),
                    ),
                    subtitle: Text(
                      tr.isTaglish
                          ? 'Tumutunog kapag nag-scan o nag-checkout'
                          : 'Audio beep on barcode scan and checkout',
                      style: AppTheme.body(fontSize: 11, color: subColor),
                    ),
                  ),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    value: profile.hapticsEnabled,
                    onChanged: (val) => ref.read(storeProfileProvider.notifier).setHapticsEnabled(val),
                    title: Text(
                      tr.isTaglish ? 'Vibration Feedback' : 'Haptic Vibration',
                      style: AppTheme.body(fontWeight: FontWeight.w600, fontSize: 13),
                    ),
                    subtitle: Text(
                      tr.isTaglish
                          ? 'Bahagyang vibrate sa bawat scan at bayad'
                          : 'Tactile pulse on scan and transaction confirm',
                      style: AppTheme.body(fontSize: 11, color: subColor),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCloudSyncCard(
    BuildContext context,
    WidgetRef ref, {
    required AppStrings tr,
    required dynamic authState,
    required dynamic syncState,
    required bool isLight,
    required Color borderColor,
    required Color subColor,
  }) {
    final accentColor = isLight ? AppColors.primary : AppColors.primaryDark;
    final warningColor = isLight ? AppColors.warning : AppColors.warningDark;

    return TindaCard(
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Icon(Icons.cloud_sync_rounded, color: accentColor, size: 20),
                    const SizedBox(width: 8),
                    Text(
                      tr.cloudBackupTitle,
                      style: AppTheme.heading(fontWeight: FontWeight.w700, fontSize: 15),
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: syncState.isOnline
                        ? (isLight ? AppColors.primaryLight : AppColors.primaryDark.withValues(alpha: 0.16))
                        : warningColor.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircleAvatar(
                        radius: 4,
                        backgroundColor: syncState.isOnline ? accentColor : warningColor,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        syncState.isOnline
                            ? 'Online'
                            : (tr.isTaglish ? 'Offline (Ligtas)' : 'Offline (Safe)'),
                        style: AppTheme.body(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: syncState.isOnline ? accentColor : warningColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(tr.cloudBackupSubtitle, style: AppTheme.body(fontSize: 12, color: subColor)),
            const SizedBox(height: 12),
            _CloudAccountSection(
              authState: authState,
              isTaglish: tr.isTaglish,
              isLight: isLight,
              borderColor: borderColor,
            ),
            const SizedBox(height: 12),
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
                              ? warningColor.withValues(alpha: 0.16)
                              : (isLight ? AppColors.primaryLight : AppColors.primaryDark.withValues(alpha: 0.16)),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          syncState.pendingCount > 0
                              ? '${syncState.pendingCount} ${tr.isTaglish ? "naghihintay" : "pending"}'
                              : (tr.isTaglish ? '0 (Updated)' : '0 (Up to date)'),
                          style: AppTheme.body(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: syncState.pendingCount > 0 ? warningColor : accentColor,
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
                          style: AppTheme.body(fontSize: 12, color: subColor),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        syncState.lastSyncedAt != null
                            ? '${syncState.lastSyncedAt!.hour.toString().padLeft(2, '0')}:${syncState.lastSyncedAt!.minute.toString().padLeft(2, '0')} (${syncState.lastSyncedAt!.month}/${syncState.lastSyncedAt!.day})'
                            : (tr.isTaglish ? 'Hindi pa' : 'Not yet'),
                        style: AppTheme.body(fontSize: 12, fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size.fromHeight(44),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: syncState.isSyncing
                        ? null
                        : () async {
                            if (!authState.isAuthenticated) {
                              showTindaToast(
                                context,
                                tr.isTaglish
                                    ? 'Mag-sign in muna gamit ang Google o Email para makapag-sync.'
                                    : 'Sign in with Google or Email first to sync with cloud.',
                                type: TindaToastType.warning,
                              );
                              return;
                            }
                            try {
                              final success = await ref.read(syncProvider.notifier).syncNow();
                              if (context.mounted) {
                                showTindaToast(
                                  context,
                                  success
                                      ? (tr.isTaglish
                                          ? 'Matagumpay na nai-sync sa Neon Cloud!'
                                          : 'Successfully synced with Neon Cloud!')
                                      : (tr.isTaglish
                                          ? 'Naka-offline. Ligtas ang benta sa lokal database.'
                                          : 'Offline. Sales safely preserved locally.'),
                                  type: success ? TindaToastType.success : TindaToastType.warning,
                                );
                              }
                            } catch (e) {
                              if (context.mounted) {
                                showTindaToast(
                                  context,
                                  'Sync Error: $e',
                                  type: TindaToastType.error,
                                );
                              }
                            }
                          },
                    icon: syncState.isSyncing
                        ? SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: isLight ? Colors.white : AppColors.backgroundDark,
                            ),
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
                Expanded(
                  flex: 2,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(44),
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
                                  backgroundColor: AppColors.warning,
                                ),
                              );
                              return;
                            }
                            final confirm = await showDialog<bool>(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                title: Row(
                                  children: [
                                    Icon(Icons.settings_backup_restore_rounded, color: accentColor),
                                    const SizedBox(width: 8),
                                    Text(
                                      'Disaster Recovery',
                                      style: AppTheme.heading(fontWeight: FontWeight.w700),
                                    ),
                                  ],
                                ),
                                content: Text(
                                  tr.isTaglish
                                      ? 'I-restore ang buong tindahan mula sa Neon Cloud?\n\nBabawiin ang lahat ng produkto, utang, at mga talaan mula sa backup.'
                                      : 'Restore entire store catalog and ledgers from Neon Cloud?\n\nThis will rehydrate your products, debts, and sales from the cloud backup.',
                                  style: AppTheme.body(fontSize: 13),
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.of(ctx).pop(false),
                                    child: Text(tr.isTaglish ? 'Kanselahin' : 'Cancel'),
                                  ),
                                  ElevatedButton(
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
                                          ? 'Naibalik mula sa cloud: ${counts["products"] ?? 0} paninda, ${counts["debts"] ?? 0} utang!'
                                          : 'Restored: ${counts["products"] ?? 0} products, ${counts["debts"] ?? 0} debts!',
                                    ),
                                    backgroundColor: AppColors.primary,
                                  ),
                                );
                              } catch (e) {
                                scaffold.showSnackBar(
                                  SnackBar(
                                    content: Text('Disaster Recovery Error: $e'),
                                    backgroundColor: AppColors.alert,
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
    );
  }

  Widget _buildSecurityAndSystemCard(
    BuildContext context,
    WidgetRef ref, {
    required AppStrings tr,
    required Color borderColor,
    required Color subColor,
  }) {
    final db = ref.read(databaseProvider);
    final sec = ref.watch(securityProvider);
    final isLight = Theme.of(context).brightness == Brightness.light;
    final accentColor = isLight ? AppColors.primary : AppColors.primaryDark;
    final successColor = isLight ? AppColors.success : AppColors.successDark;

    return TindaCard(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Material(
            color: Colors.transparent,
            child: ListTile(
              dense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              leading: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: isLight ? AppColors.primaryLight : AppColors.surfaceMutedDark,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: borderColor),
                ),
                child: Icon(Icons.lock_outline_rounded, color: accentColor, size: 17),
              ),
              title: Row(
                children: [
                  Flexible(
                    child: Text(
                      tr.securitySection,
                      style: AppTheme.body(fontWeight: FontWeight.w700, fontSize: 14),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (sec.hasPin) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: successColor.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        tr.isTaglish ? 'Aktibo' : 'Active',
                        style: AppTheme.body(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: successColor,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              subtitle: Text(
                sec.hasPin
                    ? (sec.timeoutMinutes > 0
                        ? (tr.isTaglish
                            ? 'Lock sa reopen • Auto-lock ${sec.timeoutMinutes}m'
                            : 'Lock on reopen • Auto-lock ${sec.timeoutMinutes}m')
                        : (tr.isTaglish ? 'Lock sa muling pagbukas' : 'Lock on app reopen'))
                    : (tr.isTaglish
                        ? '4-6 digit Store PIN & Fingerprint'
                        : '4-6 digit Store PIN & Biometrics'),
                style: AppTheme.body(fontSize: 12, color: subColor),
              ),
              trailing: const Icon(Icons.chevron_right_rounded, size: 20),
              onTap: () => _showSecurityModal(context, ref, tr),
            ),
          ),
          Divider(height: 1, thickness: 1, color: borderColor),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr.isTaglish ? 'Lokal na Data at Offline Backup' : 'Local Data & Offline Backup',
                  style: AppTheme.heading(fontWeight: FontWeight.w700, fontSize: 14),
                ),
                const SizedBox(height: 10),
                FutureBuilder<Map<String, int>>(
                  future: _loadLocalStats(db),
                  builder: (context, snap) {
                    final stats = snap.data ?? const {'products': 0, 'sales': 0, 'debts': 0, 'ewallet': 0};
                    Widget pill(String label, int count) => Expanded(
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: borderColor),
                            ),
                            child: Column(
                              children: [
                                Text(
                                  '$count',
                                  style: AppTheme.heading(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                    color: accentColor,
                                  ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                                ),
                                Text(
                                  label,
                                  style: AppTheme.body(fontSize: 10.5, color: subColor),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                        );

                    return Row(
                      children: [
                        pill(tr.isTaglish ? 'Paninda' : 'Products', stats['products'] ?? 0),
                        const SizedBox(width: 6),
                        pill(tr.isTaglish ? 'Benta' : 'Sales', stats['sales'] ?? 0),
                        const SizedBox(width: 6),
                        pill(tr.isTaglish ? 'Utang' : 'Debts', stats['debts'] ?? 0),
                        const SizedBox(width: 6),
                        pill('E-Wallet', stats['ewallet'] ?? 0),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 36),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        side: BorderSide(color: borderColor),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: () => _exportLocalBackupJson(context, ref, tr),
                      icon: const Icon(Icons.download_rounded, size: 15),
                      label: Text(tr.isTaglish ? 'Kopyahin JSON' : 'Copy JSON'),
                    ),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 36),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        side: BorderSide(color: borderColor),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: () => _showImportLocalBackupModal(context, ref, tr),
                      icon: const Icon(Icons.upload_rounded, size: 15),
                      label: Text(tr.isTaglish ? 'I-import JSON' : 'Import JSON'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Divider(height: 1, thickness: 1, color: borderColor),
          Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              leading: Icon(
                Icons.info_outline_rounded,
                size: 20,
                color: Theme.of(context).brightness == Brightness.light
                    ? AppColors.primary
                    : AppColors.primaryDark,
              ),
              title: Text(
                '${tr.aboutTindaGrid} • v1.0.0',
                style: AppTheme.heading(fontWeight: FontWeight.w700, fontSize: 14),
              ),
              subtitle: Text(
                tr.systemStatusSubtitle,
                style: AppTheme.body(fontSize: 11.5, color: subColor),
              ),
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'SQLite Drift (Local) • Hono API (${ApiConstants.defaultBaseUrl}) • Neon PostgreSQL',
                    style: AppTheme.mono(fontSize: 10.5, color: subColor),
                  ),
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 36),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      side: BorderSide(color: borderColor),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: () => _testCloudConnection(context, tr),
                    icon: const Icon(Icons.network_check_rounded, size: 15),
                    label: Text(tr.isTaglish ? 'I-test ang Cloud API' : 'Test Cloud Connection'),
                  ),
                ),
              ],
            ),
          ),
          if (ref.watch(authProvider).isAuthenticated) ...[
            Divider(height: 1, thickness: 1, color: borderColor),
            Material(
              color: Colors.transparent,
              child: ListTile(
                dense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                leading: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: (isLight ? AppColors.alert : AppColors.alertDark).withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    Icons.delete_outline_rounded,
                    color: isLight ? AppColors.alert : AppColors.alertDark,
                    size: 17,
                  ),
                ),
                title: Text(
                  tr.isTaglish ? 'Burahin ang Cloud Account' : 'Delete Account',
                  style: AppTheme.body(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: isLight ? AppColors.alert : AppColors.alertDark,
                  ),
                ),
                subtitle: Text(
                  tr.isTaglish
                      ? 'Permanenteng burahin ang cloud account, storefront at mga larawan'
                      : 'Permanently delete cloud account, storefront & uploaded photos',
                  style: AppTheme.body(fontSize: 11.5, color: subColor),
                ),
                trailing: Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: isLight ? AppColors.alert : AppColors.alertDark,
                ),
                onTap: () => _showDeleteAccountModal(context, ref, tr),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _showDeleteAccountModal(
    BuildContext context,
    WidgetRef ref,
    AppStrings tr,
  ) async {
    final confirmCtrl = TextEditingController();
    bool wipeLocal = false;
    bool isDeleting = false;

    await showTindaAdaptiveModal<void>(
      context,
      maxWidth: 460,
      builder: (ctx, isDialog) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final isLight = Theme.of(ctx).brightness == Brightness.light;
          final subColor = isLight ? AppColors.textSecondaryLight : AppColors.textSecondaryDark;
          final dangerColor = isLight ? AppColors.alert : AppColors.alertDark;
          final canDelete = confirmCtrl.text.trim().toUpperCase() == 'DELETE' && !isDeleting;

          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      tr.isTaglish ? 'Burahin ang Account?' : 'Delete Account?',
                      style: AppTheme.heading(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: dangerColor,
                      ),
                    ),
                  ),
                  if (isDialog)
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.close_rounded, size: 18),
                      onPressed: isDeleting ? null : () => Navigator.pop(ctx),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                tr.isTaglish
                    ? 'Permanenteng mabubura ang iyong cloud account, public storefront page, mga uploaded na larawan, at cloud backup. Hindi na ito maibabalik.'
                    : 'This permanently deletes your cloud account, public storefront page, uploaded R2 photos, and cloud backups. This cannot be undone.',
                style: AppTheme.body(fontSize: 12.5, color: subColor),
              ),
              const SizedBox(height: 12),
              Material(
                type: MaterialType.transparency,
                child: CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: wipeLocal,
                  onChanged: isDeleting
                      ? null
                      : (v) => setModalState(() => wipeLocal = v ?? false),
                  title: Text(
                    tr.isTaglish
                        ? 'Burahin din ang lokal na data sa device na ito'
                        : 'Also wipe local store data on this device',
                    style: AppTheme.body(fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    tr.isTaglish
                        ? 'Kapag hindi naka-check, mananatiling ligtas ang offline SQLite data mo.'
                        : 'Leave unchecked to keep your offline SQLite store data intact.',
                    style: AppTheme.body(fontSize: 11, color: subColor),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: confirmCtrl,
                enabled: !isDeleting,
                onChanged: (_) => setModalState(() {}),
                decoration: InputDecoration(
                  labelText: tr.isTaglish
                      ? 'I-type ang DELETE para kumpirmahin'
                      : 'Type DELETE to confirm',
                  hintText: 'DELETE',
                  isDense: true,
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: isDeleting ? null : () => Navigator.pop(ctx),
                      child: Text(tr.isTaglish ? 'Kanselahin' : 'Cancel'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.alert,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: !canDelete
                          ? null
                          : () async {
                              setModalState(() => isDeleting = true);
                              try {
                                await ref.read(authProvider.notifier).deleteAccount();
                                if (wipeLocal) {
                                  await ref.read(databaseProvider).wipeAllLocalData();
                                  await ref.read(securityProvider.notifier).removePin();
                                }
                                if (ctx.mounted) Navigator.pop(ctx);
                                if (context.mounted) {
                                  showTindaToast(
                                    context,
                                    wipeLocal
                                        ? (tr.isTaglish
                                            ? 'Nabura ang cloud account at lokal na data.'
                                            : 'Cloud account and local data deleted.')
                                        : (tr.isTaglish
                                            ? 'Nabura ang cloud account. Ligtas pa ang lokal data.'
                                            : 'Cloud account deleted. Local offline data kept.'),
                                    type: TindaToastType.info,
                                  );
                                }
                              } catch (e) {
                                setModalState(() => isDeleting = false);
                                if (context.mounted) {
                                  showTindaToast(
                                    context,
                                    'Delete failed: $e',
                                    type: TindaToastType.error,
                                  );
                                }
                              }
                            },
                      child: isDeleting
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Text(tr.isTaglish ? 'Burahin' : 'Delete'),
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  Future<Map<String, int>> _loadLocalStats(AppDatabase db) async {
    final products = await db.watchAllProducts().first;
    final sales = await db.select(db.sales).get();
    final debts = await db.watchAllDebts().first;
    final ewallet = await db.watchGcashTransactions().first;
    return {
      'products': products.length,
      'sales': sales.length,
      'debts': debts.length,
      'ewallet': ewallet.length,
    };
  }

  Future<void> _showImportLocalBackupModal(
    BuildContext context,
    WidgetRef ref,
    AppStrings tr,
  ) async {
    final jsonCtrl = TextEditingController();

    await showTindaAdaptiveModal<void>(
      context,
      builder: (ctx, isDialog) {
        final isLight = Theme.of(ctx).brightness == Brightness.light;
        final subColor = isLight ? AppColors.textSecondaryLight : AppColors.textSecondaryDark;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    tr.isTaglish ? 'I-import ang Local Backup (JSON)' : 'Import Local Backup (JSON)',
                    style: AppTheme.heading(fontSize: 17, fontWeight: FontWeight.w700),
                  ),
                ),
                if (isDialog)
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(ctx),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              tr.isTaglish
                  ? 'I-paste ang JSON mula sa "Copy JSON" para maibalik ang paninda at utang offline.'
                  : 'Paste JSON exported from "Copy JSON" to restore products and debts offline.',
              style: AppTheme.body(fontSize: 12, color: subColor),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: jsonCtrl,
              maxLines: 6,
              decoration: const InputDecoration(
                hintText: '{"exportedAt": "...", "products": [...], "debts": [...]}',
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                OutlinedButton.icon(
                  onPressed: () async {
                    final clip = await Clipboard.getData('text/plain');
                    if (clip?.text != null) {
                      jsonCtrl.text = clip!.text!;
                    }
                  },
                  icon: const Icon(Icons.paste_rounded, size: 16),
                  label: Text(tr.isTaglish ? 'I-paste' : 'Paste'),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () async {
                      final scaffold = ScaffoldMessenger.of(context);
                      try {
                        final raw = jsonDecode(jsonCtrl.text.trim()) as Map<String, dynamic>;
                        final db = ref.read(databaseProvider);
                        int pCount = 0;
                        int dCount = 0;

                        final prodList = (raw['products'] as List?) ?? const [];
                        for (final item in prodList) {
                          if (item is! Map<String, dynamic>) continue;
                          final id = item['id'] as String?;
                          final name = item['name'] as String?;
                          if (id == null || name == null) continue;
                          await db.saveProduct(
                            ProductsCompanion(
                              id: drift.Value(id),
                              barcode: drift.Value(item['barcode'] as String?),
                              name: drift.Value(name),
                              category: drift.Value((item['category'] as String?) ?? 'General'),
                              costPrice: drift.Value(((item['costPrice'] as num?) ?? 0).toDouble()),
                              sellingPrice: drift.Value(((item['sellingPrice'] as num?) ?? 0).toDouble()),
                              currentStock: drift.Value(((item['currentStock'] as num?) ?? 0).toDouble()),
                              unit: drift.Value((item['unit'] as String?) ?? 'piece'),
                              isTingi: drift.Value((item['isTingi'] as bool?) ?? false),
                              isDeleted: const drift.Value(false),
                              updatedAt: drift.Value(DateTime.now()),
                            ),
                          );
                          pCount++;
                        }

                        final debtList = (raw['debts'] as List?) ?? const [];
                        for (final item in debtList) {
                          if (item is! Map<String, dynamic>) continue;
                          final id = item['id'] as String?;
                          final name = item['customerName'] as String?;
                          if (id == null || name == null) continue;
                          await db.into(db.debts).insertOnConflictUpdate(
                                DebtsCompanion(
                                  id: drift.Value(id),
                                  customerName: drift.Value(name),
                                  customerPhone: drift.Value(item['customerPhone'] as String?),
                                  totalAmount: drift.Value(((item['totalAmount'] as num?) ?? 0).toDouble()),
                                  remainingBalance: drift.Value(((item['remainingBalance'] as num?) ?? 0).toDouble()),
                                  status: drift.Value((item['status'] as String?) ?? 'UNPAID'),
                                  notes: drift.Value(item['notes'] as String?),
                                  updatedAt: drift.Value(DateTime.now()),
                                ),
                              );
                          dCount++;
                        }

                        if (ctx.mounted) Navigator.pop(ctx);
                        scaffold.showSnackBar(
                          SnackBar(
                            content: Text(
                              tr.isTaglish
                                  ? 'Na-import: $pCount paninda, $dCount utang!'
                                  : 'Imported $pCount products and $dCount debts!',
                            ),
                            backgroundColor: AppColors.primary,
                          ),
                        );
                      } catch (e) {
                        scaffold.showSnackBar(
                          SnackBar(
                            content: Text('Invalid backup JSON: $e'),
                            backgroundColor: AppColors.alert,
                          ),
                        );
                      }
                    },
                    child: Text(tr.isTaglish ? 'I-import Ngayon' : 'Import Now'),
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  Future<void> _showSecurityModal(BuildContext context, WidgetRef ref, AppStrings tr) async {
    final currentPinCtrl = TextEditingController();
    final pinCtrl = TextEditingController();
    final confirmPinCtrl = TextEditingController();
    final recoveryAnswerCtrl = TextEditingController();

    const recoveryQuestions = <String>[
      'Name of your store?',
      "Mother's maiden name?",
      'Favorite pet name?',
      'City where you were born?',
    ];
    String selectedQuestion =
        ref.read(securityProvider).recoveryQuestion ?? recoveryQuestions.first;

    const timeoutOptions = <(int, String, String)>[
      (0, 'Reopen only', 'Reopen lang'),
      (1, '1 min', '1 min'),
      (5, '5 min', '5 min'),
      (15, '15 min', '15 min'),
      (30, '30 min', '30 min'),
    ];

    Future<bool> confirmRemovePin(BuildContext modalCtx, WidgetRef modalRef) async {
      final sec = modalRef.read(securityProvider);
      final verifyCtrl = TextEditingController();
      String? dialogErr;

      final confirmed = await showDialog<bool>(
        context: modalCtx,
        builder: (dCtx) => StatefulBuilder(
          builder: (dCtx, setDlgState) => AlertDialog(
            title: Text(
              tr.isTaglish ? 'Alisin ang Store PIN?' : 'Remove Store PIN?',
              style: AppTheme.heading(fontWeight: FontWeight.w700, fontSize: 17),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  tr.isTaglish
                      ? 'Ilagay ang kasalukuyang Store PIN o gumamit ng Biometrics upang kumpirmahin.'
                      : 'Enter your current Store PIN or use Biometrics to confirm.',
                  style: AppTheme.body(fontSize: 12),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: verifyCtrl,
                  obscureText: true,
                  maxLength: 6,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: tr.isTaglish ? 'Kasalukuyang PIN' : 'Current PIN',
                    isDense: true,
                  ),
                ),
                if (sec.biometricsAvailable) ...[
                  const SizedBox(height: 6),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final ok = await modalRef
                          .read(securityProvider.notifier)
                          .authenticateForAdminAction(
                            reason: tr.isTaglish
                                ? 'Kumpirmahin ang pag-alis ng Store PIN'
                                : 'Confirm removing Store PIN',
                          );
                      if (ok && dCtx.mounted) {
                        Navigator.pop(dCtx, true);
                      } else {
                        setDlgState(() {
                          dialogErr = tr.isTaglish
                              ? 'Hindi na-verify ang Biometrics.'
                              : 'Biometrics verification canceled.';
                        });
                      }
                    },
                    icon: const Icon(Icons.fingerprint_rounded, size: 17),
                    label: Text(tr.isTaglish ? 'Kumpirmahin gamit Biometrics' : 'Verify with Biometrics'),
                  ),
                ],
                if (dialogErr != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    dialogErr!,
                    style: AppTheme.body(
                      fontSize: 11.5,
                      color: Theme.of(dCtx).brightness == Brightness.light
                          ? AppColors.alert
                          : AppColors.alertDark,
                    ),
                  ),
                ],
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dCtx, false),
                child: Text(tr.isTaglish ? 'Kanselahin' : 'Cancel'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.alert,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 40),
                ),
                onPressed: () async {
                  final ok = await modalRef
                      .read(securityProvider.notifier)
                      .verifyPinOnly(verifyCtrl.text.trim());
                  if (ok) {
                    if (dCtx.mounted) Navigator.pop(dCtx, true);
                  } else {
                    setDlgState(() {
                      dialogErr = tr.isTaglish ? 'Maling PIN.' : 'Incorrect current PIN.';
                    });
                  }
                },
                child: Text(tr.isTaglish ? 'Alisin' : 'Remove'),
              ),
            ],
          ),
        ),
      );
      return confirmed == true;
    }

    await showTindaAdaptiveModal<void>(
      context,
      maxWidth: 480,
      builder: (ctx, isDialog) => StatefulBuilder(
        builder: (ctx, setLocalState) => Consumer(
          builder: (ctx, modalRef, _) {
            final sec = modalRef.watch(securityProvider);
            final isLight = Theme.of(ctx).brightness == Brightness.light;
            final subColor = isLight ? AppColors.textSecondaryLight : AppColors.textSecondaryDark;
            final borderColor = isLight ? AppColors.borderLight : AppColors.borderDark;

            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        tr.securitySection,
                        style: AppTheme.heading(fontSize: 18, fontWeight: FontWeight.w700),
                      ),
                    ),
                    if (isDialog)
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  sec.hasPin
                      ? (tr.isTaglish
                          ? 'Aktibo ang Store PIN. Maglo-lock ang app kapag binuksan muli o walang galaw.'
                          : 'Store PIN is active. App locks automatically on reopen or inactivity.')
                      : (tr.isTaglish
                          ? 'Magtakda ng 4-6 digit Store PIN para protektahan ang TindaGrid.'
                          : 'Set a 4-6 digit Store PIN to lock TindaGrid on reopen and inactivity.'),
                  style: AppTheme.body(fontSize: 12, color: subColor),
                ),
                const SizedBox(height: 12),
                if (sec.hasPin) ...[
                  TextField(
                    controller: currentPinCtrl,
                    obscureText: true,
                    maxLength: 6,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: tr.isTaglish ? 'Kasalukuyang PIN (para palitan)' : 'Current PIN (to change)',
                      prefixIcon: const Icon(Icons.lock_outline_rounded, size: 18),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: pinCtrl,
                        obscureText: true,
                        maxLength: 6,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: sec.hasPin
                              ? (tr.isTaglish ? 'Bagong PIN *' : 'New PIN *')
                              : '4-6 digit PIN *',
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: confirmPinCtrl,
                        obscureText: true,
                        maxLength: 6,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: tr.isTaglish ? 'Ulitin PIN *' : 'Confirm PIN *',
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  tr.isTaglish
                      ? 'Offline Recovery Question (Opsyonal kung makalimutan ang PIN):'
                      : 'Offline Recovery Question (Optional backup if PIN forgotten):',
                  style: AppTheme.body(fontSize: 11, color: subColor, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: borderColor),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: recoveryQuestions.contains(selectedQuestion)
                          ? selectedQuestion
                          : recoveryQuestions.first,
                      isExpanded: true,
                      isDense: true,
                      style: AppTheme.body(
                        fontSize: 12.5,
                        color: isLight ? AppColors.textPrimaryLight : AppColors.textPrimaryDark,
                      ),
                      items: recoveryQuestions
                          .map((q) => DropdownMenuItem(value: q, child: Text(q)))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setLocalState(() => selectedQuestion = v);
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: recoveryAnswerCtrl,
                  decoration: InputDecoration(
                    labelText: sec.recoveryQuestion != null
                        ? (tr.isTaglish ? 'Bagong Sagot (Opsyonal)' : 'New Recovery Answer (Optional)')
                        : (tr.isTaglish ? 'Sagot sa Recovery (Opsyonal)' : 'Recovery Answer (Optional)'),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () async {
                          final pin = pinCtrl.text.trim();
                          final confirm = confirmPinCtrl.text.trim();
                          if (!RegExp(r'^\d{4,6}$').hasMatch(pin)) {
                            showTindaToast(
                              context,
                              tr.isTaglish
                                  ? 'Ang PIN ay dapat 4 hanggang 6 na numero.'
                                  : 'PIN must be 4 to 6 digits.',
                              type: TindaToastType.error,
                            );
                            return;
                          }
                          if (pin != confirm) {
                            showTindaToast(
                              context,
                              tr.isTaglish
                                  ? 'Hindi magkatugma ang PIN at Confirm PIN.'
                                  : 'PIN and Confirm PIN do not match.',
                              type: TindaToastType.error,
                            );
                            return;
                          }
                          if (sec.hasPin) {
                            bool authorized = false;
                            final enteredCurrent = currentPinCtrl.text.trim();
                            if (enteredCurrent.isNotEmpty) {
                              authorized = await modalRef
                                  .read(securityProvider.notifier)
                                  .verifyPinOnly(enteredCurrent);
                            } else if (sec.biometricsAvailable) {
                              authorized = await modalRef
                                  .read(securityProvider.notifier)
                                  .authenticateForAdminAction(
                                    reason: tr.isTaglish
                                        ? 'Kumpirmahin ang pagpapalit ng Store PIN'
                                        : 'Verify identity to change Store PIN',
                                  );
                            }
                            if (!authorized) {
                              if (context.mounted) {
                                showTindaToast(
                                  context,
                                  tr.isTaglish
                                      ? 'Ilagay ang tamang kasalukuyang PIN para magpalit.'
                                      : 'Enter your current PIN (or verify biometrics) to change PIN.',
                                  type: TindaToastType.error,
                                );
                              }
                              return;
                            }
                          }

                          final ans = recoveryAnswerCtrl.text.trim();
                          await modalRef.read(securityProvider.notifier).setPin(
                                pin,
                                recoveryQuestion: ans.isNotEmpty ? selectedQuestion : null,
                                recoveryAnswer: ans.isNotEmpty ? ans : null,
                              );
                          currentPinCtrl.clear();
                          pinCtrl.clear();
                          confirmPinCtrl.clear();
                          recoveryAnswerCtrl.clear();
                          if (context.mounted) {
                            showTindaToast(
                              context,
                              tr.isTaglish ? 'Na-save ang Store PIN!' : 'Store PIN saved!',
                              type: TindaToastType.success,
                            );
                          }
                        },
                        child: Text(tr.isTaglish ? 'I-save ang PIN' : 'Save PIN'),
                      ),
                    ),
                    if (sec.hasPin) ...[
                      const SizedBox(width: 8),
                      OutlinedButton(
                        onPressed: () async {
                          final ok = await confirmRemovePin(ctx, modalRef);
                          if (!ok) return;
                          await modalRef.read(securityProvider.notifier).removePin();
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (context.mounted) {
                            showTindaToast(
                              context,
                              tr.isTaglish ? 'Tinanggal ang Store PIN.' : 'Store PIN removed.',
                              type: TindaToastType.info,
                            );
                          }
                        },
                        child: Text(tr.isTaglish ? 'Alisin' : 'Remove'),
                      ),
                    ],
                  ],
                ),
                if (sec.hasPin) ...[
                  const SizedBox(height: 14),
                  const Divider(height: 1),
                  const SizedBox(height: 12),
                  Text(
                    tr.isTaglish ? 'Auto-Lock Inactivity Timeout:' : 'Auto-Lock Inactivity Timeout:',
                    style: AppTheme.body(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: timeoutOptions.map((opt) {
                      final (mins, enLabel, tlLabel) = opt;
                      final selected = sec.timeoutMinutes == mins;
                      return ChoiceChip(
                        label: Text(tr.isTaglish ? tlLabel : enLabel),
                        selected: selected,
                        visualDensity: VisualDensity.compact,
                        onSelected: (_) =>
                            modalRef.read(securityProvider.notifier).setTimeoutMinutes(mins),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 10),
                  if (sec.biometricsAvailable)
                    Material(
                      type: MaterialType.transparency,
                      child: SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        value: sec.biometricsEnabled,
                        onChanged: (val) async {
                          if (val) {
                            final verified = await modalRef
                                .read(securityProvider.notifier)
                                .authenticateForAdminAction(
                                  reason: tr.isTaglish
                                      ? 'I-verify ang Fingerprint / Face ID upang i-enable'
                                      : 'Verify Fingerprint / Face ID to enable biometric unlock',
                                );
                            if (!verified) {
                              if (context.mounted) {
                                showTindaToast(
                                  context,
                                  tr.isTaglish
                                      ? 'Hindi na-verify ang Biometrics.'
                                      : 'Biometrics verification canceled.',
                                  type: TindaToastType.warning,
                                );
                              }
                              return;
                            }
                          }
                          await modalRef.read(securityProvider.notifier).setBiometricsEnabled(val);
                          if (context.mounted) {
                            showTindaToast(
                              context,
                              val
                                  ? (tr.isTaglish
                                      ? 'Naka-on na ang Biometrics unlock!'
                                      : 'Biometric unlock enabled!')
                                  : (tr.isTaglish
                                      ? 'Naka-off na ang Biometrics unlock.'
                                      : 'Biometric unlock disabled.'),
                              type: val ? TindaToastType.success : TindaToastType.info,
                            );
                          }
                        },
                        title: Text(
                          tr.isTaglish
                              ? 'Buksan gamit ang Fingerprint / Face ID'
                              : 'Unlock with Biometrics',
                          style: AppTheme.body(fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          tr.isTaglish
                              ? 'Gamitin ang biometrics ng device sa lock screen'
                              : 'Use device fingerprint or Face ID on lock screen',
                          style: AppTheme.body(fontSize: 11, color: subColor),
                        ),
                      ),
                    )
                  else
                    Padding(
                      padding: const EdgeInsets.only(top: 4, bottom: 6),
                      child: Text(
                        tr.isTaglish
                            ? 'Walang nakitang biometrics hardware sa device na ito.'
                            : 'Biometrics hardware is not available on this device.',
                        style: AppTheme.body(fontSize: 11.5, color: subColor),
                      ),
                    ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      modalRef.read(securityProvider.notifier).lockNow();
                    },
                    icon: const Icon(Icons.lock_outline_rounded, size: 16),
                    label: Text(tr.isTaglish ? 'I-lock Ngayon' : 'Lock App Now'),
                  ),
                ],
              ],
            );
          },
        ),
      ),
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
            backgroundColor: AppColors.warning,
          ),
        );
      }
    } catch (e) {
      sw.stop();
      scaffold.showSnackBar(
        SnackBar(
          content: Text('Connection failed (${sw.elapsedMilliseconds}ms): $e'),
          backgroundColor: AppColors.alert,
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
          backgroundColor: AppColors.alert,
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
          color: isLight
              ? AppColors.primaryLight.withValues(alpha: 0.22)
              : AppColors.surfaceMutedDark,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isLight
                ? AppColors.primary.withValues(alpha: 0.35)
                : borderColor,
          ),
        ),
        child: Row(
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: isLight ? AppColors.primary : AppColors.primaryDark,
              child: Icon(
                Icons.verified_user_rounded,
                color: isLight ? Colors.white : const Color(0xFF09090B),
                size: 18,
              ),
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
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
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
                            backgroundColor: AppColors.alert,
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
                  : Icon(
                      Icons.g_mobiledata_rounded,
                      size: 24,
                      color: isLight ? AppColors.primary : AppColors.primaryDark,
                    ),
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
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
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
                      backgroundColor: AppColors.alert,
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
