import '../../../../core/constants/noise_thresholds.dart';
import '../../../monitoring/domain/models/noise_session.dart';
import '../../../monitoring/domain/repositories/noise_session_repository.dart';
import '../models/reward_calculation.dart';
import '../models/reward_models.dart';
import '../repositories/reward_repository.dart';
import 'reward_calculation_service.dart';

/// Application service that turns one completed monitoring session into at
/// most one persisted reward claim, enforcing transparent eligibility and
/// duplicate/invalid claim protection.
///
/// Deduplication is local-only: deleting local data clears the ledger because
/// HonkLess v1 has no account or server-side claim registry. No individual
/// driver is identified or punished at any point in this flow.
class RewardClaimService {
  RewardClaimService(
    this._repository, {
    RewardCalculationService? calculator,
    NoiseSessionRepository? sessionRepository,
    DateTime Function()? clock,
  })  : _calculator = calculator ?? const RewardCalculationService(),
        _sessionRepository = sessionRepository,
        _clock = clock ?? (() => DateTime.now().toUtc());

  final RewardRepository _repository;
  final RewardCalculationService _calculator;
  final NoiseSessionRepository? _sessionRepository;
  final DateTime Function() _clock;

  /// Non-mutating preview with the current duplicate ledger applied.
  Future<RewardCalculation> preview(NoiseSession session) async {
    final claimed = await _claimedKeys();
    return _calculator.calculate(
      session,
      claimedSessionIds: claimed,
      previousSessionAverageDb: await _previousAverageDb(session),
    );
  }

  /// Evaluates and, when eligible and not already claimed, stores exactly one
  /// [RewardEvent] keyed by the deterministic [RewardCalculation.claimKey].
  Future<RewardClaimResult> claimSession(NoiseSession session) async {
    final claimed = await _claimedKeys();
    final calculation = _calculator.calculate(
      session,
      claimedSessionIds: claimed,
      previousSessionAverageDb: await _previousAverageDb(session),
    );

    if (calculation.isDuplicate) {
      return RewardClaimResult(
        outcome: RewardClaimOutcome.duplicate,
        calculation: calculation,
      );
    }
    if (!calculation.canClaim) {
      return RewardClaimResult(
        outcome: RewardClaimOutcome.ineligible,
        calculation: calculation,
      );
    }
    if (await _repository.hasClaimForSession(session.id)) {
      return RewardClaimResult(
        outcome: RewardClaimOutcome.duplicate,
        calculation: calculation,
      );
    }

    final event = RewardEvent(
      id: calculation.claimKey,
      sessionId: session.id,
      createdAt: _clock().toUtc(),
      breakdown: calculation.breakdown,
      claimKey: calculation.claimKey,
      inputs: calculation.inputs,
    );
    try {
      await _repository.saveTransaction(event);
    } catch (error) {
      return RewardClaimResult(
        outcome: RewardClaimOutcome.error,
        calculation: calculation,
        error: 'Reward could not be saved locally: $error. '
            'Check device storage and try again.',
      );
    }
    return RewardClaimResult(
      outcome: RewardClaimOutcome.claimed,
      calculation: calculation,
    );
  }

  Future<Set<String>> _claimedKeys() async {
    final history = await _repository.getHistory();
    return <String>{
      for (final event in history) ...<String>[event.sessionId, event.claimKey],
    };
  }

  /// Same-phone improvement comparison against the most recent earlier
  /// eligible user-generated session only.
  Future<double?> _previousAverageDb(NoiseSession current) async {
    final repo = _sessionRepository;
    if (repo == null) return null;
    final sessions = await repo.getRecentSessions();
    for (final session in sessions) {
      if (session.id == current.id || !session.startedAt.isBefore(current.startedAt)) {
        continue;
      }
      if (session.isUserGenerated &&
          session.isValid &&
          session.endedAt != null &&
          session.activeDuration >= NoiseThresholds.minValidSession &&
          session.sampleCount >=
              RewardConstants.minNumericSamplesForReward) {
        return session.averageDb;
      }
    }
    return null;
  }
}
