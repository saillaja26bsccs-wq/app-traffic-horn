import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';

import '../../../../core/constants/app_icons.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/constants/app_strings.dart';
import '../../../../core/permissions/permission_service.dart';
import '../../../../features/settings_privacy/presentation/controllers/settings_controller.dart';
import '../../../../shared/widgets/loading_state.dart';
import '../../../../shared/widgets/metric_card.dart';
import '../../../../shared/widgets/noise_band_badge.dart';
import '../../../../shared/widgets/sample_trend_chart.dart';
import '../../../../shared/widgets/section_header.dart';
import '../../../../shared/widgets/session_summary_card.dart';
import '../../../../shared/widgets/status_chip.dart';
import '../../../../shared/widgets/warning_banner.dart';
import '../../domain/models/noise_reading.dart';
import '../../domain/models/noise_session.dart';
import '../../domain/models/relative_noise_estimate.dart';
import '../../domain/services/monitoring_services.dart';
import '../controllers/monitoring_controller.dart';

/// Live measurement screen with Start, Pause, Resume and Stop controls,
/// elapsed monitored time, an explicitly labelled estimated noise level,
/// and a sample trend visualization while a session is active.
///
/// OS permissions are requested ONLY on explicit user action here:
/// - Microphone: when tapping "Start monitoring".
/// - Location: when tapping "Enable location" for the optional coarse area.
/// Reading status on open never triggers a permission prompt.
class MonitoringScreen extends StatefulWidget {
  const MonitoringScreen({
    super.key,
    this.permissionService = const PermissionService(),
    this.onOpenMap,
  });

  final PermissionService permissionService;
  final VoidCallback? onOpenMap;

  @override
  State<MonitoringScreen> createState() => _MonitoringScreenState();
}

class _MonitoringScreenState extends State<MonitoringScreen> {
  late final MonitoringController _controller;
  PermissionSnapshot? _permissions;
  String? _microphoneNotice;
  String? _locationNotice;
  bool _requestingMicrophone = false;
  bool _requestingLocation = false;

  @override
  void initState() {
    super.initState();
    _controller = context.read<MonitoringController>();
    _refreshPermissions();
  }

  @override
  void dispose() {
    // Safety net: leaving this screen via any route must not leave the
    // microphone, elapsed timer or coarse-location read running.
    _controller.cancelLocationTagging();
    if (_controller.hasActiveTasks) {
      unawaited(_controller.stop(reason: SessionEndReason.navigation));
    }
    super.dispose();
  }

  Future<void> _refreshPermissions() async {
    PermissionSnapshot snapshot;
    try {
      snapshot = await widget.permissionService.snapshot();
    } catch (error) {
      if (!mounted) return;
      _controller.setLocationTaggingEnabled(false);
      setState(() => _locationNotice =
          '${AppStrings.locationUnavailable} ($error)');
      return;
    }
    if (!mounted) return;
    final declined = context.read<SettingsController>().consent.locationDeclined;
    _controller.setLocationTaggingEnabled(
      !declined && snapshot.location.uiState == PermissionUiState.granted,
    );
    setState(() => _permissions = snapshot);
  }

