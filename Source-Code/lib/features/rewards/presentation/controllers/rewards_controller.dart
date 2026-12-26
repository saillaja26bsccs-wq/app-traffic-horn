import 'package:flutter/foundation.dart';

import '../../../../core/services/in_memory_local_storage.dart';
import '../../../../core/utils/error_messaging.dart';
import '../../../monitoring/domain/models/noise_session.dart';
import '../../data/local_reward_repository.dart';
import '../../domain/models/reward_calculation.dart';
import '../../domain/models/reward_models.dart';
import '../../domain/models/reward_provider_status.dart';
import '../../domain/repositories/reward_repository.dart';
import '../../domain/services/reward_calculation_service.dart';
import '../../domain/services/reward_claim_service.dart';

class RewardsController extends ChangeNotifier {
  RewardsController({
    RewardRepository? repository,
    RewardClaimService? claimService,
    RewardProviderStatus providerStatus = RewardProviderStatus.prototype,
  }) : this._(
          repository ?? LocalRewardRepository(InMemoryLocalDatabase()),
          claimService,
          providerStatus,
        );

  RewardsController._(
    RewardRepository repository,
    RewardClaimService? claimService,
    this._providerStatus,
  )   : _repository = repository,
        _claimService = claimService ?? RewardClaimService(repository);

  final RewardRepository _repository;
  final RewardClaimService _claimService;
  final RewardProviderStatus _providerStatus;

  RewardProviderStatus get providerStatus => _providerStatus;

  RewardProfile profile = const RewardProfile(totalPoints: 0, tier: 'Bronze');
  final List<RewardTransaction> history = [];

  /// UI states for loading, exact errors, and retry.
  bool loading = true;
  bool hasLoaded = false;
  String? error;

  /// Last transparent calculation and exact storage error (if any).
  RewardClaimResult? lastClaimResult;
  String? claimError;

  int get earnedSessionCount =>
      history.where((entry) => entry.breakdown.eligible).length;

  Future<void> load() async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      final loadedHistory = await _repository.getHistory();
      final loadedProfile = await _repository.getProfile();
      history
        ..clear()
        ..addAll(loadedHistory);
      profile = loadedProfile;
      claimError = null;
    } catch (loadError) {
      history.clear();
      profile = const RewardProfile(totalPoints: 0, tier: 'Bronze');
      error = ErrorMessaging.dataLoad('reward history', loadError);
    } finally {
      loading = false;
      hasLoaded = true;
      notifyListeners();
    }
  }

  Future<void> retryLoad() => load();

  /// Evaluates one completed session and persists at most one transparent
  /// reward claim. Duplicate or ineligible sessions add nothing to the profile.
  Future<RewardClaimResult> recordSession(NoiseSession session) async {
    try {
      final result = await _claimService.claimSession(session);
      lastClaimResult = result;
      claimError = result.error;
      if (result.claimed || result.outcome == RewardClaimOutcome.duplicate) {
        await load();
      } else {
        notifyListeners();
      }
      return result;
    } catch (claimFailure) {
      final message = ErrorMessaging.localWrite(
        'Reward evaluation',
        claimFailure,
      );
      claimError = message;
      error = message;
      notifyListeners();
      return RewardClaimResult(
        outcome: RewardClaimOutcome.error,
        calculation: const RewardCalculationService().calculate(session),
        error: message,
      );
    }
  }
}
