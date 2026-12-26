import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';

import '../../../../core/constants/app_icons.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/constants/app_strings.dart';
import '../../../../core/permissions/permission_service.dart';
import '../../../../core/services/app_dependencies.dart';
import '../../../../core/utils/error_messaging.dart';
import '../../../../shared/widgets/empty_state.dart';
import '../../../../shared/demo/demo_session_content.dart';
import '../../../../shared/widgets/loading_state.dart';
import '../../../../shared/widgets/section_header.dart';
import '../../../../shared/widgets/session_summary_card.dart';
import '../../../../shared/widgets/status_chip.dart';
import '../../../../shared/widgets/warning_banner.dart';
import '../../../monitoring/domain/models/noise_session.dart';
import '../../../monitoring/domain/repositories/noise_session_repository.dart';

/// Destinations reachable from the home screen.
enum HomeDestination {
  measureNoise,
  noiseMap,
  aggregatedInsights,
  zones,
  rewards,
  history,
  settings,
}

/// HonkLess home screen: concise app explanation, clear navigation, live
/// microphone/location permission status, and the latest session summary.
///
/// Status rows are read-only: no OS permission prompt is triggered here.
/// Permissions are requested only when the user opens the related feature.
/// When no real session exists, illustrative demo content is shown with a
/// prominent "Demo" label and notice so it is never mistaken for user data.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.onNavigate,
    this.sessionRepository,
    this.permissionService = const PermissionService(),
  });

  final void Function(HomeDestination destination) onNavigate;
  final NoiseSessionRepository? sessionRepository;
  final PermissionService permissionService;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  PermissionSnapshot? _permissions;
  NoiseSession? _latestSession;
  bool _loading = true;
  String? _sessionError;

  NoiseSessionRepository get _repository =>
      widget.sessionRepository ??
      context.read<AppDependencies>().sessionRepository;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _sessionError = null;
    });
    PermissionSnapshot? permissions;
    String? permissionsError;
    try {
      permissions = await widget.permissionService.snapshot();
    } catch (error) {
      // Never fabricate a granted or denied state.
      permissionsError = 'Permission status unavailable: $error. '
          'Open Settings to check permissions on this device.';
    }
    List<NoiseSession> sessions = const [];
    String? sessionsError;
    try {
      sessions = await _repository.getRecentSessions(limit: 1);
    } catch (error) {
      sessionsError = ErrorMessaging.dataLoad('your latest session', error);
    }
    if (!mounted) return;
    setState(() {
      _permissions = permissions;
      _latestSession = sessions.isEmpty ? null : sessions.first;
      final loadErrors = [
        if (sessionsError != null) sessionsError,
        if (permissionsError != null) permissionsError,
      ];
      _sessionError = loadErrors.isEmpty ? null : loadErrors.join(' ');
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final permissions = _permissions;

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.screenPadding),
      children: [
        const SectionHeader(
          title: 'Welcome to HonkLess',
          subtitle: AppStrings.homeIntro,
        ),
        const SizedBox(height: AppSpacing.cardGap),
        const WarningBanner.info(
          title: 'Estimate only',
          message: AppStrings.measurementDisclaimer,
          icon: AppIcons.info,
        ),
        const SizedBox(height: AppSpacing.sectionGap),
        SectionHeader(
          title: 'Navigate',
          subtitle: 'Measure noise, explore hotspots, insights, rewards, '
              'history and settings.',
        ),
        Card(
          margin: EdgeInsets.zero,
          child: Column(
            children: [
              _NavRow(
                icon: AppIcons.monitorActive,
                title: 'Measure noise',
                subtitle: 'Start the live microphone estimate',
                onTap: () => widget.onNavigate(HomeDestination.measureNoise),
              ),
              const Divider(height: 1),
              _NavRow(
                icon: AppIcons.map,
                title: 'Noise map',
                subtitle: 'Aggregated noisy junction areas',
                onTap: () => widget.onNavigate(HomeDestination.noiseMap),
              ),
              const Divider(height: 1),
              _NavRow(
                icon: AppIcons.history,
                title: 'Aggregated insights',
                subtitle: 'Broad-area trends, sample counts and coverage',
                onTap: () =>
                    widget.onNavigate(HomeDestination.aggregatedInsights),
              ),
              const Divider(height: 1),
              _NavRow(
                icon: AppIcons.zones,
                title: 'No-honking zones',
                subtitle: 'Verified zone information',
                onTap: () => widget.onNavigate(HomeDestination.zones),
              ),
              const Divider(height: 1),
              _NavRow(
                icon: AppIcons.rewardsActive,
                title: 'Rewards',
                subtitle: 'Points, tiers and transparent rules',
                onTap: () => widget.onNavigate(HomeDestination.rewards),
              ),
              const Divider(height: 1),
              _NavRow(
                icon: AppIcons.history,
                title: 'History',
                subtitle: 'Your saved measurement sessions',
                onTap: () => widget.onNavigate(HomeDestination.history),
              ),
              const Divider(height: 1),
              _NavRow(
                icon: AppIcons.settings,
                title: 'Settings & privacy',
                subtitle: 'Permissions, consent and local data',
                onTap: () => widget.onNavigate(HomeDestination.settings),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.sectionGap),
        SectionHeader(
          title: 'Permission status',
          subtitle: 'Read-only here; prompts appear only when you open the related feature.',
        ),
        Card(
          margin: EdgeInsets.zero,
          child: Column(
            children: [
              _PermissionRow(
                icon: AppIcons.monitorActive,
                title: 'Microphone',
                status: permissions?.microphone,
                statusUnavailable: permissions == null,
                hint: 'Required only when you start measuring noise',
              ),
              const Divider(height: 1),
              _PermissionRow(
                icon: AppIcons.location,
                title: 'Location',
                status: permissions?.location,
                statusUnavailable: permissions == null,
                hint: 'Optional coarse area — enable in Measure noise',
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.sectionGap),
        SectionHeader(
          title: 'Latest session',
          subtitle: 'A quick look at your most recent completed session.',
        ),
        const SizedBox(height: AppSpacing.cardGap),
        if (_loading)
          const LoadingState(message: 'Loading your latest session…')
        else if (_sessionError != null)
          Card(
            margin: EdgeInsets.zero,
            child: SizedBox(
              height: 260,
              child: EmptyState(
                icon: AppIcons.danger,
                title: 'Latest session and/or status unavailable',
                message: _sessionError!,
                actionLabel: 'Try again',
                onAction: _load,
              ),
            ),
          )
        else if (_latestSession != null)
          SessionSummaryCard(session: _latestSession!, title: 'Latest session')
        else ...[
          const WarningBanner.info(
            title: AppStrings.demoLabel,
            message: AppStrings.demoNotice,
            icon: AppIcons.info,
          ),
          const SizedBox(height: AppSpacing.cardGap),
          SessionSummaryCard(
            session: DemoSessionContent.demoSession,
            isDemo: true,
          ),
        ],
      ],
    );
  }
}

class _NavRow extends StatelessWidget {
  const _NavRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListTile(
      leading: Icon(icon, color: theme.colorScheme.primary),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: const Icon(AppIcons.chevron),
      onTap: onTap,
    );
  }
}

class _PermissionRow extends StatelessWidget {
  const _PermissionRow({
    required this.icon,
    required this.title,
    required this.status,
    required this.statusUnavailable,
    required this.hint,
  });

  final IconData icon;
  final String title;
  final PermissionStatus? status;
  final bool statusUnavailable;
  final String hint;

  @override
  Widget build(BuildContext context) {
    final uiState = status?.uiState ?? PermissionUiState.unavailable;
    final label = status == null
        ? statusUnavailable
            ? 'Unavailable'
            : 'Checking…'
        : status!.label;
    return ListTile(
      leading: Icon(icon),
      title: Text(title),
      subtitle: Text(
        uiState == PermissionUiState.blocked
            ? '$label · Enable in device settings'
            : '$label · $hint',
      ),
      trailing: StatusChip(
        label: label,
        kind: switch (uiState) {
          PermissionUiState.granted => StatusKind.verified,
          PermissionUiState.needsRequest => StatusKind.info,
          PermissionUiState.blocked => StatusKind.rejected,
          PermissionUiState.unavailable => StatusKind.pending,
        },
      ),
    );
  }
}
