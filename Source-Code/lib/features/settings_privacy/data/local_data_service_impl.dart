import '../../../core/services/local_storage.dart';
import '../domain/models/privacy_models.dart';

/// Deletes all locally stored user records (sessions, reward claims, saved-place
/// bookmarks, aggregate caches) and resets privacy consent choices, while
/// keeping the onboarding-completed flag, OS permission grants and local
/// theme/accessibility preferences so the app does not re-onboard or lose
/// display settings.
class LocalDataServiceImpl implements LocalDataService {
  const LocalDataServiceImpl({
    required LocalDatabase database,
    required ConsentRepository consent,
  })  : _database = database,
        _consent = consent;

  final LocalDatabase _database;
  final ConsentRepository _consent;

  @override
  Future<void> deleteAllLocalData() async {
    final current = await _consent.load();
    await _database.clear();
    await _consent.save(
      current.copyWith(
        microphoneExplained: false,
        locationExplained: false,
        locationDeclined: false,
        aggregationOptIn: false,
      ),
    );
  }
}