  /// Starts monitoring; the microphone service itself requests permission at
  /// this point of use before opening any capture stream.
  Future<void> _start(MonitoringController controller) async {
    if (_requestingMicrophone || controller.isActive) return;
    setState(() {
      _requestingMicrophone = true;
      _microphoneNotice = null;
    });
    MicrophoneAccessResult result;
    try {
      result = await controller.start();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _requestingMicrophone = false;
        _microphoneNotice = '${AppStrings.microphoneStartFailed} ($error)';
      });
      await _refreshPermissions();
      return;
    }
    if (!mounted) return;
    setState(() => _requestingMicrophone = false);
    if (result != MicrophoneAccessResult.started) {
      setState(() => _microphoneNotice =
          controller.lastMicrophoneError ?? _microphoneMessage(result));
      await _refreshPermissions();
      return;
    }
    await _refreshPermissions();
  }

  Future<void> _resume(MonitoringController controller) async {
    if (controller.status != MonitoringStatus.paused) return;
    setState(() => _microphoneNotice = null);
    MicrophoneAccessResult result;
    try {
      result = await controller.resume();
    } catch (error) {
      if (!mounted) return;
      setState(() => _microphoneNotice =
          '${AppStrings.microphoneStartFailed} ($error)');
      await _refreshPermissions();
      return;
    }
    if (!mounted || result == MicrophoneAccessResult.started) return;
    setState(() => _microphoneNotice =
        controller.lastMicrophoneError ?? _microphoneMessage(result));
    await _refreshPermissions();
  }

  String _microphoneMessage(MicrophoneAccessResult result) => switch (result) {
        MicrophoneAccessResult.blocked => AppStrings.microphoneBlocked,
        MicrophoneAccessResult.unavailable => AppStrings.microphoneUnavailable,
        MicrophoneAccessResult.denied => AppStrings.microphoneDenied,
        MicrophoneAccessResult.started => '',
      };

  /// Point-of-use location permission request, triggered only by the user
  /// tapping "Enable location". Never called on startup or during measurement.
  Future<void> _enableLocation() async {
    setState(() {
      _requestingLocation = true;
      _locationNotice = null;
    });
    PermissionStatus status;
    try {
      status = await widget.permissionService.requestLocation();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _requestingLocation = false;
        _locationNotice = '${AppStrings.locationUnavailable} ($error)';
      });
      await _refreshPermissions();
      return;
    }
    if (!mounted) return;
    final state = status.uiState;
    final settings = context.read<SettingsController>();
    await settings.setLocationDeclined(state != PermissionUiState.granted);
    if (!mounted) return;
    setState(() {
      _requestingLocation = false;
      _locationNotice = switch (state) {
        PermissionUiState.granted => null,
        PermissionUiState.blocked =>
          widget.permissionService.lastWebError ?? AppStrings.locationBlocked,
        PermissionUiState.unavailable =>
          widget.permissionService.lastWebError ?? AppStrings.locationUnavailable,
        PermissionUiState.needsRequest =>
          widget.permissionService.lastWebError ?? AppStrings.locationDenied,
      };
    });
    await _refreshPermissions();
  }

  /// Explicit opt-out: stops coarse-area tagging of future completed sessions.
  Future<void> _disableLocation() async {
    final settings = context.read<SettingsController>();
    _controller.setLocationTaggingEnabled(false);
    await settings.setLocationDeclined(true);
    if (mounted) await _refreshPermissions();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.watch<MonitoringController>();
    // Rebuild this screen only when the onboarding location-decline flag
    // changes; other settings changes do not affect live monitoring UI.
    final locationDeclined = context.select<SettingsController, bool>(
      (settings) => settings.consent.locationDeclined,
    );
    final theme = Theme.of(context);
    final band = NoiseBandX.fromDb(c.currentDb);
    final locationState = _permissions?.location.uiState;
    final locationLabel = locationState == null
        ? 'Checking…'
        : _permissions!.location.label;
    final microphoneBlocked =
        _permissions?.microphone.uiState == PermissionUiState.blocked;
    final locationBlocked = locationState == PermissionUiState.blocked;
    final elapsedLabel = _formatElapsed(c.elapsed);

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.screenPadding),
      children: [
        const SectionHeader(
          title: 'Live noise monitor',
          subtitle: 'Estimate surrounding traffic and horn noise using your microphone.',
        ),
        const SizedBox(height: AppSpacing.cardGap),
        WarningBanner.info(
          title: 'Estimate only — varies by phone and environment',
          message: AppStrings.measurementDisclaimer,
          icon: AppIcons.info,
        ),
        const SizedBox(height: AppSpacing.cardGap),
        const WarningBanner.info(
          title: 'Your audio stays on this device',
          message: AppStrings.audioPrivacyNotice,
          icon: AppIcons.info,
        ),
        if (_permissions == null) ...[
          const SizedBox(height: AppSpacing.cardGap),
          const LoadingState(message: 'Checking permissions…', compact: true),
        ],
        if (_microphoneNotice != null) ...[
          const SizedBox(height: AppSpacing.cardGap),
          WarningBanner.danger(
            title: 'Microphone permission',
            message: _microphoneNotice!,
            icon: AppIcons.danger,
          ),
          if (microphoneBlocked && !kIsWeb)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: widget.permissionService.openSettings,
                icon: const Icon(AppIcons.settings),
                label: const Text('Open device settings'),
              ),
            ),
        ],
        if (c.interruptionNotice != null) ...[
          const SizedBox(height: AppSpacing.cardGap),
          WarningBanner.warning(
            title: 'Session ended early or failed to save',
            message: c.interruptionNotice!,
            icon: AppIcons.warning,
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: c.clearInterruptionNotice,
              icon: const Icon(AppIcons.close),
              label: const Text('Dismiss'),
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.sectionGap),
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        AppStrings.measurementEstimateLabel,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    StatusChip(
                      label: switch (c.status) {
                        MonitoringStatus.running => 'Active',
                        MonitoringStatus.paused => 'Paused',
                        MonitoringStatus.idle => 'Stopped',
                      },
                      kind: switch (c.status) {
                        MonitoringStatus.running => StatusKind.verified,
                        MonitoringStatus.paused => StatusKind.pending,
                        MonitoringStatus.idle => StatusKind.info,
                      },
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                Semantics(
                  label: '${AppStrings.measurementEstimateLabel} '
                      '${c.currentDb.toStringAsFixed(1)} dB relative, ${band.label}. '
                      '${AppStrings.measurementEstimateCaption}.',
                  child: ExcludeSemantics(
                    child: Text(
                      '${c.currentDb.toStringAsFixed(1)} dB rel.',
                      style: theme.textTheme.displaySmall,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.xxs),
                _LiveLevelBar(
                  db: c.currentDb,
                  active: c.isMicrophoneActive,
                  band: band,
                ),
                const SizedBox(height: AppSpacing.xxs),
                Text(
                  '${AppStrings.measurementEstimateCaption} · ${c.sampleCount} samples',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  children: [
                    StatusChip(
                      label: c.isMicrophoneActive
                          ? 'Microphone active'
                          : 'Microphone inactive',
                      kind: c.isMicrophoneActive
                          ? StatusKind.verified
                          : StatusKind.info,
                    ),
                    NoiseBandBadge(band: band),
                    StatusChip(
                      label: c.confidence?.label ?? 'Awaiting samples',
                      kind: switch (c.confidence) {
                        MeasurementConfidence.good ||
                        MeasurementConfidence.moderate =>
                          StatusKind.info,
                        MeasurementConfidence.limited || null =>
                          StatusKind.pending,
                      },
                    ),
                    Semantics(
                      label: 'Elapsed monitored time $elapsedLabel',
                      child: ExcludeSemantics(
                        child: StatusChip(
                          label: 'Elapsed $elapsedLabel',
                          kind: StatusKind.info,
                        ),
                      ),
                    ),
                    if (c.pausedDuration > Duration.zero)
                      StatusChip(
                        label: 'Paused ${_formatElapsed(c.pausedDuration)}',
                        kind: StatusKind.pending,
                      ),
                  ],
                ),
                if (c.confidence != null) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    c.confidence!.explanation,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
                const SizedBox(height: AppSpacing.lg),
                LayoutBuilder(builder: (context, constraints) {
                  final wide = constraints.maxWidth > 520;
                  final cards = [
                    MetricCard(
                      label: 'Elapsed',
                      value: elapsedLabel,
                      semanticValue: 'elapsed monitored time $elapsedLabel',
                      icon: AppIcons.history,
                    ),
                    MetricCard(
                      label: 'Relative average',
                      value: '${c.averageDb.toStringAsFixed(1)} dB rel.',
                      semanticValue:
                          '${c.averageDb.toStringAsFixed(1)} dB relative average estimate',
                      icon: AppIcons.monitorActive,
                    ),
                    MetricCard(
                      label: 'Relative peak',
                      value: '${c.peakDb.toStringAsFixed(1)} dB rel.',
                      semanticValue:
                          '${c.peakDb.toStringAsFixed(1)} dB relative peak estimate',
                      icon: AppIcons.warning,
                    ),
                    MetricCard(
                      label: 'Horn events',
                      value: '${c.hornCount}',
                      icon: AppIcons.zonesActive,
                    ),
                  ];
                  if (wide) {
                    return Row(
                      children: [
                        for (int i = 0; i < cards.length; i++) ...[
                          Expanded(child: cards[i]),
                          if (i != cards.length - 1)
                            const SizedBox(width: AppSpacing.cardGap),
                        ],
                      ],
                    );
                  }
                  return Column(
                    children: [
                      for (int i = 0; i < cards.length; i++) ...[
                        cards[i],
                        if (i != cards.length - 1)
                          const SizedBox(height: AppSpacing.cardGap),
                      ],
                    ],
                  );
                }),
                const SizedBox(height: AppSpacing.lg),
                // Rebuild controls only when session state or the permission
                // request changes, not on every 1 Hz dB/elapsed update.
                Selector<MonitoringController, (MonitoringStatus, bool)>(
                  selector: (_, controller) =>
                      (controller.status, _requestingMicrophone),
                  builder: (context, state, _) => _Controls(
                    status: state.$1,
                    requestingMicrophone: state.$2,
                    onStart: () => _start(context.read<MonitoringController>()),
                    onPause: context.read<MonitoringController>().pause,
                    onResume: () =>
                        _resume(context.read<MonitoringController>()),
                    onStop: context.read<MonitoringController>().stop,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  c.isActive
                      ? 'Microphone is used only while monitoring is running. '
                          'Stop, navigating away, or backgrounding the app releases it '
                          'and saves a numeric summary locally.'
                      : 'Microphone is requested only when you tap Start or Resume '
                          'and released on Stop, navigation or app backgrounding.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
        if (c.isActive && c.limitations.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.cardGap),
          WarningBanner.info(
            title: 'Reading limitations',
            message: c.limitations
                .map((limitation) => '• ${limitation.description}')
                .join('  '),
            icon: AppIcons.info,
          ),
        ],
        const SizedBox(height: AppSpacing.sectionGap),
        WarningBanner.info(
          title: 'How this estimate is calculated',
          message: AppStrings.measurementMethodSummary,
          icon: AppIcons.info,
        ),
        if (!c.isActive && c.lastSession != null) ...[
          const SizedBox(height: AppSpacing.sectionGap),
          SessionSummaryCard(
            session: c.lastSession!,
            title: 'Last saved session',
          ),
        ],
        if (c.isActive) ...[
          const SizedBox(height: AppSpacing.sectionGap),
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          c.isMonitoring
                              ? 'Live sample trend'
                              : 'Paused sample trend',
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                      StatusChip(
                        label: c.isMonitoring ? 'Live' : 'Paused',
                        kind: c.isMonitoring
                            ? StatusKind.verified
                            : StatusKind.pending,
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  RepaintBoundary(
                    child: SampleTrendChart(
                      samples: c.trend,
                      isLive: c.isMonitoring,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'Smoothed relative dB samples from this session '
                    '(2-second exponential moving average). Guides at 55 / 70 / 85 are '
                    'uncalibrated relative bands; values vary by phone and environment.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.sectionGap),
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      AppIcons.location,
                      color: theme.colorScheme.primary,
                      size: AppSpacing.iconStandard,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Expanded(
                      child: Text(
                        'Broad map area tag (optional)',
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xxs),
                Text(
                  'Adds a broad ~2.2 km area to completed sessions only, after checking location permission. '
                  'Precise coordinates, continuous routes, home/work locations and travel histories are never stored or shared.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    StatusChip(
                      label: locationLabel,
                      kind: switch (locationState) {
                        PermissionUiState.granted => StatusKind.verified,
                        PermissionUiState.blocked => StatusKind.rejected,
                        PermissionUiState.needsRequest => StatusKind.info,
                        null || PermissionUiState.unavailable =>
                          StatusKind.pending,
                      },
                    ),
                    StatusChip(
                      label: c.locationTaggingEnabled
                          ? 'Area tagging on'
                          : 'Area tagging off',
                      kind: c.locationTaggingEnabled
                          ? StatusKind.verified
                          : StatusKind.info,
                    ),
                    TextButton.icon(
                      onPressed: _requestingLocation
                          ? null
                          : c.locationTaggingEnabled
                              ? _disableLocation
                              : _enableLocation,
                      icon: Icon(
                        c.locationTaggingEnabled
                            ? AppIcons.locationOff
                            : AppIcons.location,
                      ),
                      label: Text(
                        _requestingLocation
                            ? 'Requesting…'
                            : c.locationTaggingEnabled
                                ? 'Turn off area tag'
                                : 'Enable location',
                      ),
                    ),
                  ],
                ),
                if (locationDeclined &&
                    locationState != PermissionUiState.granted) ...[
                  const SizedBox(height: AppSpacing.xxs),
                  Text(
                    'You chose "Continue without location" during onboarding. Measuring still works without it.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (c.isLocationTaggingInFlight) ...[
          const SizedBox(height: AppSpacing.cardGap),
          const WarningBanner.info(
            title: 'Adding optional broad area tag',
            message: 'Reading one low-accuracy location check for this '
                'completed session. No continuous tracking; precise coordinates '
                'are discarded after quantization.',
            icon: AppIcons.location,
          ),
          Align(
            alignment: Alignment.centerRight,
            child: SizedBox(
              height: AppSpacing.minTouchTarget,
              child: TextButton.icon(
                onPressed: () => c.cancelLocationTagging(showNotice: true),
                icon: const Icon(AppIcons.locationOff),
                label: const Text('Cancel area tag'),
              ),
            ),
          ),
        ],
        if (c.locationTaggingNotice != null) ...[
          const SizedBox(height: AppSpacing.cardGap),
          WarningBanner.info(
            title: 'Optional broad area tag',
            message: c.locationTaggingNotice!,
            icon: AppIcons.locationOff,
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: c.clearLocationTaggingNotice,
              icon: const Icon(AppIcons.close),
              label: const Text('Dismiss'),
            ),
          ),
        ],
        if (_locationNotice != null) ...[
          const SizedBox(height: AppSpacing.cardGap),
          WarningBanner.warning(
            title: 'Location not available or not granted',
            message: _locationNotice!,
            icon: AppIcons.locationOff,
          ),
          if (locationBlocked && !kIsWeb)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: widget.permissionService.openSettings,
                icon: const Icon(AppIcons.settings),
                label: const Text('Open device settings'),
              ),
            ),
        ],
        if (widget.onOpenMap != null) ...[
          const SizedBox(height: AppSpacing.cardGap),
          SizedBox(
            height: AppSpacing.minTouchTarget,
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: widget.onOpenMap,
              icon: const Icon(AppIcons.map),
              label: const Text('Open noise map'),
            ),
          ),
        ],
      ],
    );
  }

  static String _formatElapsed(Duration value) {
    final hours = value.inHours;
    final minutes = value.inMinutes.remainder(60);
    final seconds = value.inSeconds.remainder(60);
    final mmss = '${_two(minutes)}:${_two(seconds)}';
    return hours > 0 ? '$hours:$mmss' : mmss;
  }

  static String _two(int value) => value.toString().padLeft(2, '0');
}

/// Real-time visual level bar driven exclusively by live microphone estimates
/// (mapped from relative range 30–110 dB rel. to 0–100%).
class _LiveLevelBar extends StatelessWidget {
  const _LiveLevelBar({
    required this.db,
    required this.active,
    required this.band,
  });

  final double db;
  final bool active;
  final NoiseBand band;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fraction = active && db > 0
        ? ((db - 30.0) / 80.0).clamp(0.03, 1.0)
        : 0.0;
    final color = switch (band) {
      NoiseBand.quiet => Colors.green.shade600,
      NoiseBand.moderate => Colors.amber.shade700,
      NoiseBand.loud => Colors.deepOrange.shade600,
      NoiseBand.veryLoud => theme.colorScheme.error,
    };

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Column(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Container(
              height: 12,
              width: double.infinity,
              color: theme.colorScheme.surfaceContainerHighest,
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: fraction,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  color: active ? color : theme.colorScheme.outlineVariant,
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('30', style: theme.textTheme.labelSmall),
              Text(
                active ? 'Live microphone level' : 'Tap Start to read live mic',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              Text('110 dB rel.', style: theme.textTheme.labelSmall),
            ],
          ),
        ],
      ),
    );
  }
}

