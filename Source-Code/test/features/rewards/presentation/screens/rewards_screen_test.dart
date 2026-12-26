import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honkless/core/constants/app_icons.dart';
import 'package:honkless/core/constants/app_spacing.dart';
import 'package:honkless/core/constants/app_strings.dart';
import 'package:honkless/core/services/in_memory_local_storage.dart';
import 'package:honkless/core/theme/app_theme.dart';
import 'package:honkless/features/monitoring/domain/models/noise_session.dart';
import 'package:honkless/features/rewards/data/demo_reward_content.dart';
import 'package:honkless/features/rewards/data/local_reward_repository.dart';
import 'package:honkless/features/rewards/domain/models/reward_calculation.dart';
import 'package:honkless/features/rewards/domain/models/reward_models.dart';
import 'package:honkless/features/rewards/domain/models/reward_provider_status.dart';
import 'package:honkless/features/rewards/domain/repositories/reward_repository.dart';
import 'package:honkless/features/rewards/presentation/controllers/rewards_controller.dart';
import 'package:honkless/features/rewards/presentation/screens/rewards_screen.dart';
import 'package:provider/provider.dart';

NoiseSession _session({String id = 's1', double averageDb = 50}) {
  final start = DateTime.utc(2026, 12, 24, 10, 0);
  return NoiseSession(
    id: id,
    startedAt: start,
    endedAt: start.add(const Duration(minutes: 5)),
    averageDb: averageDb,
    peakDb: averageDb + 10,
    hornCount: 0,
    sampleCount: 300,
    activeDuration: const Duration(minutes: 5),
  );
}

Widget _pump(RewardsController controller) => MaterialApp(
      theme: AppTheme.light(),
      home: ChangeNotifierProvider<RewardsController>.value(
        value: controller,
        child: const RewardsScreen(),
      ),
    );

class _FailingRepository implements RewardRepository {
  @override
  Future<void> saveTransaction(RewardTransaction tx) =>
      throw StateError('disk full');

  @override
  Future<List<RewardTransaction>> getHistory() async => const [];

  @override
  Future<RewardProfile> getProfile() async =>
      const RewardProfile(totalPoints: 0, tier: 'Bronze');

  @override
  Future<bool> hasClaimForSession(String sessionId) async => false;

  @override
  Future<void> deleteAll() async {}
}

class _FlakyRepository implements RewardRepository {
  _FlakyRepository(this._inner);

  final RewardRepository _inner;
  int _loadAttempts = 0;

  @override
  Future<void> saveTransaction(RewardTransaction tx) =>
      _inner.saveTransaction(tx);

  @override
  Future<List<RewardTransaction>> getHistory() {
    _loadAttempts += 1;
    if (_loadAttempts == 1) return Future.error(StateError('database locked'));
    return _inner.getHistory();
  }

  @override
  Future<RewardProfile> getProfile() => _inner.getProfile();

  @override
  Future<bool> hasClaimForSession(String sessionId) =>
      _inner.hasClaimForSession(sessionId);

  @override
  Future<void> deleteAll() => _inner.deleteAll();
}

