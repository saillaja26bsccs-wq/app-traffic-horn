import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/constants/app_icons.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/constants/app_strings.dart';
import '../../../../shared/widgets/empty_state.dart';
import '../../../../shared/widgets/loading_state.dart';
import '../../../../shared/widgets/section_header.dart';
import '../../../../shared/widgets/status_chip.dart';
import '../../../../shared/widgets/warning_banner.dart';
import '../../data/demo_reward_content.dart';
import '../controllers/rewards_controller.dart';
import '../../domain/models/reward_badge.dart';
import '../../domain/models/reward_models.dart';
import '../../domain/models/reward_provider_status.dart';

/// Rewards screen with transparent rules, badges, tier/badge progress and an
/// explanation for every award.
///
/// Real participation points and clearly labelled illustrative demo rewards
/// are never mixed. Prototype rewards stay non-monetary unless a real approved
/// reward provider is integrated in the composition root's provider status.
class RewardsScreen extends StatefulWidget {
  const RewardsScreen({super.key});

  @override
  State<RewardsScreen> createState() => _RewardsScreenState();
}

class _RewardsScreenState extends State<RewardsScreen> {
  bool _showDemo = false;
  bool _showRules = false;

  @override
  void initState() {
    super.initState();
    final controller = context.read<RewardsController>();
    if (!controller.hasLoaded) unawaited(controller.load());
  }

  @override
  Widget build(BuildContext context) {
    final c = context.watch<RewardsController>();
    final theme = Theme.of(context);
    final providerStatus = c.providerStatus;

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.screenPadding),
      children: [
        const SectionHeader(
          title: 'Quiet driving rewards',
          subtitle: 'Transparent participation points, badges and progress.',
        ),
        const SizedBox(height: AppSpacing.cardGap),
        const WarningBanner.warning(
          title: 'No individual driver detection',
          message: AppStrings.rewardsNoDriverAttribution,
          icon: AppIcons.warning,
        ),
        const SizedBox(height: AppSpacing.cardGap),
        if (providerStatus.isPrototypeOnly)
          const WarningBanner.info(
            title: 'Non-monetary prototype rewards',
            message: AppStrings.rewardsNonMonetary,
            icon: AppIcons.info,
          )
        else
          WarningBanner.success(
            title: 'Approved reward provider: ${providerStatus.providerName}',
            message: 'Rewards are now provided through the named approved '
                'provider. Check their published terms before redeeming.',
            icon: AppIcons.verified,
          ),
        const SizedBox(height: AppSpacing.cardGap),
        const WarningBanner.info(
          title: 'Transparent rewards',
          message: AppStrings.rewardsTransparency,
          icon: AppIcons.info,
        ),
        if (c.claimError != null) ...[
          const SizedBox(height: AppSpacing.cardGap),
          WarningBanner.danger(
            title: 'Reward claim error',
            message: c.claimError!,
            icon: AppIcons.danger,
          ),
        ],
        const SizedBox(height: AppSpacing.cardGap),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            SizedBox(
              height: AppSpacing.minTouchTarget,
              child: FilledButton.icon(
                onPressed: () => setState(() => _showRules = !_showRules),
                icon: const Icon(AppIcons.info),
                label: Text(_showRules ? 'Hide rules' : 'How rewards work'),
              ),
            ),
            SizedBox(
              height: AppSpacing.minTouchTarget,
              child: OutlinedButton.icon(
                onPressed: () => setState(() => _showDemo = !_showDemo),
                icon: const Icon(AppIcons.rewards),
                label: Text(
                  _showDemo ? 'Back to my rewards' : 'View demo rewards',
                ),
              ),
            ),
          ],
        ),
        if (_showRules) ...[
          const SizedBox(height: AppSpacing.cardGap),
          const _RulesSection(),
        ],
        const SizedBox(height: AppSpacing.sectionGap),
        if (c.loading)
          _stateCard(
            const LoadingState(message: 'Loading rewards…'),
            height: 220,
          )
        else if (c.error != null)
          _stateCard(
            EmptyState(
              icon: AppIcons.danger,
              title: 'Unable to load rewards',
              message: c.error!,
              actionLabel: 'Try again',
              onAction: c.retryLoad,
            ),
            height: 360,
          )
        else if (_showDemo) ...[
          const WarningBanner.warning(
            title: 'Illustrative demo rewards',
            message: DemoRewardContent.notice,
            icon: AppIcons.warning,
          ),
          const SizedBox(height: AppSpacing.cardGap),
          _PointsProgressCard(progress: DemoRewardContent.demoProgress),
          const SizedBox(height: AppSpacing.sectionGap),
          Text('Demo badges', style: theme.textTheme.titleLarge),
          const SizedBox(height: AppSpacing.cardGap),
          for (final badge in DemoRewardContent.demoProgress.badges) ...[
            _BadgeCard(badge: badge),
            const SizedBox(height: AppSpacing.cardGap),
          ],
          const SizedBox(height: AppSpacing.sectionGap),
          Text(
            'Demo awards and explanations',
            style: theme.textTheme.titleLarge,
          ),
          const SizedBox(height: AppSpacing.cardGap),
          for (final award in DemoRewardContent.demoAwards) ...[
            _DemoAwardCard(award: award),
            const SizedBox(height: AppSpacing.cardGap),
          ],
        ] else if (c.history.isEmpty)
          _stateCard(
            EmptyState(
              icon: AppIcons.rewards,
              title: 'No reward history yet',
              message: 'Complete a valid 5-minute monitoring session to see '
                  'transparent point breakdowns, badges and progress here. '
                  'You can also explore clearly labelled demo rewards.',
              actionLabel: 'View demo rewards',
              onAction: () => setState(() => _showDemo = true),
            ),
            height: 340,
          )
        else ...[
          _PointsProgressCard(
            progress: RewardProgress.fromProfile(
              c.profile,
              earnedSessionCount: c.earnedSessionCount,
            ),
          ),
          const SizedBox(height: AppSpacing.sectionGap),
          Text('Badges and progress', style: theme.textTheme.titleLarge),
          const SizedBox(height: AppSpacing.cardGap),
          for (final badge
              in RewardProgress.fromProfile(
                c.profile,
                earnedSessionCount: c.earnedSessionCount,
              ).badges) ...[
            _BadgeCard(badge: badge),
            const SizedBox(height: AppSpacing.cardGap),
          ],
          const SizedBox(height: AppSpacing.sectionGap),
          Text('Reward history', style: theme.textTheme.titleLarge),
          const SizedBox(height: AppSpacing.cardGap),
          for (final entry in c.history) ...[
            _RewardHistoryCard(entry: entry),
            const SizedBox(height: AppSpacing.cardGap),
          ],
        ],
      ],
    );
  }

  Widget _stateCard(Widget child, {required double height}) => Card(
        margin: EdgeInsets.zero,
        child: SizedBox(height: height, child: child),
      );
}