/// Start / Pause / Resume / Stop control cluster.
///
/// Stop is always available while a session is active or paused and is styled
/// with the error color so ending the session is unmistakable.
class _Controls extends StatelessWidget {
  const _Controls({
    required this.status,
    required this.requestingMicrophone,
    required this.onStart,
    required this.onPause,
    required this.onResume,
    required this.onStop,
  });

  final MonitoringStatus status;
  final bool requestingMicrophone;
  final VoidCallback onStart;
  final VoidCallback onPause;
  final VoidCallback onResume;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final stopStyle = FilledButton.styleFrom(
      backgroundColor: theme.colorScheme.error,
      foregroundColor: theme.colorScheme.onError,
    );

    if (status == MonitoringStatus.idle) {
      return SizedBox(
        width: double.infinity,
        child: FilledButton.icon(
          onPressed: requestingMicrophone ? null : onStart,
          icon: const Icon(AppIcons.start),
          label: Text(
            requestingMicrophone ? 'Requesting microphone…' : 'Start monitoring',
          ),
        ),
      );
    }

    return Row(
      children: [
        Expanded(
          child: status == MonitoringStatus.running
              ? FilledButton.tonalIcon(
                  onPressed: onPause,
                  icon: const Icon(AppIcons.pause),
                  label: const Text('Pause'),
                )
              : FilledButton.icon(
                  onPressed: onResume,
                  icon: const Icon(AppIcons.start),
                  label: const Text('Resume'),
                ),
        ),
        const SizedBox(width: AppSpacing.cardGap),
        Expanded(
          child: FilledButton.icon(
            style: stopStyle,
            onPressed: onStop,
            icon: const Icon(AppIcons.stop),
            label: const Text('Stop'),
          ),
        ),
      ],
    );
  }
}
