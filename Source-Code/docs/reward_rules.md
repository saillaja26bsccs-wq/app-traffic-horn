# HonkLess Reward Rules (Policy v1)

HonkLess rewards **participation in quiet driving sessions** using numeric,
on-device estimates. Points are local, transparent, versioned credits with
**no cash value** in v1. They are not a legal, safety or driver-behaviour
certification.

## No individual driver attribution

A phone microphone cannot reliably determine which driver caused a horn sound.
Horn-like spikes are heuristic acoustic events from the surrounding sound
environment. HonkLess therefore:

- never claims to detect a specific honking driver;
- never blames, scores or punishes an individual driver;
- never issues fines, penalties or negative points;
- treats a high horn-like spike count only as a reason to award 0 for the
  low-horn component, never as a punishment.

## Eligibility

A session qualifies only when **all** of the following hold:

| Condition | Published threshold | Why |
| --- | --- | --- |
| Origin | `RecordOrigin.userGenerated` | Demo/sample illustrations never enter real totals |
| Completion | `endedAt != null` | In-progress sessions cannot be scored |
| Validity | `isValid == true` | Interrupted/invalid sessions are excluded |
| Ending | `endReason == userStopped` | Backgrounding, navigation, revocation, stream error/stall are excluded |
| Active duration | ≥ 5 active minutes (excluding pauses) | Avoids trivial or accidental sessions |
| Numeric samples | ≥ 60 1 Hz relative estimates | Avoids scoring on too little signal |

Interruption ratio and minimum valid duration are defined in
`NoiseThresholds` (`minValidSession`, `maxInterruptionRatio`).

## Published point rules (maximum 35 points per session)

All thresholds are `dB rel.` — uncalibrated relative indices estimated on the
same phone, **not** calibrated sound-pressure levels. See
[`noise_estimation_method.md`](noise_estimation_method.md).

1. **Quiet average — +20 points** when `averageDb <= 55 dB rel.`.
   This is a coarse average-level proxy, *not* per-sample proof that the
   driver was quiet the whole time. Otherwise +0 (no penalty).
2. **Low horn-like spikes — +10 points** when
   `hornCount * 10 / activeMinutes <= 1.0` per 10 active minutes.
   Counts describe ambient sound; they cannot identify or punish a driver.
   Otherwise +0 (no penalty).
3. **Same-phone improvement — +5 points** when the most recent earlier
   eligible user-generated session on this device had an average at least
   `3.0 dB rel.` higher than this session's average. Cross-device or
   cross-driver comparisons are never made. Otherwise +0.

`totalPoints = quietDrivingPoints + lowHonkingPoints + improvementBonusPoints`,
validated by `RewardBreakdown`. Missing any rule earns 0 for that component;
totals are never negative. Tier thresholds: Bronze < 200, Silver ≥ 200,
Gold ≥ 500.

## Uncertainty and limitations

- No acoustic calibration has been performed; relative estimates vary by
  phone, microphone, placement and environment.
- An average does not reveal the distribution of individual samples.
- Nearby vehicles, ambient traffic and playback can trigger horn-like spikes.
- `HeuristicHornDetector` is heuristic and uncalibrated (MIC-3 is not yet
  implemented); horn-like spike counts are not a certified horn classifier.
- The local ledger has no server-side identity or verification; points are
  self-reported participation credits derived from local numeric data.

## Exclusions

Demo/sample sessions and illustrative reward events are rejected by
repositories and hidden from history. Incomplete, invalid, interrupted,
too-short, and too-few-sample sessions produce an ineligible breakdown with
0 points and explicit exclusion reasons. Non-finite or out-of-range numeric
inputs are rejected by `ModelValidation`.

## Duplicate and invalid claim prevention

1. `RewardCalculationService` derives a deterministic claim key
   `reward:<policyVersion>:<sessionId>` for every session.
2. `RewardClaimService` loads the stored claim ledger (session IDs and claim
   keys) before saving. Any duplicate returns `RewardClaimOutcome.duplicate`
   with **no** new event or points.
3. The stored `RewardEvent.id` is set to the claim key, so repository `put`
   is idempotent for retries of the same session.
4. `LocalRewardRepository.saveTransaction` rejects any event with a
   different ID that tries to claim an already-claimed session ID or key.
5. Every stored event records its `claimKey`, policy version, numeric inputs
   and full `RewardBreakdown` so the calculation can be audited on-device.
6. Deduplication is **local to this device**: deleting local data clears the
   ledger, because v1 has no account, server or global claim registry.

## Badges, progress and screen states

`RewardProgress.fromProfile` derives tier progress and four transparent,
non-monetary badges from real `RewardProfile` points and earned session count:

| Badge | Criteria |
| --- | --- |
| First quiet session | 1 eligible quiet-driving session |
| Calm regular | 3 eligible quiet-driving sessions |
| Silver progress | 200 non-monetary participation points |
| Gold progress | 500 non-monetary participation points |

The Rewards screen shows loading, exact-error with retry, and empty states,
plus a ≥48 dp **How rewards work** button that reveals the published rules,
eligibility, uncertainty, duplicate prevention, non-monetary policy and
no-driver-attribution notices. Every real history row expands to show its
rule explanation, per-component points, numeric inputs, claim key and UTC
timestamp.

`DemoRewardContent` provides an opt-in **View demo rewards** preview with 85
clearly labelled `Demo` points, badges, tier progress and three illustrative
awards with rule explanations. Demo awards carry `RecordOrigin.demo`, are
never written to `LocalRewardRepository`, and never change a user's real
points, badges or history.

## Non-monetary prototype gating

`AppDependencies.rewardProviderStatus` defaults to
`RewardProviderStatus.prototype`, so the screen states that rewards are
non-monetary participation credits only. Monetary rewards must not be claimed
or implied unless a real approved provider is integrated and explicitly
named via `RewardProviderStatus(providerName: ..., approved: true)` with its
terms disclosed in the UI.

## Where the rules live

- `core/constants/noise_thresholds.dart` — `RewardConstants` (single source
  of thresholds, point values and tier points).
- `core/services/app_dependencies.dart` — `rewardProviderStatus`
  (non-monetary prototype gate).
- `features/rewards/domain/services/reward_engine.dart` — pure point
  evaluation (single source of truth for component values).
- `features/rewards/domain/services/reward_calculation_service.dart` —
  eligibility, rules, uncertainty notes, exclusions and deterministic key.
- `features/rewards/domain/services/reward_claim_service.dart` — session to
  persisted claim with duplicate/invalid protection and same-phone baseline.
- `features/rewards/data/local_reward_repository.dart` — local ledger with
  idempotent keys and duplicate rejection.
- `features/rewards/domain/models/reward_badge.dart` — `RewardBadge` and
  `RewardProgress.fromProfile`.
- `features/rewards/domain/models/reward_provider_status.dart` — approved
  provider gate for non-monetary prototype rewards.
- `features/rewards/data/demo_reward_content.dart` — opt-in, labelled demo
  awards, badges and progress.
- `features/rewards/presentation/controllers/rewards_controller.dart` —
  loading, exact error, retry and provider status for the UI.
- `features/rewards/presentation/screens/rewards_screen.dart` — published
  rules, badges, badges/tier progress, demo preview, loading/error/empty
  states and per-claim breakdowns.
