import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants/app_icons.dart';
import '../../core/permissions/permission_service.dart';
import '../../core/routing/app_destinations.dart';
import '../../core/services/app_dependencies.dart';
import '../../features/home/presentation/screens/home_screen.dart';
import '../../features/map_hotspots/presentation/screens/aggregated_insights_screen.dart';
import '../../features/map_hotspots/presentation/screens/noise_map_screen.dart';
import '../../features/monitoring/domain/models/noise_session.dart';
import '../../features/monitoring/presentation/controllers/monitoring_controller.dart';
import '../../features/monitoring/presentation/screens/monitoring_screen.dart';
import '../../features/monitoring/presentation/screens/session_history_screen.dart';
import '../../features/rewards/presentation/controllers/rewards_controller.dart';
import '../../features/rewards/presentation/screens/rewards_screen.dart';
import '../../features/settings_privacy/presentation/screens/settings_screen.dart';
import '../../features/zones/presentation/screens/zones_screen.dart';
import 'responsive_navigation.dart';

/// Reliable, back-aware navigation shell with Home as the root.
///
/// Every secondary screen is pushed on top of Home in a small explicit stack,
/// so Android back returns to Home rather than exiting unexpectedly. Switching
/// destination or pressing back always stops an active measurement first, so
/// microphone and location tasks cannot outlive the Measure screen.
class AppShell extends StatefulWidget {
  const AppShell({super.key, this.permissionService});

  final PermissionService? permissionService;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  late final MonitoringController _controller;
  final List<AppDestination> _stack = <AppDestination>[AppDestination.home];
  /// Bumped when user-controlled history changes so cached read-only views
  /// (Home, Noise Map, Rewards) reload their derived summaries.
  int _dataRevision = 0;

  void _onUserDataChanged() {
    if (!mounted) return;
    final deps = context.read<AppDependencies>();
    deps.localHotspotRepository.invalidate();
    unawaited(context.read<RewardsController>().load());
    setState(() => _dataRevision++);
  }

  @override
  void initState() {
    super.initState();
    _controller = context.read<MonitoringController>();
  }

  @override
  void dispose() {
    // Safety net if the shell itself is removed while monitoring is active.
    _controller.cancelLocationTagging();
    if (_controller.hasActiveTasks) {
      unawaited(_controller.stop(reason: SessionEndReason.navigation));
    }
    super.dispose();
  }

  AppDestination get _current => _stack.last;
  bool get _canPopInternally => _stack.length > 1;

  static const List<NavItem> _navItems = <NavItem>[
    NavItem(
      icon: AppIcons.home,
      selectedIcon: AppIcons.homeActive,
      label: 'Home',
      tooltip: 'HonkLess home',
    ),
    NavItem(
      icon: AppIcons.map,
      selectedIcon: AppIcons.mapActive,
      label: 'Noise Map',
      tooltip: 'View noisy junction areas',
    ),
    NavItem(
      icon: AppIcons.zones,
      selectedIcon: AppIcons.zonesActive,
      label: 'Zones',
      tooltip: 'No-honking zones',
    ),
    NavItem(
      icon: AppIcons.rewards,
      selectedIcon: AppIcons.rewardsActive,
      label: 'Rewards',
      tooltip: 'Quiet driving rewards',
    ),
    NavItem(
      icon: AppIcons.settings,
      selectedIcon: AppIcons.settingsActive,
      label: 'Settings',
      tooltip: 'Settings and privacy',
    ),
  ];

  /// Stops microphone, timer and cancels any in-flight coarse location read
  /// before a destination change or back navigation.
  void _stopActiveTasks() {
    _controller.cancelLocationTagging();
    if (_controller.hasActiveTasks) {
      unawaited(_controller.stop(reason: SessionEndReason.navigation));
    }
  }

  void _goHome() {
    _stopActiveTasks();
    if (_current == AppDestination.home) return;
    setState(() => _stack
      ..clear()
      ..add(AppDestination.home));
  }

  void _open(AppDestination destination) {
    _stopActiveTasks();
    if (destination == AppDestination.home) {
      _goHome();
      return;
    }
    if (_current == destination) return;
    setState(() {
      _stack
        ..clear()
        ..add(AppDestination.home)
        ..add(destination);
    });
  }