void main() {
  testWidgets('explains non-monetary prototype, rules, uncertainty and '
      'duplicate prevention', (tester) async {
    final database = InMemoryLocalDatabase();
    await database.initialize();
    final controller = RewardsController(
      repository: LocalRewardRepository(database),
    );
    await controller.load();

    await tester.pumpWidget(_pump(controller));
    await tester.pumpAndSettle();

    expect(find.text('0 points'), findsWidgets);
    expect(find.text('No reward history yet'), findsOneWidget);
    expect(find.text('No individual driver detection'), findsOneWidget);
    expect(find.text(AppStrings.rewardsNoDriverAttribution), findsOneWidget);
    expect(find.text('Non-monetary prototype rewards'), findsOneWidget);
    expect(find.text(AppStrings.rewardsNonMonetary), findsOneWidget);

    // Rules are accessible from the screen via a >=48 dp button.
    final rulesButton = find.widgetWithText(FilledButton, 'How rewards work');
    expect(tester.getSize(rulesButton).height, greaterThanOrEqualTo(48));
    await tester.tap(rulesButton);
    await tester.pumpAndSettle();

    expect(find.text('Reward rules'), findsOneWidget);
    expect(find.text('Published rules (v1)'), findsOneWidget);
    expect(find.text(AppStrings.rewardsRules), findsOneWidget);
    expect(find.text('Eligibility and exclusions'), findsOneWidget);
    expect(find.text(AppStrings.rewardsEligibility), findsOneWidget);
    expect(find.text('Uncertainty and limitations'), findsOneWidget);
    expect(find.text(AppStrings.rewardsUncertainty), findsOneWidget);
    expect(
      find.text('Duplicate and invalid claim prevention'),
      findsOneWidget,
    );
    expect(find.text(AppStrings.rewardsDuplicatePrevention), findsOneWidget);
    expect(find.text('Hide rules'), findsOneWidget);
  });

  testWidgets('shows clearly labelled demo points, badges, progress and '
      'per-award explanations without changing real totals', (tester) async {
    final database = InMemoryLocalDatabase();
    await database.initialize();
    final repository = LocalRewardRepository(database);
    final controller = RewardsController(repository: repository);
    await controller.load();

    await tester.pumpWidget(_pump(controller));
    await tester.pumpAndSettle();
    await tester.tap(find.text('View demo rewards').first);
    await tester.pumpAndSettle();

    expect(find.text('Illustrative demo rewards'), findsOneWidget);
    expect(find.text(DemoRewardContent.notice), findsOneWidget);
    expect(find.text('85 demo points'), findsOneWidget);
    expect(find.text('Tier: Bronze'), findsOneWidget);
    expect(find.text(AppStrings.demoLabel), findsWidgets);
    expect(find.text('85 of 200 points to Silver (115 remaining)'),
        findsOneWidget);
    expect(find.text('Demonstration progress only — not your points.'),
        findsOneWidget);
    expect(find.text('Demo badges'), findsOneWidget);
    expect(find.text('1 of 1 earned session · Unlocked'), findsOneWidget);
    expect(find.text('3 of 3 earned sessions · Unlocked'), findsOneWidget);

    expect(find.text('Demo awards and explanations'), findsOneWidget);
    expect(find.text('30 demo points'), findsWidgets);
    expect(find.text('25 demo points'), findsOneWidget);
    for (final award in DemoRewardContent.demoAwards) {
      expect(find.text('Why: ${award.explanation}'), findsOneWidget);
    }
    expect(controller.profile.totalPoints, 0);
    expect(controller.history, isEmpty);
    expect(await repository.getHistory(), isEmpty);
    expect(
      await repository.getProfile(),
      const RewardProfile(totalPoints: 0, tier: 'Bronze'),
    );
  });

  testWidgets('shows real badges, progress and transparent breakdown, and '
      'blocks duplicate claims', (tester) async {
    final database = InMemoryLocalDatabase();
    await database.initialize();
    final controller = RewardsController(
      repository: LocalRewardRepository(database),
    );
    await controller.load();

    final first = await controller.recordSession(_session(id: 's1'));
    expect(first.outcome, RewardClaimOutcome.claimed);
    final second = await controller.recordSession(
      _session(id: 's2', averageDb: 51),
    );
    expect(second.outcome, RewardClaimOutcome.claimed);
    final duplicate = await controller.recordSession(_session(id: 's1'));
    expect(duplicate.outcome, RewardClaimOutcome.duplicate);

    await tester.pumpWidget(_pump(controller));
    await tester.pumpAndSettle();

    expect(find.text('60 points'), findsWidgets);
    expect(find.text('Tier: Bronze'), findsOneWidget);
    expect(find.text('60 of 200 points to Silver (140 remaining)'),
        findsOneWidget);
    expect(find.text('1 of 1 earned session · Unlocked'), findsOneWidget);
    expect(find.text('2 of 3 earned sessions · 1 to go'), findsOneWidget);
    expect(find.text('Earned'), findsNWidgets(2));
    expect(find.textContaining('Published v1 rules:'), findsNWidgets(2));
    expect(find.textContaining('Claim key: reward:v1:s1'), findsOneWidget);
    expect(
      find.textContaining(
        'Quiet average +20 · Low horn-like spikes +10 · '
        'Same-phone improvement +0 = 30 points',
      ),
      findsNWidgets(2),
    );
    expect(
      find.textContaining('never detects, blames or punishes an individual driver'),
      findsWidgets,
    );

    await tester.tap(find.byType(ExpansionTile).first);
    await tester.pumpAndSettle();
    expect(find.textContaining('Inputs: 5 active min'), findsOneWidget);
  });

  testWidgets('shows loading state and exact error with a working retry',
      (tester) async {
    final database = InMemoryLocalDatabase();
    await database.initialize();
    final controller = RewardsController(
      repository: _FlakyRepository(LocalRewardRepository(database)),
    );

    await tester.pumpWidget(_pump(controller));
    await tester.pump();
    expect(find.text('Loading rewards…'), findsOneWidget);
    await tester.pumpAndSettle();

    expect(find.text('Unable to load rewards'), findsOneWidget);
    expect(find.textContaining('database locked'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);

    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('No reward history yet'), findsOneWidget);
    expect(controller.error, isNull);
  });

  testWidgets('shows exact storage error when a claim fails', (tester) async {
    final controller = RewardsController(repository: _FailingRepository());
    await controller.load();
    await controller.recordSession(_session());

    await tester.pumpWidget(_pump(controller));
    await tester.pumpAndSettle();

    expect(find.text('Reward claim error'), findsOneWidget);
    expect(find.textContaining('disk full'), findsOneWidget);
    expect(find.byIcon(AppIcons.danger), findsWidgets);
  });

  testWidgets('shows approved provider notice only when integrated',
      (tester) async {
    final database = InMemoryLocalDatabase();
    await database.initialize();
    final controller = RewardsController(
      repository: LocalRewardRepository(database),
      providerStatus: const RewardProviderStatus(
        providerName: 'Approved Partner',
        approved: true,
      ),
    );
    await controller.load();

    await tester.pumpWidget(_pump(controller));
    await tester.pumpAndSettle();

    expect(find.text('Approved reward provider: Approved Partner'),
        findsOneWidget);
    expect(find.text('Non-monetary prototype rewards'), findsNothing);
    expect(find.text(AppStrings.rewardsNoDriverAttribution), findsOneWidget);
    expect(AppSpacing.minTouchTarget, 48);
  });
}
