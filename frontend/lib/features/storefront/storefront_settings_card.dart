import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/constants/app_colors.dart';
import '../../core/localization/language_provider.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/tinda_ui.dart';
import 'storefront_provider.dart';

class StorefrontSettingsCard extends ConsumerStatefulWidget {
  const StorefrontSettingsCard({super.key});

  @override
  ConsumerState<StorefrontSettingsCard> createState() =>
      _StorefrontSettingsCardState();
}

class _StorefrontSettingsCardState extends ConsumerState<StorefrontSettingsCard> {
  late TextEditingController _nameController;
  late TextEditingController _slugController;
  late TextEditingController _addressController;
  late TextEditingController _phoneController;
  late TextEditingController _footerController;

  @override
  void initState() {
    super.initState();
    final state = ref.read(storefrontProvider);
    _nameController = TextEditingController(text: state.name);
    _slugController = TextEditingController(text: state.slug);
    _addressController = TextEditingController(text: state.address);
    _phoneController = TextEditingController(text: state.phone);
    _footerController = TextEditingController(text: state.receiptFooter);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(storefrontProvider.notifier).refreshFromCloud();
      }
    });
  }

  @override
  void dispose() {
    _nameController.dispose();
    _slugController.dispose();
    _addressController.dispose();
    _phoneController.dispose();
    _footerController.dispose();
    super.dispose();
  }

  void _shareStoreLink(String url, String storeName) async {
    final text = 'Bili na po kayo sa aming tindahan! Tingnan ang aming mga tinda dito: $url';
    final smsUri = Uri.parse('sms:?body=${Uri.encodeComponent(text)}');
    try {
      if (await canLaunchUrl(smsUri)) {
        await launchUrl(smsUri);
      } else {
        await Clipboard.setData(ClipboardData(text: url));
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('🔗 Link copied to clipboard!'),
              backgroundColor: AppColors.primary,
            ),
          );
        }
      }
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: url));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('🔗 Link copied to clipboard!'),
            backgroundColor: AppColors.primary,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(storefrontProvider);
    final tr = ref.watch(stringsProvider);
    final isLight = Theme.of(context).brightness == Brightness.light;
    final accentColor = isLight ? AppColors.primary : AppColors.primaryDark;
    final liveColor = isLight ? AppColors.success : AppColors.successDark;
    final borderColor = isLight ? AppColors.borderLight : AppColors.borderDark;
    final subColor = isLight ? AppColors.textSecondaryLight : AppColors.textSecondaryDark;

    return TindaCard(
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header Row: Icon + Title + Live/Draft Badge
            Row(
              children: [
                Icon(Icons.storefront_rounded, color: accentColor, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    tr.isTaglish ? 'Store Profile at Web Storefront' : 'Store Profile & Web Storefront',
                    style: AppTheme.heading(fontWeight: FontWeight.w700, fontSize: 15),
                  ),
                ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: state.isPublic
                      ? liveColor.withValues(alpha: 0.16)
                      : (isLight ? AppColors.surfaceMutedLight : AppColors.surfaceMutedDark),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: state.isPublic ? liveColor : borderColor,
                    width: 0.8,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircleAvatar(
                      radius: 4,
                      backgroundColor: state.isPublic ? liveColor : subColor,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      state.isPublic
                          ? (tr.isTaglish ? 'LIVE SA WEB' : 'LIVE PUBLIC')
                          : (tr.isTaglish ? 'DRAFT (Tago)' : 'DRAFT (Private)'),
                      style: AppTheme.body(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: state.isPublic ? liveColor : subColor,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            tr.isTaglish
                ? 'Magkaroon ng sariling website ang tindahan mo nang walang buwanang bayad.'
                : 'Free web link on Cloudflare Pages where customers can browse your goods.',
            style: AppTheme.body(
              fontSize: 12,
              color: isLight ? AppColors.textSecondaryLight : AppColors.textSecondaryDark,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            state.name,
            style: AppTheme.heading(fontWeight: FontWeight.w700, fontSize: 14),
          ),
          if (state.phone.isNotEmpty || state.address.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              [state.phone, state.address].where((s) => s.isNotEmpty).join(' • '),
              style: AppTheme.body(
                fontSize: 12,
                color: isLight ? AppColors.textSecondaryLight : AppColors.textSecondaryDark,
              ),
            ),
          ],
          const SizedBox(height: 2),
          Text(
            'Receipt Footer: ${state.receiptFooter}',
            style: AppTheme.body(
              fontSize: 11.5,
              color: isLight ? AppColors.textSecondaryLight : AppColors.textSecondaryDark,
            ),
          ),
          const SizedBox(height: 12),

          // Storefront Cover Photo Section
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Container(
              height: 140,
              width: double.infinity,
              decoration: BoxDecoration(
                color: isLight ? AppColors.backgroundLight : AppColors.backgroundDark,
                border: Border.all(color: borderColor),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: (state.photoUrl != null && state.photoUrl!.isNotEmpty)
                        ? Image.network(
                            state.photoUrl!,
                            fit: BoxFit.cover,
                            cacheWidth: 800,
                            errorBuilder: (context, error, stackTrace) =>
                                _buildPhotoPlaceholder(isLight, tr),
                          )
                        : _buildPhotoPlaceholder(isLight, tr),
                  ),


                  // Overlay Photo Manager & Upload Buttons
                  Align(
                    alignment: Alignment.bottomRight,
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              backgroundColor: Colors.black87,
                              foregroundColor: Colors.white,
                              side: BorderSide.none,
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            onPressed: state.isLoading
                                ? null
                                : () => _showPhotoManagerModal(context),
                            icon: const Icon(Icons.photo_library_outlined, size: 14),
                            label: Text(
                              tr.isTaglish ? 'Mga Litrato' : 'Manage',
                              style: AppTheme.body(fontSize: 11, fontWeight: FontWeight.w600),
                            ),
                          ),
                          const SizedBox(width: 6),
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              backgroundColor: Colors.black87,
                              foregroundColor: Colors.white,
                              side: BorderSide.none,
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            onPressed: state.isLoading
                                ? null
                                : () => _showPhotoSourceSheet(context),
                            icon: const Icon(Icons.camera_alt_rounded, size: 14),
                            label: Text(
                              tr.isTaglish ? 'Mag-upload' : 'Upload',
                              style: AppTheme.body(fontSize: 11, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                ],
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Public Web Link URL Preview Box
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isLight ? AppColors.backgroundLight : AppColors.backgroundDark,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: borderColor),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      tr.isTaglish ? 'Iyong Storefront URL:' : 'Your Storefront URL:',
                      style: AppTheme.body(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: isLight ? AppColors.textSecondaryLight : AppColors.textSecondaryDark,
                      ),
                    ),
                    Row(
                      children: [
                        InkWell(
                          onTap: () {
                            showDialog<void>(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                title: Text(
                                  state.name,
                                  textAlign: TextAlign.center,
                                  style: AppTheme.heading(fontWeight: FontWeight.w700),
                                ),
                                content: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: QrImageView(
                                        data: state.publicUrl,
                                        version: QrVersions.auto,
                                        size: 200,
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    Text(
                                      state.publicUrl,
                                      textAlign: TextAlign.center,
                                      style: AppTheme.body(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: accentColor,
                                      ),
                                    ),
                                  ],
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.of(ctx).pop(),
                                    child: Text(tr.isTaglish ? 'Isara' : 'Close'),
                                  ),
                                ],
                              ),
                            );
                          },
                          child: Row(
                            children: [
                              Icon(Icons.qr_code_2_rounded, size: 15, color: accentColor),
                              const SizedBox(width: 3),
                              Text(
                                'QR',
                                style: AppTheme.body(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: accentColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        InkWell(
                          onTap: () async {
                            await Clipboard.setData(ClipboardData(text: state.publicUrl));
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Copied store link to clipboard!'),
                                  backgroundColor: AppColors.primary,
                                  duration: Duration(seconds: 2),
                                ),
                              );
                            }
                          },
                          child: Row(
                            children: [
                              Icon(Icons.copy_rounded, size: 14, color: accentColor),
                              const SizedBox(width: 4),
                              Text(
                                tr.isTaglish ? 'Kopyahin' : 'Copy',
                                style: AppTheme.body(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: accentColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                SelectableText(
                  state.publicUrl,
                  style: AppTheme.mono(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: accentColor,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Draft vs Public Storefront Toggle Switch (Phase 8.2)
          Material(
            color: Colors.transparent,
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                tr.isTaglish ? 'I-publish sa Publiko' : 'Public Storefront Visible',
                style: AppTheme.heading(fontWeight: FontWeight.w700, fontSize: 14),
              ),
              subtitle: Text(
                tr.isTaglish
                    ? 'Kung naka-ON, makikita ng kapitbahay ang paninda mo sa tindagrid.us.ci/${state.slug}'
                    : 'Allows neighbors to view your in-stock goods online.',
                style: AppTheme.body(fontSize: 11),
              ),
              value: state.isPublic,
              onChanged: (val) {
                ref.read(storefrontProvider.notifier).setPublicVisibility(val);
              },
            ),

          ),
          const Divider(height: 24),


          // Action Buttons: Edit Details, Share, Preview
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    side: BorderSide(color: borderColor),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: () {
                    _showEditProfileDialog(context);
                  },
                  icon: const Icon(Icons.edit_outlined, size: 16),
                  label: Text(
                    tr.isTaglish ? 'I-edit Info' : 'Edit Info',
                    style: AppTheme.body(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: () => _shareStoreLink(state.publicUrl, state.name),
                  icon: const Icon(Icons.share_rounded, size: 16),
                  label: Text(
                    tr.isTaglish ? 'I-share ang Link' : 'Share Link',
                    style: AppTheme.body(fontSize: 12, fontWeight: FontWeight.w700),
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

  Widget _buildPhotoPlaceholder(bool isLight, dynamic tr) {
    final subColor = isLight ? AppColors.textSecondaryLight : AppColors.textSecondaryDark;
    return Padding(
      padding: const EdgeInsets.only(bottom: 36),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.add_photo_alternate_outlined,
              size: 32,
              color: subColor.withValues(alpha: 0.7),
            ),
            const SizedBox(height: 4),
            Text(
              tr.isTaglish ? 'Wala pang litrato ang iyong storefront' : 'No storefront photo uploaded yet',
              style: AppTheme.body(
                fontSize: 12,
                color: subColor,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showPhotoManagerModal(BuildContext context) {
    final tr = ref.read(stringsProvider);
    ref.read(storefrontProvider.notifier).refreshPhotos();

    showTindaAdaptiveModal<void>(
      context,
      maxWidth: 560,
      builder: (ctx, isDialog) => Consumer(
        builder: (ctx, modalRef, _) {
          final st = modalRef.watch(storefrontProvider);
          final photos = st.uploadedPhotos;
          final isLight = Theme.of(ctx).brightness == Brightness.light;
          final accentColor = isLight ? AppColors.primary : AppColors.primaryDark;
          final borderColor = isLight ? AppColors.borderLight : AppColors.borderDark;
          final subColor = isLight ? AppColors.textSecondaryLight : AppColors.textSecondaryDark;

          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      tr.isTaglish ? 'Pamahalaan ang mga Litrato (R2)' : 'Manage Storefront Photos (R2)',
                      style: AppTheme.heading(fontWeight: FontWeight.w700, fontSize: 17),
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
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: st.isLoading
                          ? null
                          : () async {
                              await modalRef
                                  .read(storefrontProvider.notifier)
                                  .uploadPhoto(source: ImageSource.camera);
                            },
                      icon: const Icon(Icons.camera_alt_rounded, size: 16),
                      label: Text(tr.isTaglish ? 'Camera' : 'Camera'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: st.isLoading
                          ? null
                          : () async {
                              await modalRef
                                  .read(storefrontProvider.notifier)
                                  .uploadPhoto(source: ImageSource.gallery);
                            },
                      icon: const Icon(Icons.photo_library_rounded, size: 16),
                      label: Text(tr.isTaglish ? 'Gallery' : 'Gallery'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (st.isLoading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
                )
              else if (photos.isEmpty)
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: borderColor),
                  ),
                  child: Text(
                    tr.isTaglish
                        ? 'Wala pang naka-upload na litrato sa R2.'
                        : 'No uploaded R2 photos found yet.',
                    textAlign: TextAlign.center,
                    style: AppTheme.body(fontSize: 12, color: subColor),
                  ),
                )
              else
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 10,
                    childAspectRatio: 1.25,
                  ),
                  itemCount: photos.length,
                  itemBuilder: (_, idx) {
                    final item = photos[idx];
                    final isActive = st.photoUrl == item.publicUrl;
                    return Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isActive ? accentColor : borderColor,
                          width: isActive ? 2 : 1,
                        ),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            InkWell(
                              onTap: isActive
                                  ? null
                                  : () async {
                                      final ok = await modalRef
                                          .read(storefrontProvider.notifier)
                                          .selectExistingPhoto(item.publicUrl);
                                      if (ok && context.mounted) {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              tr.isTaglish
                                                  ? 'Napalitan ang aktibong litrato!'
                                                  : 'Active storefront photo updated!',
                                            ),
                                            backgroundColor: AppColors.primary,
                                          ),
                                        );
                                      }
                                    },
                              child: Image.network(
                                item.publicUrl,
                                fit: BoxFit.cover,
                                cacheWidth: 400,
                                errorBuilder: (_, _, _) => const Center(
                                  child: Icon(Icons.broken_image_outlined),
                                ),
                              ),
                            ),
                            if (isActive)
                              Positioned(
                                top: 6,
                                left: 6,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: accentColor,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    tr.isTaglish ? 'Aktibo' : 'Active',
                                    style: AppTheme.body(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      color: isLight ? Colors.white : AppColors.backgroundDark,
                                    ),
                                  ),
                                ),
                              ),
                            Positioned(
                              top: 4,
                              right: 4,
                              child: Material(
                                color: Colors.black54,
                                shape: const CircleBorder(),
                                child: IconButton(
                                  visualDensity: VisualDensity.compact,
                                  padding: const EdgeInsets.all(4),
                                  constraints: const BoxConstraints(),
                                  icon: const Icon(Icons.delete_outline_rounded, color: Colors.white, size: 16),
                                  onPressed: () async {
                                    final confirmed = await showDialog<bool>(
                                      context: ctx,
                                      builder: (dCtx) => AlertDialog(
                                        title: Text(
                                          tr.isTaglish ? 'Burahin ang Litrato?' : 'Delete Photo?',
                                          style: AppTheme.heading(fontWeight: FontWeight.w700),
                                        ),
                                        content: Text(
                                          isActive
                                              ? (tr.isTaglish
                                                  ? 'Ito ang kasalukuyang cover photo ng tindahan mo. Sigurado ka bang buburahin ito sa R2?'
                                                  : 'This is your active storefront cover photo. Permanently delete it from R2?')
                                              : (tr.isTaglish
                                                  ? 'Permanente itong buburahin sa Cloudflare R2.'
                                                  : 'This photo will be permanently deleted from Cloudflare R2.'),
                                          style: AppTheme.body(fontSize: 13),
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
                                            ),
                                            onPressed: () => Navigator.pop(dCtx, true),
                                            child: Text(tr.isTaglish ? 'Burahin' : 'Delete'),
                                          ),
                                        ],
                                      ),
                                    );
                                    if (confirmed != true) return;

                                    final ok = await modalRef
                                        .read(storefrontProvider.notifier)
                                        .deletePhoto(item);
                                    if (ok && context.mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            tr.isTaglish
                                                ? 'Tinanggal ang litrato sa R2.'
                                                : 'Photo removed from R2.',
                                          ),
                                        ),
                                      );
                                    }
                                  },
                                ),
                              ),
                            ),
                            if (!isActive)
                              Positioned(
                                bottom: 6,
                                left: 6,
                                right: 6,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(vertical: 3),
                                  decoration: BoxDecoration(
                                    color: Colors.black54,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    tr.isTaglish ? 'Pindutin para gamitin' : 'Tap to reuse',
                                    textAlign: TextAlign.center,
                                    style: AppTheme.body(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
            ],
          );
        },
      ),
    );
  }

  void _showPhotoSourceSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        final isLight = Theme.of(ctx).brightness == Brightness.light;
        final accent = isLight ? AppColors.primary : AppColors.primaryDark;
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 38,
                height: 4,
                margin: const EdgeInsets.only(top: 10, bottom: 6),
                decoration: BoxDecoration(
                  color: isLight ? AppColors.borderLight : AppColors.borderDark,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              ListTile(
                leading: Icon(Icons.camera_alt_rounded, color: accent),
                title: const Text('Kumuha gamit ang Camera'),
                onTap: () {
                  Navigator.pop(ctx);
                  ref.read(storefrontProvider.notifier).uploadPhoto(source: ImageSource.camera);
                },
              ),
              ListTile(
                leading: Icon(Icons.photo_library_rounded, color: accent),
                title: const Text('Pumili sa Gallery'),
                onTap: () {
                  Navigator.pop(ctx);
                  ref.read(storefrontProvider.notifier).uploadPhoto(source: ImageSource.gallery);
                },
              ),
              const SizedBox(height: 6),
            ],
          ),
        );
      },
    );
  }

  void _showEditProfileDialog(BuildContext context) {
    final state = ref.read(storefrontProvider);
    final tr = ref.read(stringsProvider);
    _nameController.text = state.name;
    _slugController.text = state.slug;
    _addressController.text = state.address;
    _phoneController.text = state.phone;
    _footerController.text = state.receiptFooter;

    showTindaAdaptiveModal<void>(
      context,
      builder: (ctx, isDialog) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  tr.isTaglish ? 'Store Profile at Web Storefront' : 'Store Profile & Web Storefront',
                  style: AppTheme.heading(fontWeight: FontWeight.w700, fontSize: 17),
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
          const SizedBox(height: 12),
          TextField(
            controller: _nameController,
            decoration: InputDecoration(
              labelText: tr.isTaglish ? 'Pangalan ng Tindahan' : 'Store Name',
              prefixIcon: const Icon(Icons.store_outlined, size: 18),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _slugController,
            decoration: const InputDecoration(
              labelText: 'Web Link Slug (tindagrid.us.ci/...)',
              prefixIcon: Icon(Icons.link, size: 18),
              helperText: 'Letters, numbers, and dashes only',
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _phoneController,
            keyboardType: TextInputType.phone,
            decoration: InputDecoration(
              labelText: tr.isTaglish ? 'Numero ng Tindahan (Opsyonal)' : 'Contact Phone (Optional)',
              prefixIcon: const Icon(Icons.phone_outlined, size: 18),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _addressController,
            decoration: InputDecoration(
              labelText: tr.isTaglish ? 'Address / Lokasyon' : 'Address / Location',
              prefixIcon: const Icon(Icons.location_on_outlined, size: 18),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _footerController,
            decoration: InputDecoration(
              labelText: tr.isTaglish ? 'Mensahe sa Resibo' : 'Receipt Footer Note',
              prefixIcon: const Icon(Icons.receipt_long_outlined, size: 18),
            ),
          ),
          const SizedBox(height: 12),
          Consumer(
            builder: (ctx, modalRef, _) {
              final st = modalRef.watch(storefrontProvider);
              final hasGps = st.latitude != null && st.longitude != null;
              final isLight = Theme.of(ctx).brightness == Brightness.light;
              final accentColor = isLight ? AppColors.primary : AppColors.primaryDark;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (hasGps)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text(
                        'GPS: ${st.latitude!.toStringAsFixed(5)}, ${st.longitude!.toStringAsFixed(5)}',
                        style: AppTheme.mono(fontSize: 11, color: accentColor),
                      ),
                    ),
                  OutlinedButton.icon(
                    onPressed: st.isLoading
                        ? null
                        : () async {
                            final scaffold = ScaffoldMessenger.of(context);
                            try {
                              final coords = await modalRef
                                  .read(storefrontProvider.notifier)
                                  .detectAndSaveCurrentGps();
                              scaffold.showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'GPS updated: ${coords.lat.toStringAsFixed(5)}, ${coords.lng.toStringAsFixed(5)}',
                                  ),
                                  backgroundColor: AppColors.primary,
                                ),
                              );
                            } catch (e) {
                              scaffold.showSnackBar(
                                SnackBar(
                                  content: Text(e.toString().replaceFirst('Exception: ', '')),
                                  backgroundColor: AppColors.alert,
                                ),
                              );
                            }
                          },
                    icon: st.isLoading
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.my_location_rounded, size: 16),
                    label: Text(
                      tr.isTaglish ? 'Gamitin ang Kasalukuyang GPS' : 'Use Current GPS Location',
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 14),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              minimumSize: const Size.fromHeight(46),
            ),
            onPressed: () async {
              final ok = await ref.read(storefrontProvider.notifier).updateDetails(
                    name: _nameController.text.trim(),
                    slug: _slugController.text.trim(),
                    address: _addressController.text.trim(),
                    phone: _phoneController.text.trim(),
                    receiptFooter: _footerController.text.trim(),
                  );
              final errMsg = ref.read(storefrontProvider).errorMessage;
              if (ctx.mounted) Navigator.pop(ctx);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      ok
                          ? (tr.isTaglish
                              ? 'Na-save ang Store Profile (lokal at cloud)!'
                              : 'Store Profile saved locally & synced!')
                          : (errMsg ?? 'Saved locally; cloud sync failed.'),
                    ),
                    backgroundColor: ok ? AppColors.primary : AppColors.warning,
                  ),
                );
              }
            },
            child: Text(tr.isTaglish ? 'I-save' : 'Save & Sync'),
          ),
        ],
      ),
    );
  }
}