  void _navigateFromHome(HomeDestination destination) => _open(
        switch (destination) {
          HomeDestination.measureNoise => AppDestination.measure,
          HomeDestination.noiseMap => AppDestination.map,
          HomeDestination.aggregatedInsights => AppDestination.insights,
          HomeDestination.zones => AppDestination.zones,
          HomeDestination.rewards => AppDestination.rewards,
          HomeDestination.history => AppDestination.history,
          HomeDestination.settings => AppDestination.settings,
        },
      );

  void _back() {
    _stopActiveTasks();
    if (!_canPopInternally) return;
    setState(() => _stack.removeLast());
  }

  Widget _screenFor(AppDestination destination) {
    final deps = context.read<AppDependencies>();
    return switch (destination) {
      AppDestination.home => HomeScreen(
          key: ValueKey<int>(_dataRevision),
          onNavigate: _navigateFromHome,
          sessionRepository: deps.sessionRepository,
          permissionService:
              widget.permissionService ?? const PermissionService(),
        ),
      AppDestination.measure => MonitoringScreen(
          permissionService:
              widget.permissionService ?? const PermissionService(),
          onOpenMap: () => _open(AppDestination.map),
        ),
      AppDestination.map => NoiseMapScreen(
          key: ValueKey<int>(_dataRevision),
          demoRepository: deps.demoHotspotRepository,
          summaryCache: deps.mapSummaryCache,
          permissionService:
              widget.permissionService ?? const PermissionService(),
          locationRepository: deps.locationRepository,
          onOpenSettings: () => _open(AppDestination.settings),
          onOpenInsights: () => _open(AppDestination.insights),
        ),
      AppDestination.insights => AggregatedInsightsScreen(
          key: ValueKey<int>(_dataRevision),
          demoRepository: deps.demoInsightsRepository,
          summaryCache: deps.mapSummaryCache,
          onOpenSettings: () => _open(AppDestination.settings),
        ),
      AppDestination.zones => ZonesScreen(
          key: ValueKey<int>(_dataRevision),
          bookmarkRepository: deps.savedZoneRepository,
          guideCache: deps.zoneGuideCache,
          permissionService:
              widget.permissionService ?? const PermissionService(),
          locationRepository: deps.locationRepository,
          onOpenSavedPlaces: () => _open(AppDestination.history),
        ),
      AppDestination.rewards => RewardsScreen(
          key: ValueKey<int>(_dataRevision),
        ),
      AppDestination.history => SessionHistoryScreen(
          repository: deps.sessionRepository,
          bookmarkRepository: deps.savedZoneRepository,
          zoneRepository: deps.zoneRepository,
          guideCache: deps.zoneGuideCache,
          rewardRepository: deps.rewardRepository,
          onDataChanged: _onUserDataChanged,
          onOpenZones: () => _open(AppDestination.zones),
        ),
      AppDestination.settings => SettingsScreen(
          onDataChanged: _onUserDataChanged,
        ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final navIndex = primaryDestinations.indexOf(_current);

    return PopScope<dynamic>(
      canPop: !_canPopInternally,
      onPopInvokedWithResult: (didPop, _) {
        _stopActiveTasks();
        if (!didPop && _canPopInternally) _back();
      },
      child: ResponsiveNavigation(
        appBar: AppBar(
          title: Text(_current.title),
          centerTitle: false,
          leading: _canPopInternally
              ? IconButton(
                  icon: const Icon(AppIcons.back),
                  tooltip: 'Back to home',
                  onPressed: _back,
                )
              : null,
          automaticallyImplyLeading: false,
          actions: [
            if (_canPopInternally)
              IconButton(
                icon: const Icon(AppIcons.home),
                tooltip: 'Go to home',
                onPressed: _goHome,
              ),
          ],
        ),
        body: _screenFor(_current),
        items: _navItems,
        selectedIndex: navIndex < 0 ? 0 : navIndex,
        onDestinationSelected: (i) => _open(primaryDestinations[i]),
      ),
    );
  }
}
