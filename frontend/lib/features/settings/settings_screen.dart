import 'dart:convert';
import 'package:drift/drift.dart' as drift;
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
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
import '../storefront/storefront_provider.dart';
import '../storefront/storefront_settings_card.dart';
import 'store_profile_provider.dart';


class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  int _selectedTab = 0; // 0: General, 1: Storefront, 2: System
  Future<Map<String, int>>? _localStatsFuture;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _localStatsFuture ??= ref.read(databaseProvider).getLocalTableCounts();
      if (ref.read(authProvider).isAuthenticated) {
        ref.read(storefrontProvider.notifier).refreshFromCloud();
      }
    });
  }

  Future<Map<String, int>> _getLocalStatsFuture(AppDatabase db) {
    return _localStatsFuture ??= db.getLocalTableCounts();
  }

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
      profile: profile,
      authState: authState,
      syncState: syncState,
      isLight: isLight,
      borderColor: borderColor,
      subColor: subColor,
    );

    final securityAndSystemWidgets = _buildSecurityAndSystemSections(
      context,
      ref,
      tr: tr,
      borderColor: borderColor,
      subColor: subColor,
    );

    final isSignedIn = authState.isAuthenticated;
    final effectiveTab = (!isSignedIn && _selectedTab == 1) ? 0 : _selectedTab;

    List<Widget> activeSectionWidgets() {
      switch (effectiveTab) {
        case 1:
          return const [
            StorefrontSettingsCard(),
          ];
        case 2:
          return securityAndSystemWidgets;
        default:
          return [
            TindaSectionHeader(
              title: tr.isTaglish ? 'ACCOUNT AT CLOUD SYNC' : 'ACCOUNT & CLOUD SYNC',
            ),
            cloudSyncCard,
            const SizedBox(height: 16),
            ...preferencesCard,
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
                        child: TindaDirectionalSwitch(
                          index: effectiveTab,
                          child: ListView(
                            key: ValueKey<int>(effectiveTab),
                            children: activeSectionWidgets(),
                          ),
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
                    child: TindaLiquidSegmentedBar(
                      selectedIndex: categories
                          .indexWhere((c) => c.id == effectiveTab)
                          .clamp(0, categories.length - 1),
                      onSelected: (idx) => setState(() => _selectedTab = categories[idx].id),
                      items: [
                        for (final c in categories)
                          TindaSegmentItem(icon: c.icon, label: c.shortLabel),
                      ],
                    ),
                  ),
                  Expanded(
                    child: TindaDirectionalSwitch(
                      index: effectiveTab,
                      child: ListView(
                        key: ValueKey<int>(effectiveTab),
                        padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
                        children: activeSectionWidgets(),
                      ),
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

  List<Widget> _buildPreferencesCard(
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
    final textPrimary = isLight ? AppColors.textPrimaryLight : AppColors.textPrimaryDark;
    final themeIndex = currentTheme == ThemeMode.light
        ? 0
        : (currentTheme == ThemeMode.dark ? 1 : 2);
    final langIndex = currentLang == AppLanguage.taglish ? 0 : 1;

    return [
      TindaSectionHeader(
        title: tr.isTaglish ? 'ANYO AT WIKA' : 'APPEARANCE & LANGUAGE',
      ),
      TindaCard(
        clipBehavior: Clip.antiAlias,
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr.themeSection,
              style: AppTheme.body(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            TindaLiquidSegmentedBar(
              selectedIndex: themeIndex,
              onSelected: (i) {
                final mode = i == 0
                    ? ThemeMode.light
                    : (i == 1 ? ThemeMode.dark : ThemeMode.system);
                ref.read(themeModeProvider.notifier).setThemeMode(mode);
              },
              items: [
                TindaSegmentItem(icon: Icons.wb_sunny_rounded, label: tr.themeLight),
                TindaSegmentItem(icon: Icons.nightlight_round, label: tr.themeDark),
                TindaSegmentItem(icon: Icons.settings_suggest_rounded, label: tr.themeSystem),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              tr.languageSection,
              style: AppTheme.body(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            TindaLiquidSegmentedBar(
              selectedIndex: langIndex,
              onSelected: (i) {
                ref.read(languageProvider.notifier).setLanguage(
                      i == 0 ? AppLanguage.taglish : AppLanguage.english,
                    );
              },
              items: const [
                TindaSegmentItem(label: 'Taglish'),
                TindaSegmentItem(label: 'English'),
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: 16),
      TindaSectionHeader(
        title: tr.isTaglish ? 'POS FEEDBACK' : 'POS FEEDBACK',
      ),
      TindaCard(
        clipBehavior: Clip.antiAlias,
        child: Material(
          type: MaterialType.transparency,
          child: Column(
            children: [
              SwitchListTile.adaptive(
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                value: profile.soundEnabled,
                onChanged: (val) => ref.read(storeProfileProvider.notifier).setSoundEnabled(val),
                title: Text(
                  tr.isTaglish ? 'Tunog ng POS Scanner (Beep)' : 'POS Scanner Beep Sound',
                  style: AppTheme.body(
                    fontWeight: FontWeight.w600,
                    fontSize: 13.5,
                    color: textPrimary,
                  ),
                ),
                subtitle: Text(
                  tr.isTaglish
                      ? 'Tumutunog kapag nag-scan o nag-checkout'
                      : 'Audio beep on barcode scan and checkout',
                  style: AppTheme.body(fontSize: 11.5, color: subColor),
                ),
              ),
              Divider(height: 1, thickness: 1, color: borderColor),
              SwitchListTile.adaptive(
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                value: profile.hapticsEnabled,
                onChanged: (val) => ref.read(storeProfileProvider.notifier).setHapticsEnabled(val),
                title: Text(
                  tr.isTaglish ? 'Vibration Feedback' : 'Haptic Vibration',
                  style: AppTheme.body(
                    fontWeight: FontWeight.w600,
                    fontSize: 13.5,
                    color: textPrimary,
                  ),
                ),
                subtitle: Text(
                  tr.isTaglish
                      ? 'Bahagyang vibrate sa bawat scan at bayad'
                      : 'Tactile pulse on scan and transaction confirm',
                  style: AppTheme.body(fontSize: 11.5, color: subColor),
                ),
              ),
            ],
          ),
        ),
      ),
    ];
  }

  Widget _buildCloudSyncCard(
    BuildContext context,
    WidgetRef ref, {
    required AppStrings tr,
    required StoreProfile profile,
    required dynamic authState,
    required dynamic syncState,
    required bool isLight,
    required Color borderColor,
    required Color subColor,
  }) {
    final accentColor = isLight ? AppColors.primary : AppColors.primaryDark;
    final warningColor = isLight ? AppColors.warning : AppColors.warningDark;
    final successColor = isLight ? AppColors.success : AppColors.successDark;
    final textPrimary = isLight ? AppColors.textPrimaryLight : AppColors.textPrimaryDark;
    final isAuthenticated = authState.isAuthenticated == true && authState.user != null;
    final storeTitle = profile.storeName.trim().isNotEmpty
        ? profile.storeName.trim()
        : (isAuthenticated ? (authState.user.fullName as String) : 'TindaGrid Store');
    final initial = storeTitle.isNotEmpty ? storeTitle[0].toUpperCase() : 'T';

    return TindaCard(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(14),
            child: isAuthenticated
                ? Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: isLight
                              ? AppColors.surfaceMutedLight
                              : AppColors.surfaceMutedDark,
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
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    storeTitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTheme.heading(
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w700,
                                      color: textPrimary,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Container(
                                  width: 7,
                                  height: 7,
                                  decoration: BoxDecoration(
                                    color: syncState.isOnline ? successColor : warningColor,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ],
                            ),
                            Text(
                              authState.user.displayContact as String,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTheme.body(fontSize: 11.5, color: subColor),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      TextButton(
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        ),
                        onPressed: () async {
                          await ref.read(authProvider.notifier).logout();
                          if (context.mounted) {
                            showTindaToast(
                              context,
                              tr.isTaglish
                                  ? 'Naka-sign out na sa cloud account.'
                                  : 'Signed out of cloud account.',
                              type: TindaToastType.info,
                            );
                          }
                        },
                        child: Text(
                          'Sign out',
                          style: AppTheme.body(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: subColor,
                          ),
                        ),
                      ),
                    ],
                  )
                : _CloudAccountSection(
                    authState: authState,
                    isTaglish: tr.isTaglish,
                    isLight: isLight,
                    borderColor: borderColor,
                  ),
          ),
          Divider(height: 1, thickness: 1, color: borderColor),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      tr.isTaglish ? 'Naka-queue na Benta' : 'Pending Changes',
                      style: AppTheme.body(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: textPrimary,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: syncState.pendingCount > 0
                            ? warningColor.withValues(alpha: 0.14)
                            : successColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        syncState.pendingCount > 0
                            ? '${syncState.pendingCount} ${tr.isTaglish ? "naghihintay" : "pending"}'
                            : (tr.isTaglish ? 'Synced' : 'Up to date'),
                        style: AppTheme.body(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: syncState.pendingCount > 0 ? warningColor : successColor,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      tr.isTaglish ? 'Huling Cloud Sync' : 'Last Cloud Sync',
                      style: AppTheme.body(fontSize: 12, color: subColor),
                    ),
                    Text(
                      syncState.lastSyncedAt != null
                          ? '${syncState.lastSyncedAt!.hour.toString().padLeft(2, '0')}:${syncState.lastSyncedAt!.minute.toString().padLeft(2, '0')} (${syncState.lastSyncedAt!.month}/${syncState.lastSyncedAt!.day})'
                          : (tr.isTaglish ? 'Hindi pa' : 'Not yet'),
                      style: AppTheme.body(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: textPrimary,
                      ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Divider(height: 1, thickness: 1, color: borderColor),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  flex: 3,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size.fromHeight(40),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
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
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: isLight ? Colors.white : AppColors.backgroundDark,
                            ),
                          )
                        : const Icon(Icons.sync_rounded, size: 17),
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
                      minimumSize: const Size.fromHeight(40),
                      side: BorderSide(color: borderColor),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: syncState.isRestoring
                        ? null
                        : () async {
                            if (!authState.isAuthenticated) {
                              showTindaToast(
                                context,
                                tr.isTaglish
                                    ? 'Mag-sign in muna bago mag-restore mula sa cloud.'
                                    : 'Sign in first to restore data from cloud.',
                                type: TindaToastType.warning,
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
                              try {
                                final counts = await ref.read(syncProvider.notifier).restoreFromCloud();
                                if (context.mounted) {
                                  showTindaToast(
                                    context,
                                    tr.isTaglish
                                        ? 'Naibalik mula sa cloud: ${counts["products"] ?? 0} paninda, ${counts["debts"] ?? 0} utang!'
                                        : 'Restored: ${counts["products"] ?? 0} products, ${counts["debts"] ?? 0} debts!',
                                    type: TindaToastType.success,
                                  );
                                }
                              } catch (e) {
                                if (context.mounted) {
                                  showTindaToast(
                                    context,
                                    'Disaster Recovery Error: $e',
                                    type: TindaToastType.error,
                                  );
                                }
                              }
                            }
                          },
                    icon: syncState.isRestoring
                        ? const SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.settings_backup_restore_rounded, size: 16),
                    label: Text(
                      tr.isTaglish ? 'I-restore' : 'Restore',
                      style: AppTheme.heading(fontSize: 12.5, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildSecurityAndSystemSections(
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
    final textPrimary = isLight ? AppColors.textPrimaryLight : AppColors.textPrimaryDark;
    final dangerColor = isLight ? AppColors.alert : AppColors.alertDark;

    return [
      TindaSectionHeader(
        title: tr.isTaglish ? 'APP LOCK' : 'APP LOCK',
      ),
      TindaCard(
        clipBehavior: Clip.antiAlias,
        child: Material(
          color: Colors.transparent,
          child: ListTile(
            dense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            leading: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: isLight ? AppColors.surfaceMutedLight : AppColors.surfaceMutedDark,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: borderColor),
              ),
              child: Icon(Icons.lock_outline_rounded, color: accentColor, size: 17),
            ),
            title: Row(
              children: [
                Flexible(
                  child: Text(
                    tr.securitySection,
                    style: AppTheme.body(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      color: textPrimary,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (sec.hasPin) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: successColor.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(8),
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
      ),
      const SizedBox(height: 16),
      TindaSectionHeader(
        title: tr.isTaglish ? 'LOKAL NA DATA AT BACKUP' : 'LOCAL DATA & BACKUP',
      ),
      TindaCard(
        clipBehavior: Clip.antiAlias,
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FutureBuilder<Map<String, int>>(
              future: _getLocalStatsFuture(db),
              builder: (context, snap) {
                final stats = snap.data ?? const {'products': 0, 'sales': 0, 'debts': 0, 'ewallet': 0};
                Widget pill(String label, int count) => Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: borderColor),
                        ),
                        child: Column(
                          children: [
                            Text(
                              '$count',
                              style: AppTheme.heading(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: textPrimary,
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
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 38),
                      side: BorderSide(color: borderColor),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: () => _exportLocalBackupJson(context, ref, tr),
                    icon: const Icon(Icons.download_rounded, size: 15),
                    label: Text(tr.isTaglish ? 'Kopyahin JSON' : 'Copy JSON'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 38),
                      side: BorderSide(color: borderColor),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: () => _showImportLocalBackupModal(context, ref, tr),
                    icon: const Icon(Icons.upload_rounded, size: 15),
                    label: Text(tr.isTaglish ? 'I-import JSON' : 'Import JSON'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: 16),
      TindaSectionHeader(
        title: tr.isTaglish ? 'PRIVACY AT PAHINTULOT' : 'PRIVACY & CONSENT',
      ),
      TindaCard(
        clipBehavior: Clip.antiAlias,
        child: Material(
          color: Colors.transparent,
          child: Column(
            children: [
              SwitchListTile.adaptive(
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                value: ref.watch(storeProfileProvider).shareAnonymousCatalog,
                onChanged: (val) =>
                    ref.read(storeProfileProvider.notifier).setShareAnonymousCatalog(val),
                title: Text(
                  tr.isTaglish
                      ? 'Ibahagi ang Anonymous na Presyo at Paninda'
                      : 'Share Anonymous Product & Price Data',
                  style: AppTheme.body(
                    fontWeight: FontWeight.w600,
                    fontSize: 13.5,
                    color: textPrimary,
                  ),
                ),
                subtitle: Text(
                  tr.isTaglish
                      ? 'Opsyonal: nakakatulong sa shared barcode catalog. Walang pangalan, numero, o utang na ibinabahagi.'
                      : 'Optional: helps improve shared barcode catalog. No names, phones, or customer debts shared.',
                  style: AppTheme.body(fontSize: 11.5, color: subColor),
                ),
              ),
              Divider(height: 1, thickness: 1, color: borderColor),
              ListTile(
                dense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                leading: Icon(Icons.privacy_tip_outlined, size: 19, color: accentColor),
                title: Text(
                  tr.isTaglish ? 'Privacy Policy (RA 10173)' : 'Privacy Policy',
                  style: AppTheme.body(
                    fontWeight: FontWeight.w600,
                    fontSize: 13.5,
                    color: textPrimary,
                  ),
                ),
                subtitle: Text(
                  'tindagrid.us.ci/privacy',
                  style: AppTheme.body(fontSize: 11.5, color: subColor),
                ),
                trailing: const Icon(Icons.open_in_new_rounded, size: 17),
                onTap: () => launchUrl(
                  Uri.parse('https://tindagrid.us.ci/privacy'),
                  mode: LaunchMode.inAppBrowserView,
                ),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 16),
      TindaSectionHeader(
        title: tr.isTaglish ? 'TUNGKOL SA APP' : 'ABOUT',
      ),
      TindaCard(
        clipBehavior: Clip.antiAlias,
        child: Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
            childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
            leading: Icon(Icons.info_outline_rounded, size: 20, color: accentColor),
            title: Text(
              '${tr.aboutTindaGrid} • v1.0.0',
              style: AppTheme.heading(
                fontWeight: FontWeight.w700,
                fontSize: 14,
                color: textPrimary,
              ),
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
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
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
      ),
      if (ref.watch(authProvider).isAuthenticated) ...[
        const SizedBox(height: 16),
        TindaSectionHeader(
          title: tr.isTaglish ? 'DELIKADONG AKSYON' : 'DANGER ZONE',
        ),
        Container(
          decoration: BoxDecoration(
            color: isLight ? AppColors.surfaceLight : AppColors.surfaceDark,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: dangerColor.withValues(alpha: 0.45), width: 1.0),
          ),
          clipBehavior: Clip.antiAlias,
          child: Material(
            color: Colors.transparent,
            child: ListTile(
              dense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              leading: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: dangerColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.delete_outline_rounded, color: dangerColor, size: 17),
              ),
              title: Text(
                tr.isTaglish ? 'Burahin ang Cloud Account' : 'Delete Account',
                style: AppTheme.body(
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                  color: dangerColor,
                ),
              ),
              subtitle: Text(
                tr.isTaglish
                    ? 'Permanenteng burahin ang cloud account, storefront at mga larawan'
                    : 'Permanently delete cloud account, storefront & uploaded photos',
                style: AppTheme.body(fontSize: 11.5, color: subColor),
              ),
              trailing: Icon(Icons.chevron_right_rounded, size: 20, color: dangerColor),
              onTap: () => _showDeleteAccountModal(context, ref, tr),
            ),
          ),
        ),
      ],
    ];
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

  Widget _buildStepperHeader({
    required int currentStep,
    required List<String> labels,
    required bool isLight,
    required Color borderColor,
    required Color subColor,
  }) {
    final accentColor = isLight ? AppColors.primary : AppColors.primaryDark;
    final activeFg = isLight ? Colors.white : const Color(0xFF09090B);
    final mutedBg = isLight ? AppColors.surfaceMutedLight : AppColors.surfaceMutedDark;

    return Row(
      children: [
        for (int i = 0; i < labels.length; i++) ...[
          if (i > 0)
            Expanded(
              child: Container(
                height: 2,
                margin: const EdgeInsets.symmetric(horizontal: 6),
                color: i <= currentStep ? accentColor : borderColor,
              ),
            ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 22,
                height: 22,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: i <= currentStep ? accentColor : mutedBg,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: i <= currentStep ? accentColor : borderColor,
                  ),
                ),
                child: i < currentStep
                    ? Icon(Icons.check_rounded, size: 13, color: activeFg)
                    : Text(
                        '${i + 1}',
                        style: AppTheme.body(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: i == currentStep ? activeFg : subColor,
                        ),
                      ),
              ),
              const SizedBox(width: 5),
              Text(
                labels[i],
                style: AppTheme.body(
                  fontSize: 11,
                  fontWeight: i == currentStep ? FontWeight.w700 : FontWeight.w500,
                  color: i <= currentStep
                      ? (isLight ? AppColors.textPrimaryLight : AppColors.textPrimaryDark)
                      : subColor,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Future<void> _promptEnableBiometricsAfterPinSetup(
    BuildContext context,
    WidgetRef ref,
    AppStrings tr,
  ) async {
    final sec = ref.read(securityProvider);
    if (!sec.biometricsAvailable) return;
    await ref.read(securityProvider.notifier).setBiometricsEnabled(false);
    if (!context.mounted) return;

    final wantBio = await showDialog<bool>(
      context: context,
      builder: (dCtx) {
        final isLight = Theme.of(dCtx).brightness == Brightness.light;
        final accent = isLight ? AppColors.primary : AppColors.primaryDark;
        final textPrimary = isLight ? AppColors.textPrimaryLight : AppColors.textPrimaryDark;
        final subColor = isLight ? AppColors.textSecondaryLight : AppColors.textSecondaryDark;
        return AlertDialog(
          title: Row(
            children: [
              Icon(Icons.fingerprint_rounded, color: accent, size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  tr.isTaglish ? 'Gamitin ang Biometrics?' : 'Enable Biometric Unlock?',
                  style: AppTheme.heading(
                    fontWeight: FontWeight.w700,
                    fontSize: 16.5,
                    color: textPrimary,
                  ),
                ),
              ),
            ],
          ),
          content: Text(
            tr.isTaglish
                ? 'Gusto mo bang gamitin ang fingerprint o Face ID para mas mabilis mabuksan ang TindaGrid?'
                : 'Use your device fingerprint or Face ID to unlock TindaGrid faster?',
            style: AppTheme.body(fontSize: 13, color: subColor),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dCtx, false),
              child: Text(tr.isTaglish ? 'Hindi Muna' : 'Not Now'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(dCtx, true),
              child: Text(tr.isTaglish ? 'I-enable' : 'Enable'),
            ),
          ],
        );
      },
    );

    if (wantBio == true && context.mounted) {
      final verified = await ref
          .read(securityProvider.notifier)
          .authenticateForAdminAction(
            reason: tr.isTaglish
                ? 'I-verify ang Fingerprint / Face ID upang i-enable'
                : 'Verify Fingerprint / Face ID to enable biometric unlock',
          );
      if (verified) {
        await ref.read(securityProvider.notifier).setBiometricsEnabled(true);
        if (context.mounted) {
          showTindaToast(
            context,
            tr.isTaglish ? 'Naka-on na ang Biometrics unlock!' : 'Biometric unlock enabled!',
            type: TindaToastType.success,
          );
        }
      } else if (context.mounted) {
        showTindaToast(
          context,
          tr.isTaglish ? 'Hindi na-verify ang Biometrics.' : 'Biometrics verification canceled.',
          type: TindaToastType.warning,
        );
      }
    }
  }

  Future<void> _showChangePinStepperModal(
    BuildContext context,
    WidgetRef ref,
    AppStrings tr,
  ) async {
    final currentCtrl = TextEditingController();
    final newPinCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    int step = 0; // 0: Current PIN, 1: New PIN, 2: Confirm PIN
    String? errText;

    await showTindaAdaptiveModal<void>(
      context,
      maxWidth: 460,
      builder: (ctx, isDialog) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final sec = ref.read(securityProvider);
          final isLight = Theme.of(ctx).brightness == Brightness.light;
          final borderColor = isLight ? AppColors.borderLight : AppColors.borderDark;
          final subColor = isLight ? AppColors.textSecondaryLight : AppColors.textSecondaryDark;
          final textPrimary = isLight ? AppColors.textPrimaryLight : AppColors.textPrimaryDark;
          final dangerColor = isLight ? AppColors.alert : AppColors.alertDark;

          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      tr.isTaglish ? 'Palitan ang Store PIN' : 'Change Store PIN',
                      style: AppTheme.heading(
                        fontSize: 17.5,
                        fontWeight: FontWeight.w700,
                        color: textPrimary,
                      ),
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
              const SizedBox(height: 12),
              _buildStepperHeader(
                currentStep: step,
                labels: [
                  tr.isTaglish ? 'Current' : 'Verify',
                  tr.isTaglish ? 'Bago' : 'New PIN',
                  tr.isTaglish ? 'Ulitin' : 'Confirm',
                ],
                isLight: isLight,
                borderColor: borderColor,
                subColor: subColor,
              ),
              const SizedBox(height: 16),
              TindaDirectionalSwitch(
                index: step,
                child: KeyedSubtree(
                  key: ValueKey<int>(step),
                  child: step == 0
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              tr.isTaglish
                                  ? 'Ilagay ang kasalukuyang Store PIN para magpatuloy.'
                                  : 'Enter your current Store PIN to continue.',
                              style: AppTheme.body(fontSize: 12, color: subColor),
                            ),
                            const SizedBox(height: 10),
                            TextField(
                              controller: currentCtrl,
                              autofocus: true,
                              obscureText: true,
                              maxLength: 6,
                              keyboardType: TextInputType.number,
                              onChanged: (_) => setModalState(() => errText = null),
                              decoration: InputDecoration(
                                labelText: tr.isTaglish ? 'Kasalukuyang PIN' : 'Current PIN',
                                prefixIcon: const Icon(Icons.lock_outline_rounded, size: 18),
                                counterText: '',
                                isDense: true,
                              ),
                            ),
                            if (sec.biometricsAvailable) ...[
                              const SizedBox(height: 10),
                              OutlinedButton.icon(
                                onPressed: () async {
                                  final ok = await ref
                                      .read(securityProvider.notifier)
                                      .authenticateForAdminAction(
                                        reason: tr.isTaglish
                                            ? 'Kumpirmahin ang pagpapalit ng Store PIN'
                                            : 'Verify identity to change Store PIN',
                                      );
                                  if (ok) {
                                    setModalState(() {
                                      errText = null;
                                      step = 1;
                                    });
                                  } else {
                                    setModalState(() {
                                      errText = tr.isTaglish
                                          ? 'Hindi na-verify ang Biometrics.'
                                          : 'Biometrics verification canceled.';
                                    });
                                  }
                                },
                                icon: const Icon(Icons.fingerprint_rounded, size: 17),
                                label: Text(
                                  tr.isTaglish
                                      ? 'I-verify gamit Biometrics'
                                      : 'Verify with Biometrics',
                                ),
                              ),
                            ],
                          ],
                        )
                      : step == 1
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  tr.isTaglish
                                      ? 'Maglagay ng bagong 4 hanggang 6 digit na PIN.'
                                      : 'Enter a new 4 to 6 digit Store PIN.',
                                  style: AppTheme.body(fontSize: 12, color: subColor),
                                ),
                                const SizedBox(height: 10),
                                TextField(
                                  controller: newPinCtrl,
                                  autofocus: true,
                                  obscureText: true,
                                  maxLength: 6,
                                  keyboardType: TextInputType.number,
                                  onChanged: (_) => setModalState(() => errText = null),
                                  decoration: InputDecoration(
                                    labelText: tr.isTaglish ? 'Bagong PIN (4-6 digits)' : 'New PIN (4-6 digits)',
                                    prefixIcon: const Icon(Icons.pin_outlined, size: 18),
                                    counterText: '',
                                    isDense: true,
                                  ),
                                ),
                              ],
                            )
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  tr.isTaglish
                                      ? 'Ulitin ang bagong PIN para kumpirmahin.'
                                      : 'Re-enter your new PIN to confirm.',
                                  style: AppTheme.body(fontSize: 12, color: subColor),
                                ),
                                const SizedBox(height: 10),
                                TextField(
                                  controller: confirmCtrl,
                                  autofocus: true,
                                  obscureText: true,
                                  maxLength: 6,
                                  keyboardType: TextInputType.number,
                                  onChanged: (_) => setModalState(() => errText = null),
                                  decoration: InputDecoration(
                                    labelText: tr.isTaglish ? 'Ulitin ang Bagong PIN' : 'Confirm New PIN',
                                    prefixIcon: const Icon(Icons.check_circle_outline_rounded, size: 18),
                                    counterText: '',
                                    isDense: true,
                                  ),
                                ),
                              ],
                            ),
                ),
              ),
              if (errText != null) ...[
                const SizedBox(height: 8),
                Text(
                  errText!,
                  style: AppTheme.body(fontSize: 11.5, color: dangerColor, fontWeight: FontWeight.w600),
                ),
              ],
              const SizedBox(height: 14),
              Row(
                children: [
                  if (step > 0) ...[
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => setModalState(() {
                          errText = null;
                          step--;
                        }),
                        child: Text(tr.isTaglish ? 'Bumalik' : 'Back'),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    flex: 2,
                    child: ElevatedButton(
                      onPressed: () async {
                        if (step == 0) {
                          final ok = await ref
                              .read(securityProvider.notifier)
                              .verifyPinOnly(currentCtrl.text.trim());
                          if (!ok) {
                            setModalState(() {
                              errText = tr.isTaglish ? 'Maling PIN.' : 'Incorrect current PIN.';
                            });
                            return;
                          }
                          setModalState(() {
                            errText = null;
                            step = 1;
                          });
                        } else if (step == 1) {
                          final pin = newPinCtrl.text.trim();
                          if (!RegExp(r'^\d{4,6}$').hasMatch(pin)) {
                            setModalState(() {
                              errText = tr.isTaglish
                                  ? 'Ang PIN ay dapat 4 hanggang 6 na numero.'
                                  : 'PIN must be 4 to 6 digits.';
                            });
                            return;
                          }
                          setModalState(() {
                            errText = null;
                            step = 2;
                          });
                        } else {
                          final pin = newPinCtrl.text.trim();
                          if (pin != confirmCtrl.text.trim()) {
                            setModalState(() {
                              errText = tr.isTaglish
                                  ? 'Hindi magkatugma ang PIN.'
                                  : 'PINs do not match.';
                            });
                            return;
                          }
                          await ref.read(securityProvider.notifier).setPin(pin);
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (context.mounted) {
                            showTindaToast(
                              context,
                              tr.isTaglish ? 'Napalitan na ang Store PIN!' : 'Store PIN updated!',
                              type: TindaToastType.success,
                            );
                          }
                        }
                      },
                      child: Text(
                        step < 2
                            ? (tr.isTaglish ? 'Susunod' : 'Next')
                            : (tr.isTaglish ? 'I-save ang PIN' : 'Save New PIN'),
                      ),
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

  Future<void> _showRecoveryQuestionStepperModal(
    BuildContext context,
    WidgetRef ref,
    AppStrings tr,
  ) async {
    const recoveryQuestions = <String>[
      'Name of your store?',
      "Mother's maiden name?",
      'Favorite pet name?',
      'City where you were born?',
    ];
    final currentCtrl = TextEditingController();
    final answerCtrl = TextEditingController();
    String selectedQuestion =
        ref.read(securityProvider).recoveryQuestion ?? recoveryQuestions.first;
    int step = 0; // 0: Verify PIN, 1: Set Recovery Question & Answer
    String? errText;

    await showTindaAdaptiveModal<void>(
      context,
      maxWidth: 460,
      builder: (ctx, isDialog) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final sec = ref.read(securityProvider);
          final isLight = Theme.of(ctx).brightness == Brightness.light;
          final borderColor = isLight ? AppColors.borderLight : AppColors.borderDark;
          final subColor = isLight ? AppColors.textSecondaryLight : AppColors.textSecondaryDark;
          final textPrimary = isLight ? AppColors.textPrimaryLight : AppColors.textPrimaryDark;
          final dangerColor = isLight ? AppColors.alert : AppColors.alertDark;

          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      tr.isTaglish ? 'Offline Recovery Question' : 'Offline Recovery Question',
                      style: AppTheme.heading(
                        fontSize: 17.5,
                        fontWeight: FontWeight.w700,
                        color: textPrimary,
                      ),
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
              const SizedBox(height: 12),
              _buildStepperHeader(
                currentStep: step,
                labels: [
                  tr.isTaglish ? 'I-verify' : 'Verify PIN',
                  tr.isTaglish ? 'Tanong at Sagot' : 'Recovery Setup',
                ],
                isLight: isLight,
                borderColor: borderColor,
                subColor: subColor,
              ),
              const SizedBox(height: 16),
              TindaDirectionalSwitch(
                index: step,
                child: KeyedSubtree(
                  key: ValueKey<int>(step),
                  child: step == 0
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              tr.isTaglish
                                  ? 'I-verify muna ang kasalukuyang Store PIN.'
                                  : 'Verify your current Store PIN first.',
                              style: AppTheme.body(fontSize: 12, color: subColor),
                            ),
                            const SizedBox(height: 10),
                            TextField(
                              controller: currentCtrl,
                              autofocus: true,
                              obscureText: true,
                              maxLength: 6,
                              keyboardType: TextInputType.number,
                              onChanged: (_) => setModalState(() => errText = null),
                              decoration: InputDecoration(
                                labelText: tr.isTaglish ? 'Kasalukuyang PIN' : 'Current PIN',
                                prefixIcon: const Icon(Icons.lock_outline_rounded, size: 18),
                                counterText: '',
                                isDense: true,
                              ),
                            ),
                            if (sec.biometricsAvailable) ...[
                              const SizedBox(height: 10),
                              OutlinedButton.icon(
                                onPressed: () async {
                                  final ok = await ref
                                      .read(securityProvider.notifier)
                                      .authenticateForAdminAction(
                                        reason: tr.isTaglish
                                            ? 'I-verify upang baguhin ang recovery question'
                                            : 'Verify identity to update recovery question',
                                      );
                                  if (ok) {
                                    setModalState(() {
                                      errText = null;
                                      step = 1;
                                    });
                                  } else {
                                    setModalState(() {
                                      errText = tr.isTaglish
                                          ? 'Hindi na-verify ang Biometrics.'
                                          : 'Biometrics verification canceled.';
                                    });
                                  }
                                },
                                icon: const Icon(Icons.fingerprint_rounded, size: 17),
                                label: Text(
                                  tr.isTaglish
                                      ? 'I-verify gamit Biometrics'
                                      : 'Verify with Biometrics',
                                ),
                              ),
                            ],
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              tr.isTaglish
                                  ? 'Pumili ng backup question kung sakaling makalimutan ang PIN:'
                                  : 'Choose a backup question in case you forget your PIN:',
                              style: AppTheme.body(fontSize: 12, color: subColor),
                            ),
                            const SizedBox(height: 10),
                            TindaDropdown<String>(
                              value: recoveryQuestions.contains(selectedQuestion)
                                  ? selectedQuestion
                                  : recoveryQuestions.first,
                              expand: true,
                              height: 44,
                              options: recoveryQuestions
                                  .map((q) => TindaDropdownOption(value: q, label: q))
                                  .toList(),
                              onChanged: (v) => setModalState(() => selectedQuestion = v),
                            ),
                            const SizedBox(height: 10),
                            TextField(
                              controller: answerCtrl,
                              autofocus: true,
                              onChanged: (_) => setModalState(() => errText = null),
                              decoration: InputDecoration(
                                labelText: tr.isTaglish ? 'Sagot sa Recovery *' : 'Recovery Answer *',
                                isDense: true,
                              ),
                            ),
                          ],
                        ),
                ),
              ),
              if (errText != null) ...[
                const SizedBox(height: 8),
                Text(
                  errText!,
                  style: AppTheme.body(fontSize: 11.5, color: dangerColor, fontWeight: FontWeight.w600),
                ),
              ],
              const SizedBox(height: 14),
              Row(
                children: [
                  if (step > 0) ...[
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => setModalState(() {
                          errText = null;
                          step = 0;
                        }),
                        child: Text(tr.isTaglish ? 'Bumalik' : 'Back'),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    flex: 2,
                    child: ElevatedButton(
                      onPressed: () async {
                        if (step == 0) {
                          final ok = await ref
                              .read(securityProvider.notifier)
                              .verifyPinOnly(currentCtrl.text.trim());
                          if (!ok) {
                            setModalState(() {
                              errText = tr.isTaglish ? 'Maling PIN.' : 'Incorrect current PIN.';
                            });
                            return;
                          }
                          setModalState(() {
                            errText = null;
                            step = 1;
                          });
                        } else {
                          final ans = answerCtrl.text.trim();
                          if (ans.isEmpty) {
                            setModalState(() {
                              errText = tr.isTaglish
                                  ? 'Maglagay ng sagot sa recovery question.'
                                  : 'Please enter a recovery answer.';
                            });
                            return;
                          }
                          await ref.read(securityProvider.notifier).updateRecoveryQuestion(
                                question: selectedQuestion,
                                answer: ans,
                              );
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (context.mounted) {
                            showTindaToast(
                              context,
                              tr.isTaglish
                                  ? 'Na-save ang Offline Recovery Question!'
                                  : 'Offline Recovery Question saved!',
                              type: TindaToastType.success,
                            );
                          }
                        }
                      },
                      child: Text(
                        step == 0
                            ? (tr.isTaglish ? 'Susunod' : 'Next')
                            : (tr.isTaglish ? 'I-save' : 'Save Recovery'),
                      ),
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

  Future<void> _showSecurityModal(BuildContext context, WidgetRef ref, AppStrings tr) async {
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
    int createStep = 0; // 0: Enter PIN, 1: Confirm PIN, 2: Recovery Question (Optional)
    String? createErr;

    const timeoutOptions = <(int, String, String)>[
      (0, 'Reopen', 'Reopen'),
      (1, '1m', '1m'),
      (5, '5m', '5m'),
      (15, '15m', '15m'),
      (30, '30m', '30m'),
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
                    counterText: '',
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
            final borderColor = isLight ? AppColors.borderLight : AppColors.borderDark;
            final subColor = isLight ? AppColors.textSecondaryLight : AppColors.textSecondaryDark;
            final textPrimary = isLight ? AppColors.textPrimaryLight : AppColors.textPrimaryDark;
            final accentColor = isLight ? AppColors.primary : AppColors.primaryDark;
            final dangerColor = isLight ? AppColors.alert : AppColors.alertDark;

            Future<void> finishCreatePin({required bool includeRecovery}) async {
              final pin = pinCtrl.text.trim();
              final ans = includeRecovery ? recoveryAnswerCtrl.text.trim() : '';
              await modalRef.read(securityProvider.notifier).setPin(
                    pin,
                    recoveryQuestion: ans.isNotEmpty ? selectedQuestion : null,
                    recoveryAnswer: ans.isNotEmpty ? ans : null,
                  );
              pinCtrl.clear();
              confirmPinCtrl.clear();
              recoveryAnswerCtrl.clear();
              setLocalState(() {
                createStep = 0;
                createErr = null;
              });
              if (context.mounted) {
                showTindaToast(
                  context,
                  tr.isTaglish ? 'Na-save ang Store PIN!' : 'Store PIN saved!',
                  type: TindaToastType.success,
                );
              }
              if (ctx.mounted) {
                await _promptEnableBiometricsAfterPinSetup(ctx, modalRef, tr);
              }
            }

            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        tr.securitySection,
                        style: AppTheme.heading(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: textPrimary,
                        ),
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
                const SizedBox(height: 14),
                if (!sec.hasPin) ...[
                  _buildStepperHeader(
                    currentStep: createStep,
                    labels: [
                      tr.isTaglish ? 'PIN' : 'Enter PIN',
                      tr.isTaglish ? 'Ulitin' : 'Confirm',
                      tr.isTaglish ? 'Recovery' : 'Recovery',
                    ],
                    isLight: isLight,
                    borderColor: borderColor,
                    subColor: subColor,
                  ),
                  const SizedBox(height: 14),
                  TindaDirectionalSwitch(
                    index: createStep,
                    child: KeyedSubtree(
                      key: ValueKey<int>(createStep),
                      child: createStep == 0
                          ? TextField(
                              controller: pinCtrl,
                              autofocus: true,
                              obscureText: true,
                              maxLength: 6,
                              keyboardType: TextInputType.number,
                              onChanged: (_) => setLocalState(() => createErr = null),
                              decoration: InputDecoration(
                                labelText: tr.isTaglish ? '4-6 digit PIN *' : 'Enter 4-6 digit PIN *',
                                prefixIcon: const Icon(Icons.pin_outlined, size: 18),
                                counterText: '',
                                isDense: true,
                              ),
                            )
                          : createStep == 1
                              ? TextField(
                                  controller: confirmPinCtrl,
                                  autofocus: true,
                                  obscureText: true,
                                  maxLength: 6,
                                  keyboardType: TextInputType.number,
                                  onChanged: (_) => setLocalState(() => createErr = null),
                                  decoration: InputDecoration(
                                    labelText: tr.isTaglish ? 'Ulitin ang PIN *' : 'Confirm PIN *',
                                    prefixIcon: const Icon(Icons.check_circle_outline_rounded, size: 18),
                                    counterText: '',
                                    isDense: true,
                                  ),
                                )
                              : Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    Text(
                                      tr.isTaglish
                                          ? 'Offline Recovery Question (Opsyonal backup kung makalimutan ang PIN):'
                                          : 'Offline Recovery Question (Optional backup if PIN forgotten):',
                                      style: AppTheme.body(
                                        fontSize: 11.5,
                                        color: subColor,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    TindaDropdown<String>(
                                      value: recoveryQuestions.contains(selectedQuestion)
                                          ? selectedQuestion
                                          : recoveryQuestions.first,
                                      expand: true,
                                      height: 44,
                                      options: recoveryQuestions
                                          .map((q) => TindaDropdownOption(value: q, label: q))
                                          .toList(),
                                      onChanged: (v) => setLocalState(() => selectedQuestion = v),
                                    ),
                                    const SizedBox(height: 8),
                                    TextField(
                                      controller: recoveryAnswerCtrl,
                                      decoration: InputDecoration(
                                        labelText: tr.isTaglish
                                            ? 'Sagot sa Recovery (Opsyonal)'
                                            : 'Recovery Answer (Optional)',
                                        isDense: true,
                                      ),
                                    ),
                                  ],
                                ),
                    ),
                  ),
                  if (createErr != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      createErr!,
                      style: AppTheme.body(
                        fontSize: 11.5,
                        color: dangerColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      if (createStep > 0) ...[
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => setLocalState(() {
                              createErr = null;
                              createStep--;
                            }),
                            child: Text(tr.isTaglish ? 'Bumalik' : 'Back'),
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      if (createStep == 2) ...[
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => finishCreatePin(includeRecovery: false),
                            child: Text(tr.isTaglish ? 'Laktawan' : 'Skip'),
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      Expanded(
                        flex: createStep == 2 ? 2 : 2,
                        child: ElevatedButton(
                          onPressed: () async {
                            if (createStep == 0) {
                              final pin = pinCtrl.text.trim();
                              if (!RegExp(r'^\d{4,6}$').hasMatch(pin)) {
                                setLocalState(() {
                                  createErr = tr.isTaglish
                                      ? 'Ang PIN ay dapat 4 hanggang 6 na numero.'
                                      : 'PIN must be 4 to 6 digits.';
                                });
                                return;
                              }
                              setLocalState(() {
                                createErr = null;
                                createStep = 1;
                              });
                            } else if (createStep == 1) {
                              if (pinCtrl.text.trim() != confirmPinCtrl.text.trim()) {
                                setLocalState(() {
                                  createErr = tr.isTaglish
                                      ? 'Hindi magkatugma ang PIN at Confirm PIN.'
                                      : 'PIN and Confirm PIN do not match.';
                                });
                                return;
                              }
                              setLocalState(() {
                                createErr = null;
                                createStep = 2;
                              });
                            } else {
                              await finishCreatePin(includeRecovery: true);
                            }
                          },
                          child: Text(
                            createStep < 2
                                ? (tr.isTaglish ? 'Susunod' : 'Next')
                                : (tr.isTaglish ? 'I-save ang PIN' : 'Save PIN'),
                          ),
                        ),
                      ),
                    ],
                  ),
                ] else ...[
                  Container(
                    decoration: BoxDecoration(
                      color: isLight ? AppColors.surfaceLight : AppColors.surfaceDark,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: borderColor, width: 1.0),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Material(
                      color: Colors.transparent,
                      child: Column(
                        children: [
                          ListTile(
                            dense: true,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                            leading: Icon(Icons.pin_outlined, size: 19, color: accentColor),
                            title: Text(
                              tr.isTaglish ? 'Palitan ang Store PIN' : 'Change Store PIN',
                              style: AppTheme.body(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                color: textPrimary,
                              ),
                            ),
                            subtitle: Text(
                              tr.isTaglish
                                  ? 'I-update ang 4-6 digit PIN'
                                  : 'Update your 4-6 digit PIN',
                              style: AppTheme.body(fontSize: 11, color: subColor),
                            ),
                            trailing: const Icon(Icons.chevron_right_rounded, size: 19),
                            onTap: () => _showChangePinStepperModal(ctx, modalRef, tr),
                          ),
                          Divider(height: 1, thickness: 1, color: borderColor),
                          ListTile(
                            dense: true,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                            leading: Icon(Icons.help_outline_rounded, size: 19, color: accentColor),
                            title: Text(
                              tr.isTaglish ? 'Offline Recovery Question' : 'Offline Recovery Question',
                              style: AppTheme.body(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                color: textPrimary,
                              ),
                            ),
                            subtitle: Text(
                              sec.recoveryQuestion ??
                                  (tr.isTaglish ? 'Hindi pa naka-set' : 'Not set — add backup recovery'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTheme.body(fontSize: 11, color: subColor),
                            ),
                            trailing: const Icon(Icons.chevron_right_rounded, size: 19),
                            onTap: () => _showRecoveryQuestionStepperModal(ctx, modalRef, tr),
                          ),
                          Divider(height: 1, thickness: 1, color: borderColor),
                          ListTile(
                            dense: true,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                            leading: Icon(Icons.lock_open_rounded, size: 19, color: dangerColor),
                            title: Text(
                              tr.isTaglish ? 'Alisin ang Store PIN' : 'Remove Store PIN',
                              style: AppTheme.body(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                color: dangerColor,
                              ),
                            ),
                            trailing: Icon(Icons.chevron_right_rounded, size: 19, color: dangerColor),
                            onTap: () async {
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
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    tr.isTaglish ? 'Auto-Lock Inactivity Timeout' : 'Auto-Lock Inactivity Timeout',
                    style: AppTheme.body(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (int i = 0; i < timeoutOptions.length; i++) ...[
                          if (i > 0) const SizedBox(width: 6),
                          ChoiceChip(
                            showCheckmark: false,
                            label: Text(
                              tr.isTaglish ? timeoutOptions[i].$3 : timeoutOptions[i].$2,
                            ),
                            selected: sec.timeoutMinutes == timeoutOptions[i].$1,
                            visualDensity: VisualDensity.compact,
                            onSelected: (_) => modalRef
                                .read(securityProvider.notifier)
                                .setTimeoutMinutes(timeoutOptions[i].$1),
                          ),
                        ],
                      ],
                    ),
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
                          style: AppTheme.body(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: textPrimary,
                          ),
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

class _CloudAccountSection extends ConsumerStatefulWidget {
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

  @override
  ConsumerState<_CloudAccountSection> createState() => _CloudAccountSectionState();
}

class _CloudAccountSectionState extends ConsumerState<_CloudAccountSection> {
  String? _activeProvider;

  bool get _supportsGoogleSignIn =>
      kIsWeb ||
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  @override
  Widget build(BuildContext context) {
    final authState = widget.authState;
    final isTaglish = widget.isTaglish;
    final isLight = widget.isLight;
    final borderColor = widget.borderColor;
    final isAuthenticated = authState.isAuthenticated == true;
    final isLoading = authState.isLoading == true || _activeProvider != null;
    final googleLoading = _activeProvider == 'google';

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

    return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            isTaglish
                ? 'Mag-sign in para mai-save at ma-sync ang paninda sa cloud:'
                : 'Sign in to save and sync your store data to the cloud:',
            style: AppTheme.body(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: isLight ? AppColors.textPrimaryLight : AppColors.textPrimaryDark,
            ),
          ),
          const SizedBox(height: 10),
          if (_supportsGoogleSignIn) ...[
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: isLight ? Colors.white : const Color(0xFF131314),
                foregroundColor: isLight ? const Color(0xFF1F1F1F) : const Color(0xFFE3E3E3),
                side: BorderSide(
                  color: isLight ? const Color(0xFFDADCE0) : const Color(0xFF5F6368),
                ),
                elevation: 0,
                minimumSize: const Size.fromHeight(44),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: isLoading
                  ? null
                  : () async {
                      final consented = await _ensureCloudConsent(context);
                      if (!consented) return;
                      setState(() => _activeProvider = 'google');
                      try {
                        await ref.read(authProvider.notifier).signInWithGoogle();
                        if (context.mounted) {
                          showTindaToast(
                            context,
                            isTaglish
                                ? 'Matagumpay na naka-sign in gamit ang Google!'
                                : 'Signed in with Google! Cloud sync active.',
                            type: TindaToastType.success,
                          );
                        }
                      } catch (e) {
                        if (context.mounted) {
                          showTindaToast(
                            context,
                            'Google Sign-In: $e',
                            type: TindaToastType.error,
                          );
                        }
                      } finally {
                        if (mounted) setState(() => _activeProvider = null);
                      }
                    },
              icon: googleLoading
                  ? SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: isLight ? const Color(0xFF1F1F1F) : const Color(0xFFE3E3E3),
                      ),
                    )
                  : const _GoogleGLogo(size: 18),
              label: Text(
                isTaglish ? 'Mag-sign in gamit ang Google' : 'Continue with Google',
                style: AppTheme.heading(
                  fontWeight: FontWeight.w600,
                  fontSize: 13.5,
                  color: isLight ? const Color(0xFF1F1F1F) : const Color(0xFFE3E3E3),
                ),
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
            onPressed: isLoading
                ? null
                : () async {
                    final consented = await _ensureCloudConsent(context);
                    if (!consented || !context.mounted) return;
                    _showEmailAuthDialog(context, ref);
                  },
            icon: const Icon(Icons.email_outlined, size: 16),
            label: Text(
              isTaglish ? 'Gumamit ng Email at Password' : 'Sign in / Register with Email',
              style: AppTheme.body(fontWeight: FontWeight.w600, fontSize: 12),
            ),
          ),
          const SizedBox(height: 8),
          GestureDetector(
            onTap: () => launchUrl(
              Uri.parse('https://tindagrid.us.ci/privacy'),
              mode: LaunchMode.inAppBrowserView,
            ),
            child: Text(
              isTaglish
                  ? 'Sa pag-sign in, sumasang-ayon ka sa aming Privacy Policy.'
                  : 'By signing in, you agree to our Privacy Policy (tindagrid.us.ci/privacy).',
              textAlign: TextAlign.center,
              style: AppTheme.body(
                fontSize: 11,
                color: isLight ? AppColors.textSecondaryLight : AppColors.textSecondaryDark,
              ).copyWith(decoration: TextDecoration.underline),
            ),
          ),
        ],
      );
  }

  Future<bool> _ensureCloudConsent(BuildContext context) async {
    final profile = ref.read(storeProfileProvider);
    if (profile.hasAcceptedCloudConsent) return true;

    final isTaglish = widget.isTaglish;
    bool shareAnonymous = profile.shareAnonymousCatalog;

    final accepted = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          final isLight = Theme.of(ctx).brightness == Brightness.light;
          final textPrimary = isLight ? AppColors.textPrimaryLight : AppColors.textPrimaryDark;
          final subColor = isLight ? AppColors.textSecondaryLight : AppColors.textSecondaryDark;
          final accentColor = isLight ? AppColors.primary : AppColors.primaryDark;
          return AlertDialog(
            title: Text(
              isTaglish ? 'Cloud Sync at Privacy Notice' : 'Cloud Sync & Privacy Notice',
              style: AppTheme.heading(
                fontWeight: FontWeight.w700,
                fontSize: 17,
                color: textPrimary,
              ),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isTaglish
                        ? 'Kapag nag-sign in ka, iba-backup ng TindaGrid ang iyong paninda, benta, utang, at e-wallet ledger sa Neon Cloud upang hindi mawala kahit magpalit ng phone.'
                        : 'When you sign in, TindaGrid backs up your products, sales, debt ledgers, and e-wallet records to Neon Cloud so you can restore anytime.',
                    style: AppTheme.body(fontSize: 12.5, color: subColor),
                  ),
                  const SizedBox(height: 10),
                  InkWell(
                    onTap: () => launchUrl(
                      Uri.parse('https://tindagrid.us.ci/privacy'),
                      mode: LaunchMode.inAppBrowserView,
                    ),
                    child: Text(
                      isTaglish ? 'Basahin ang Privacy Policy ↗' : 'Read Privacy Policy ↗',
                      style: AppTheme.body(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: accentColor,
                      ).copyWith(decoration: TextDecoration.underline),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Divider(height: 1),
                  const SizedBox(height: 6),
                  Material(
                    type: MaterialType.transparency,
                    child: CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      value: shareAnonymous,
                      onChanged: (v) => setDlgState(() => shareAnonymous = v ?? false),
                      title: Text(
                        isTaglish
                            ? 'Opsyonal: Ibahagi ang anonymous na pangalan ng paninda, barcode at presyo'
                            : 'Optional: Share anonymous product names, barcodes & prices',
                        style: AppTheme.body(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: textPrimary,
                        ),
                      ),
                      subtitle: Text(
                        isTaglish
                            ? 'Walang personal na impormasyon o listahan ng utang. Maaaring i-off anumang oras sa Settings.'
                            : 'No personal info or customer debts. You can turn this off anytime in Settings.',
                        style: AppTheme.body(fontSize: 11, color: subColor),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(isTaglish ? 'Kanselahin' : 'Cancel'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(isTaglish ? 'Sumasang-ayon' : 'Agree & Continue'),
              ),
            ],
          );
        },
      ),
    );

    if (accepted == true) {
      await ref
          .read(storeProfileProvider.notifier)
          .acceptCloudConsent(shareAnonymousCatalog: shareAnonymous);
      return true;
    }
    return false;
  }

  Future<void> _showEmailAuthDialog(BuildContext context, WidgetRef ref) async {
    final isTaglish = widget.isTaglish;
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

class _GoogleGLogo extends StatelessWidget {
  final double size;
  const _GoogleGLogo({this.size = 18});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _GoogleGLogoPainter()),
    );
  }
}

class _GoogleGLogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 0.21;
    final rect = Rect.fromLTWH(
      stroke / 2,
      stroke / 2,
      size.width - stroke,
      size.height - stroke,
    );

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.butt;

    const pi = 3.141592653589793;

    // Red top-left arc
    paint.color = const Color(0xFFEA4335);
    canvas.drawArc(rect, -pi * 0.85, pi * 0.62, false, paint);

    // Yellow bottom-left arc
    paint.color = const Color(0xFFFBBC05);
    canvas.drawArc(rect, pi * 0.68, pi * 0.47, false, paint);

    // Green bottom-right arc
    paint.color = const Color(0xFF34A853);
    canvas.drawArc(rect, pi * 0.14, pi * 0.56, false, paint);

    // Blue right arc
    paint.color = const Color(0xFF4285F4);
    canvas.drawArc(rect, -0.04, pi * 0.20, false, paint);

    // Blue horizontal crossbar of the "G"
    final barPaint = Paint()
      ..color = const Color(0xFF4285F4)
      ..style = PaintingStyle.fill;
    final barHeight = stroke * 0.96;
    canvas.drawRect(
      Rect.fromLTWH(
        size.width * 0.50,
        (size.height - barHeight) / 2,
        size.width * 0.50,
        barHeight,
      ),
      barPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