class _RulesSection extends StatelessWidget {
  const _RulesSection();

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Reward rules', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: AppSpacing.cardGap),
          const _InfoCard(
            icon: AppIcons.info,
            title: 'Published rules (v1)',
            body: AppStrings.rewardsRules,
          ),
          const SizedBox(height: AppSpacing.cardGap),
          const _InfoCard(
            icon: AppIcons.verified,
            title: 'Eligibility and exclusions',
            body: AppStrings.rewardsEligibility,
          ),
          const SizedBox(height: AppSpacing.cardGap),
          const _InfoCard(
            icon: AppIcons.warning,
            title: 'Uncertainty and limitations',
            body: AppStrings.rewardsUncertainty,
          ),
          const SizedBox(height: AppSpacing.cardGap),
          const _InfoCard(
            icon: AppIcons.privacy,
            title: 'Duplicate and invalid claim prevention',
            body: AppStrings.rewardsDuplicatePrevention,
          ),
          const SizedBox(height: AppSpacing.cardGap),
          const _InfoCard(
            icon: AppIcons.rewards,
            title: 'Non-monetary prototype',
            body: AppStrings.rewardsNonMonetary,
          ),
          const SizedBox(height: AppSpacing.cardGap),
          const _InfoCard(
            icon: AppIcons.warning,
            title: 'No individual driver detection',
            body: AppStrings.rewardsNoDriverAttribution,
          ),
        ],
      );
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({
    required this.icon,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: theme.colorScheme.primary),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: theme.textTheme.titleMedium),
                  const SizedBox(height: AppSpacing.xxs),
                  Text(body, style: theme.textTheme.bodyMedium),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PointsProgressCard extends StatelessWidget {
  const _PointsProgressCard({required this.progress});

  final RewardProgress progress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final demoPrefix = progress.isDemonstration ? 'demo ' : '';
    return Card(
      margin: EdgeInsets.zero,
      child: Semantics(
        label: '${progress.currentPoints} ${demoPrefix}points, '
            'tier ${progress.tier}. ${progress.tierProgressLabel ?? ''}',
        container: true,
        child: ExcludeSemantics(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 28,
                      backgroundColor: theme.colorScheme.primaryContainer,
                      child: Icon(
                        AppIcons.rewardsActive,
                        color: theme.colorScheme.onPrimaryContainer,
                        size: 28,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${progress.currentPoints} ${demoPrefix}points',
                            style: theme.textTheme.headlineSmall,
                          ),
                          const SizedBox(height: AppSpacing.xxs),
                          Wrap(
                            spacing: AppSpacing.xs,
                            runSpacing: AppSpacing.xs,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                'Tier: ${progress.tier}',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  color:
                                      theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                              if (progress.isDemonstration)
                                StatusChip(
                                  label: AppStrings.demoLabel,
                                  kind: StatusKind.pending,
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (progress.tierProgressLabel != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  LinearProgressIndicator(
                    value: progress.tierProgressFraction,
                    semanticsLabel: progress.tierProgressLabel,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    progress.tierProgressLabel!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.xs),
                Text(
                  progress.isDemonstration
                      ? 'Demonstration progress only — not your points.'
                      : 'Non-monetary participation progress.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BadgeCard extends StatelessWidget {
  const _BadgeCard({required this.badge});

  final RewardBadge badge;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  badge.unlocked ? AppIcons.verified : AppIcons.pending,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    badge.title,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: [
                StatusChip(
                  label: badge.unlocked ? 'Unlocked' : 'In progress',
                  kind:
                      badge.unlocked ? StatusKind.verified : StatusKind.pending,
                ),
                if (badge.isDemonstration)
                  StatusChip(
                    label: AppStrings.demoLabel,
                    kind: StatusKind.pending,
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(badge.description, style: theme.textTheme.bodyMedium),
            const SizedBox(height: AppSpacing.xs),
            LinearProgressIndicator(
              value: badge.progressFraction,
              semanticsLabel: badge.progressLabel,
            ),
            const SizedBox(height: AppSpacing.xxs),
            Text(
              badge.progressLabel,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DemoAwardCard extends StatelessWidget {
  const _DemoAwardCard({required this.award});

  final DemoRewardAward award;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final b = award.event.breakdown;
    final inputs = award.event.inputs;
    return Card(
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
                    '${award.points} demo points',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                StatusChip(
                  label: AppStrings.demoLabel,
                  kind: StatusKind.pending,
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Why: ${award.explanation}',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Quiet average +${b.quietDrivingPoints} · '
              'Low horn-like spikes +${b.lowHonkingPoints} · '
              'Same-phone improvement +${b.improvementBonusPoints} = '
              '${b.totalPoints} non-monetary points',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (inputs != null) ...[
              const SizedBox(height: AppSpacing.xxs),
              Text(
                'Demo inputs: ${inputs.activeMinutes} active min, '
                '${inputs.averageDbRel.toStringAsFixed(1)} dB rel. average, '
                '${inputs.hornCount} horn-like spikes '
                '(${inputs.hornEventsPer10Min.toStringAsFixed(2)} per 10 min)'
                '${inputs.previousAverageDbRel == null
                    ? ''
                    : ', previous average ${inputs.previousAverageDbRel!.toStringAsFixed(1)} dB rel.'}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.xxs),
            Text(
              '${b.reason} · Policy ${b.policyVersion} · '
              'Created ${_formatUtc(award.event.createdAt)} UTC',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.xxs),
            Text(
              AppStrings.rewardsNoDriverAttribution,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _formatUtc(DateTime value) => _RewardHistoryCard.formatUtc(value);
}

class _RewardHistoryCard extends StatelessWidget {
  const _RewardHistoryCard({required this.entry});

  final RewardEvent entry;

  static String formatUtc(DateTime value) {
    final utc = value.toUtc();
    final two = (int n) => n.toString().padLeft(2, '0');
    return '${utc.year}-${two(utc.month)}-${two(utc.day)} '
        '${two(utc.hour)}:${two(utc.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final b = entry.breakdown;
    final inputs = entry.inputs;
    return Card(
      margin: EdgeInsets.zero,
      child: ExpansionTile(
        leading: const Icon(AppIcons.history),
        title: Text('${b.totalPoints} points'),
        subtitle: Text(b.reason),
        trailing: StatusChip(
          label: b.eligible ? 'Earned' : 'Ineligible',
          kind: b.eligible ? StatusKind.verified : StatusKind.pending,
        ),
        childrenPadding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          0,
          AppSpacing.md,
          AppSpacing.md,
        ),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Explanation: ${b.reason}',
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: AppSpacing.xxs),
          Text(
            'Policy ${b.policyVersion} · '
            'Created ${formatUtc(entry.createdAt)} UTC',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.xxs),
          Text(
            'Quiet average +${b.quietDrivingPoints} · '
            'Low horn-like spikes +${b.lowHonkingPoints} · '
            'Same-phone improvement +${b.improvementBonusPoints} = '
            '${b.totalPoints} points',
            style: theme.textTheme.bodyMedium,
          ),
          if (inputs != null) ...[
            const SizedBox(height: AppSpacing.xxs),
            Text(
              'Inputs: ${inputs.activeMinutes} active min, '
              '${inputs.averageDbRel.toStringAsFixed(1)} dB rel. average, '
              '${inputs.hornCount} horn-like spikes '
              '(${inputs.hornEventsPer10Min.toStringAsFixed(2)} per 10 min)'
              '${inputs.previousAverageDbRel == null
                  ? ''
                  : ', previous average ${inputs.previousAverageDbRel!.toStringAsFixed(1)} dB rel.'}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.xxs),
          Text(
            'Claim key: ${entry.claimKey}',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.xxs),
          Text(
            AppStrings.rewardsNoDriverAttribution,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.xxs),
          Text(
            AppStrings.rewardsNonMonetary,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
