/// Top-level navigation destinations of the HonkLess shell.
enum AppDestination {
  home,
  measure,
  map,
  insights,
  zones,
  rewards,
  history,
  settings,
}

extension AppDestinationX on AppDestination {
  String get title => switch (this) {
        AppDestination.home => 'HonkLess',
        AppDestination.measure => 'Measure noise',
        AppDestination.map => 'Noise hotspots',
        AppDestination.insights => 'Aggregated insights',
        AppDestination.zones => 'No-honking zones',
        AppDestination.rewards => 'Rewards',
        AppDestination.history => 'Session history',
        AppDestination.settings => 'Settings & privacy',
      };

  String get tooltip => switch (this) {
        AppDestination.home => 'HonkLess home',
        AppDestination.measure => 'Measure surrounding noise',
        AppDestination.map => 'View noisy junction areas',
        AppDestination.insights => 'View broad-area hotspot trends',
        AppDestination.zones => 'No-honking zones',
        AppDestination.rewards => 'Quiet driving rewards',
        AppDestination.history => 'Your saved measurement sessions',
        AppDestination.settings => 'Settings and privacy',
      };
}

/// Destinations shown in the persistent bottom bar / navigation rail.
/// Measure and History are reached from Home's navigation rows.
const List<AppDestination> primaryDestinations = <AppDestination>[
  AppDestination.home,
  AppDestination.map,
  AppDestination.zones,
  AppDestination.rewards,
  AppDestination.settings,
];
