import 'dart:async';

import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';

import '../../../../core/constants/app_icons.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/constants/app_strings.dart';
import '../../../../core/permissions/permission_service.dart';
import '../../../../core/services/app_dependencies.dart';
import '../../../../core/utils/error_messaging.dart';
import '../../../../features/monitoring/presentation/controllers/monitoring_controller.dart';
import '../../../../shared/widgets/loading_state.dart';
import '../../../../shared/widgets/section_header.dart';
import '../../../../shared/widgets/status_chip.dart';
import '../../../../shared/widgets/warning_banner.dart';
import '../controllers/settings_controller.dart';
import '../../domain/models/app_preferences.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, this.permissionService, this.onDataChanged});

  final PermissionService? permissionService;
  final VoidCallback? onDataChanged;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _deleting = false;
  bool _checkingPermissions = false;
  String? _permissionError;
  PermissionStatus _microphone = PermissionStatus.denied;
  PermissionStatus _location = PermissionStatus.denied;
  bool _webPreview = false;

  PermissionService get _permissions =>
      widget.permissionService ??
      context.read<AppDependencies>().permissionService;

  @override
  void initState() {
    super.initState();
    _refreshPermissions();
  }

  /// Status checks only — never calls requestMicrophone/requestLocation here.
  Future<void> _refreshPermissions() async {
    if (!mounted) return;
    setState(() {
      _checkingPermissions = true;
      _permissionError = null;
    });
    try {
      final snapshot = await _permissions.snapshot();
      if (!mounted) return;
      setState(() {
        _microphone = snapshot.microphone;
        _location = snapshot.location;
        _webPreview = snapshot.webPreview;
        _checkingPermissions = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _permissionError =
            'Could not read permission status: $error. Try again, or check '
            'permissions in device settings.';
        _checkingPermissions = false;
      });
    }
  }

  Future<void> _openOsSettings() async {
    final opened = await _permissions.openSettings();
    if (!mounted || opened) return;
    setState(() {
      _permissionError = 'Device settings could not be opened from this '
          'platform. Manage permissions in your device settings app.';
    });
    await _refreshPermissions();
  }

  Future<void> _confirmDelete(BuildContext context, SettingsController c) async {
    final theme = Theme.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(AppIcons.danger),
        title: const Text('Clear local data?'),
        content: const SingleChildScrollView(
          child: Text(AppStrings.settingsClearDataConfirm),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: theme.colorScheme.error,
              foregroundColor: theme.colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Clear data'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    // Prevent any in-flight coarse-area read from writing after data is cleared.
    try {
      context.read<MonitoringController>().cancelLocationTagging();
    } catch (_) {
      // Standalone previews may omit the monitoring provider.
    }
    setState(() => _deleting = true);
    try {
      await c.deleteLocalData();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Local data cleared. Theme, accessibility and permission '
              'settings remain on this device.',
            ),
          ),
        );
        widget.onDataChanged?.call();
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              ErrorMessaging.localWrite('Clearing local data', error),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  void _showPrivacy(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) {
        final theme = Theme.of(ctx);
        return Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            0,
            AppSpacing.md,
            AppSpacing.xl,
          ),
          child: ListView(
            shrinkWrap: true,
            children: [
              Text('Privacy & limitations', style: theme.textTheme.titleLarge),
              const SizedBox(height: AppSpacing.md),
              const WarningBanner.info(
                title: 'Privacy',
                message: AppStrings.privacyNotice,
                icon: AppIcons.privacy,
              ),
              const SizedBox(height: AppSpacing.cardGap),
              const WarningBanner.info(
                title: 'Measurement limitations',
                message: AppStrings.measurementDisclaimer,
                icon: AppIcons.info,
              ),
              const SizedBox(height: AppSpacing.cardGap),
              const WarningBanner.warning(
                title: 'Zone information',
                message: AppStrings.zoneDisclaimer,
                icon: AppIcons.warning,
              ),
              const SizedBox(height: AppSpacing.cardGap),
              const Text(
                AppStrings.settingsOnDeviceList,
                style: TextStyle(fontSize: 14),
              ),
              const SizedBox(height: AppSpacing.cardGap),
              const Text(
                AppStrings.settingsBackendList,
                style: TextStyle(fontSize: 14),
              ),
            ],
          ),
        );
      },
    );
  }

  void _showOfflineGuides(BuildContext context) {
    final guides = <(String, String)>[
      (
        'Measurement method & limitations',
        '${AppStrings.measurementMethodSummary}\n\n'
            '${AppStrings.measurementDisclaimer}\n\n'
            '${AppStrings.audioPrivacyNotice}',
      ),
      (
        'Privacy & data boundaries',
        '${AppStrings.offlineAvailableNotice}\n\n'
            '${AppStrings.settingsOnDeviceList}\n\n'
            '${AppStrings.settingsBackendList}',
      ),
      (
        'Reward rules & transparency',
        '${AppStrings.rewardsTransparency}\n\n'
            '${AppStrings.rewardsEligibility}\n\n'
            '${AppStrings.rewardsRules}\n\n'
            '${AppStrings.rewardsNonMonetary}\n\n'
            '${AppStrings.rewardsDuplicatePrevention}',
      ),
      (
        'No-honking zone information',
        '${AppStrings.zoneDisclaimer}\n\n'
            '${AppStrings.zoneDemoNotice}\n\n'
            '${AppStrings.offlineZoneGuideNotice}',
      ),
      (
        'Location privacy',
        '${AppStrings.onboardingLocationBody}\n\n'
            '${AppStrings.onboardingNotCollectedBody}',
      ),
      (
        'Permissions',
        '${AppStrings.settingsPermissionsNotice}\n\n'
            '${AppStrings.microphoneDenied}\n\n'
            '${AppStrings.locationDenied}\n\n'
            '${AppStrings.locationBlocked}',
      ),
    ];
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) {
        final theme = Theme.of(ctx);
        return Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            0,
            AppSpacing.md,
            AppSpacing.xl,
          ),
          child: ListView(
            shrinkWrap: true,
            children: [
              Text('Offline guides', style: theme.textTheme.titleLarge),
              const SizedBox(height: AppSpacing.xs),
              const Text(
                AppStrings.offlineGuidesNotice,
                style: TextStyle(fontSize: 14),
              ),
              const SizedBox(height: AppSpacing.md),
              for (final guide in guides) ...[
                ExpansionTile(
                  tilePadding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.xs,
                  ),
                  title: Text(guide.$1),
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.md),
                      child: Text(
                        guide.$2,
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                  ],
                ),
                const Divider(height: 1),
              ],
            ],
          ),
        );
      },
    );
  }

  StatusKind _statusKind(PermissionStatus status) => switch (status.uiState) {
        PermissionUiState.granted => StatusKind.verified,
        PermissionUiState.needsRequest => StatusKind.pending,
        PermissionUiState.blocked => StatusKind.rejected,
        PermissionUiState.unavailable => StatusKind.info,
      };

  @override
  Widget build(BuildContext context) {
    final c = context.watch<SettingsController>();
    final prefs = c.preferences;
    final theme = Theme.of(context);

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.screenPadding),
      children: [
        const SectionHeader(
          title: 'Settings & privacy',
          subtitle: 'Theme, accessibility, notifications, permissions and '
              'local data control.',
        ),
        const SizedBox(height: AppSpacing.cardGap),
        const WarningBanner.info(
          title: 'Privacy first',
          message: AppStrings.privacyNotice,
          icon: AppIcons.privacy,
        ),
        const SizedBox(height: AppSpacing.sectionGap),

        // Appearance & accessibility
        const _SectionLabel('Theme & accessibility'),
        const SizedBox(height: AppSpacing.xs),
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Theme mode', style: theme.textTheme.titleMedium),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Saved locally on this device only.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                SegmentedButton<ThemeModePreference>(
                  style: ButtonStyle(
                    minimumSize: const WidgetStatePropertyAll<Size>(
                      Size(80, AppSpacing.minTouchTarget),
                    ),
                    textStyle: WidgetStatePropertyAll<TextStyle>(
                      theme.textTheme.labelLarge!,
                    ),
                  ),
                  segments: const [
                    ButtonSegment(
                      value: ThemeModePreference.system,
                      label: Text('System'),
                    ),
                    ButtonSegment(
                      value: ThemeModePreference.light,
                      label: Text('Light'),
                    ),
                    ButtonSegment(
                      value: ThemeModePreference.dark,
                      label: Text('Dark'),
                    ),
                  ],
                  selected: <ThemeModePreference>{prefs.themeMode},
                  onSelectionChanged: (selection) {
                    if (selection.isNotEmpty) {
                      unawaited(c.setThemeMode(selection.first));
                    }
                  },
                ),
                const SizedBox(height: AppSpacing.md),
                Text('Text size', style: theme.textTheme.titleMedium),
                const SizedBox(height: AppSpacing.sm),
                SegmentedButton<TextSizePreference>(
                  style: ButtonStyle(
                    minimumSize: const WidgetStatePropertyAll<Size>(
                      Size(80, AppSpacing.minTouchTarget),
                    ),
                    textStyle: WidgetStatePropertyAll<TextStyle>(
                      theme.textTheme.labelLarge!,
                    ),
                  ),
                  segments: const [
                    ButtonSegment(
                      value: TextSizePreference.standard,
                      label: Text('Standard'),
                    ),
                    ButtonSegment(
                      value: TextSizePreference.large,
                      label: Text('Large'),
                    ),
                    ButtonSegment(
                      value: TextSizePreference.extraLarge,
                      label: Text('XL'),
                    ),
                  ],
                  selected: <TextSizePreference>{prefs.textSize},
                  onSelectionChanged: (selection) {
                    if (selection.isNotEmpty) {
                      unawaited(c.setTextSize(selection.first));
                    }
                  },
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.cardGap),
        Card(
          margin: EdgeInsets.zero,
          child: Column(
            children: [
              SwitchListTile.adaptive(
                secondary: const Icon(AppIcons.settings),
                title: const Text('Reduce motion'),
                subtitle: const Text(
                  'Disables non-essential UI animations on this device.',
                ),
                value: prefs.reduceMotion,
                onChanged: (value) => unawaited(c.setReduceMotion(value)),
              ),
              const Divider(height: 1),
              SwitchListTile.adaptive(
                secondary: const Icon(AppIcons.privacy),
                title: const Text('High contrast'),
                subtitle: const Text(
                  'Strengthens borders and body text weight in light and dark themes.',
                ),
                value: prefs.highContrast,
                onChanged: (value) => unawaited(c.setHighContrast(value)),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.sectionGap),

        // Notifications
        const _SectionLabel('Notifications'),
        const SizedBox(height: AppSpacing.xs),
        Card(
          margin: EdgeInsets.zero,
          child: Column(
            children: [
              SwitchListTile.adaptive(
                secondary: const Icon(AppIcons.info),
                title: const Text('Noise alerts & reminders'),
                subtitle: const Text(AppStrings.settingsNotificationsNotice),
                value: false,
                onChanged: null,
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(AppIcons.privacy),
                title: const Text('Notification permission'),
                subtitle: const Text(
                  'Not requested. No push service, background job or '
                  'notification engagement tracking is included.',
                ),
                trailing: const StatusChip(
                  label: 'Not used',
                  kind: StatusKind.info,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.sectionGap),

        // Permission status
        const _SectionLabel('Permission status'),
        const SizedBox(height: AppSpacing.xs),
        Card(
          margin: EdgeInsets.zero,
          child: Column(
            children: [
              ListTile(
                leading: const Icon(AppIcons.monitor),
                title: const Text('Microphone'),
                subtitle: const Text(
                  'Requested only when you start monitoring.',
                ),
                trailing: StatusChip(
                  label: _microphone.label,
                  kind: _statusKind(_microphone),
                ),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(AppIcons.location),
                title: const Text('Location (optional)'),
                subtitle: const Text(
                  'Requested only when you enable location tagging.',
                ),
                trailing: StatusChip(
                  label: _location.label,
                  kind: _statusKind(_location),
                ),
              ),
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.sm,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppStrings.settingsPermissionsNotice,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Row(
                      children: [
                        Expanded(
                          child: SizedBox(
                            height: AppSpacing.minTouchTarget,
                            child: OutlinedButton.icon(
                              onPressed:
                                  _checkingPermissions ? null : _refreshPermissions,
                              icon: const Icon(AppIcons.refresh),
                              label: const Text('Check status'),
                            ),
                          ),
                        ),
                        if (!_webPreview &&
                            (_microphone.uiState == PermissionUiState.blocked ||
                                _location.uiState ==
                                    PermissionUiState.blocked)) ...[
                          const SizedBox(width: AppSpacing.xs),
                          Expanded(
                            child: SizedBox(
                              height: AppSpacing.minTouchTarget,
                              child: OutlinedButton.icon(
                                onPressed: _openOsSettings,
                                icon: const Icon(AppIcons.settings),
                                label: const Text('Device settings'),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (_permissionError != null) ...[
          const SizedBox(height: AppSpacing.cardGap),
          WarningBanner.danger(
            title: 'Permission status unavailable',
            message: _permissionError!,
            icon: AppIcons.danger,
          ),
        ],
        const SizedBox(height: AppSpacing.sectionGap),

        // Offline availability & bundled guides
        const _SectionLabel('Offline use & guides'),
        const SizedBox(height: AppSpacing.xs),
        const WarningBanner.success(
          title: 'Settings and saved guides work offline',
          message: AppStrings.offlineAvailableNotice,
          icon: AppIcons.verified,
        ),
        const SizedBox(height: AppSpacing.cardGap),
        Card(
          margin: EdgeInsets.zero,
          child: Column(
            children: [
              ListTile(
                leading: const Icon(AppIcons.info),
                title: const Text('Offline guides'),
                subtitle: const Text(
                  'Measurement method, privacy boundaries, reward rules, zone '
                  'information, location privacy and permission help.',
                ),
                trailing: const Icon(AppIcons.chevron),
                onTap: () => _showOfflineGuides(context),
              ),
              const Divider(height: 1),
              const Padding(
                padding: EdgeInsets.all(AppSpacing.md),
                child: WarningBanner.info(
                  title: 'Map tiles & remote data',
                  message: AppStrings.offlineRemoteNotice,
                  icon: AppIcons.map,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.sectionGap),

        // Data management
        const _SectionLabel('Data management'),
        const SizedBox(height: AppSpacing.xs),
        Card(
          margin: EdgeInsets.zero,
          child: SwitchListTile.adaptive(
            secondary: const Icon(AppIcons.map),
            title: const Text('Share anonymized metrics for hotspots'),
            subtitle: const Text(
              'Opt-in only. Prepares broad ~2.2 km area + coarse time-window '
              'aggregates locally (>= 20 samples from >= 3 distinct sessions). '
              'No backend upload exists in this prototype.',
            ),
            value: c.consent.aggregationOptIn,
            onChanged: c.setAggregationOptIn,
          ),
        ),
        const SizedBox(height: AppSpacing.cardGap),
        Card(
          margin: EdgeInsets.zero,
          child: Column(
            children: [
              const ExpansionTile(
                tilePadding: EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.xxs,
                ),
                leading: Icon(AppIcons.privacy),
                title: Text('What remains on this device'),
                children: [
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      0,
                      AppSpacing.md,
                      AppSpacing.md,
                    ),
                    child: Text(
                      AppStrings.settingsOnDeviceList,
                      style: TextStyle(fontSize: 14),
                    ),
                  ),
                ],
              ),
              const Divider(height: 1),
              const ExpansionTile(
                tilePadding: EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.xxs,
                ),
                leading: Icon(AppIcons.info),
                title: Text('What may be shared with a backend'),
                children: [
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      0,
                      AppSpacing.md,
                      AppSpacing.md,
                    ),
                    child: Text(
                      AppStrings.settingsBackendList,
                      style: TextStyle(fontSize: 14),
                    ),
                  ),
                ],
              ),
              const Divider(height: 1),
              ListTile(
                leading: Icon(
                  AppIcons.delete,
                  color: theme.colorScheme.error,
                ),
                title: Text(
                  'Clear local data',
                  style: TextStyle(color: theme.colorScheme.error),
                ),
                subtitle: const Text(
                  'Deletes sessions, reward claims, bookmarks, cached aggregates '
                  'and resets privacy choices. Explains what remains.',
                ),
                trailing: _deleting
                    ? const ExcludeSemantics(
                        child: SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    : const Icon(AppIcons.chevron),
                onTap: _deleting ? null : () => _confirmDelete(context, c),
              ),
            ],
          ),
        ),
        if (_deleting) ...[
          const SizedBox(height: AppSpacing.cardGap),
          const LoadingState(message: 'Clearing local data…', compact: true),
        ],
        const SizedBox(height: AppSpacing.cardGap),
        Card(
          margin: EdgeInsets.zero,
          child: ListTile(
            leading: const Icon(AppIcons.privacy),
            title: const Text('Privacy notice & limitations'),
            subtitle: const Text(
              'How microphone data is handled, what stays on-device, and what '
              'could ever be shared.',
            ),
            trailing: const Icon(AppIcons.chevron),
            onTap: () => _showPrivacy(context),
          ),
        ),
      ],
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Text(
        label,
        style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: Theme.of(context).colorScheme.primary,
            ),
      );
}
