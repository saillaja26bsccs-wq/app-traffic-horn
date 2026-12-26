import '../permissions/permission_service.dart';
import '../../features/location/data/default_area_cell_mapper.dart';
import 'offline_cache.dart';
import '../../features/location/data/location_repository_factory.dart';
import '../../features/location/domain/repositories/location_repository.dart';
import '../../features/location/domain/services/location_tagging_service.dart';
import '../../features/map_hotspots/data/demo_hotspot_repository.dart';
import '../../features/map_hotspots/data/demo_insights_repository.dart';
import '../../features/map_hotspots/data/local_hotspot_repository.dart';
import '../../features/map_hotspots/data/map_summary_cache.dart';
import '../../features/map_hotspots/domain/repositories/hotspot_repository.dart';
import '../../features/monitoring/data/local_noise_session_repository.dart';
import '../../features/monitoring/data/noise_meter_factory.dart';
import '../../features/monitoring/domain/repositories/noise_session_repository.dart';
import '../../features/monitoring/domain/services/monitoring_services.dart';
import '../../features/rewards/data/local_reward_repository.dart';
import '../../features/rewards/domain/models/reward_provider_status.dart';
import '../../features/rewards/domain/repositories/reward_repository.dart';
import '../../features/zones/data/local_saved_zone_repository.dart';
import '../../features/rewards/domain/services/reward_claim_service.dart';
import '../../features/settings_privacy/data/local_data_service_impl.dart';
import '../../features/settings_privacy/data/shared_prefs_consent_repository.dart';
import '../../features/settings_privacy/data/shared_prefs_preferences_repository.dart';
import '../../features/settings_privacy/domain/models/app_preferences.dart';
import '../../features/settings_privacy/domain/models/privacy_models.dart';
import '../../features/zones/data/seed_zone_repository.dart';
import '../../features/zones/data/zone_guide_cache.dart';
import '../../features/zones/domain/repositories/saved_zone_repository.dart';
import '../../features/zones/domain/repositories/zone_repository.dart';
import 'local_storage.dart';
import 'local_storage_factory.dart';
import 'seed_asset_loader.dart';

/// Explicit composition root.
///
/// Concrete platform implementations are chosen once here via conditional
/// imports; widgets and domain code depend only on interfaces. Passing a
/// [LocalDatabase] override enables deterministic widget/integration tests.
class AppDependencies {
  AppDependencies({LocalDatabase? database, SeedAssetLoader? seedLoader})
      : database = database ?? createLocalDatabase(),
        seedLoader = seedLoader ?? const AssetBundleSeedLoader();

  final LocalDatabase database;
  final SeedAssetLoader seedLoader;

  // Platform adapters (native plugin on mobile, preview stub on web).
  late final PermissionService permissionService = const PermissionService();
  late final NoiseMeterService noiseMeterService = createNoiseMeterService();
  late final LocationRepository locationRepository = createLocationRepository();
  late final AreaCellMapper areaCellMapper = const DefaultAreaCellMapper();
  late final LocationTaggingService locationTaggingService =
      LocationTaggingService(
    permissions: permissionService,
    repository: locationRepository,
    mapper: areaCellMapper,
  );

  // Offline-first repositories.
  late final UserDataSessionRepository sessionRepository =
      LocalNoiseSessionRepository(database);
  late final UserDataRewardRepository rewardRepository =
      LocalRewardRepository(database);
  late final RewardClaimService rewardClaimService = RewardClaimService(
    rewardRepository,
    sessionRepository: sessionRepository,
  );
  /// No approved external reward provider is integrated in the prototype.
  late final RewardProviderStatus rewardProviderStatus =
      RewardProviderStatus.prototype;
  late final ConsentRepository consentRepository =
      SharedPrefsConsentRepository();
  late final PreferencesRepository preferencesRepository =
      SharedPrefsPreferencesRepository();
  late final LocalDataService localDataService = LocalDataServiceImpl(
    database: database,
    consent: consentRepository,
  );
  late final LocalHotspotRepository localHotspotRepository =
      LocalHotspotRepository(sessionRepository);
  late final HotspotRepository hotspotRepository = localHotspotRepository;
  late final HotspotRepository demoHotspotRepository =
      const DemoHotspotRepository();
  late final HotspotRepository demoInsightsRepository =
      const DemoInsightsRepository();
  late final ZoneRepository zoneRepository = SeedZoneRepository(seedLoader);
  late final SavedZoneRepository savedZoneRepository =
      LocalSavedZoneRepository(database);

  // Local offline caches for previously loaded map summaries and zone guides.
  late final OfflineCache offlineCache = LocalOfflineCache(database);
  late final MapSummaryCache mapSummaryCache = MapSummaryCache(offlineCache);
  late final ZoneGuideCache zoneGuideCache = ZoneGuideCache(offlineCache);

  Future<void> initialize() => database.initialize();
}
