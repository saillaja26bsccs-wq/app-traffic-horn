import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/constants/app_icons.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/constants/app_strings.dart';
import '../../../../shared/widgets/section_header.dart';
import '../../../../shared/widgets/warning_banner.dart';
import '../../../settings_privacy/presentation/controllers/settings_controller.dart';

/// First-use onboarding explaining microphone/location use and data boundaries.
///
/// It never calls `request()` on any OS permission: permissions are asked only
/// when the user opens the related feature (e.g. tapping Start monitoring or
/// enabling optional coarse location).
class OnboardingScreen extends StatelessWidget {
  const OnboardingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settings = context.watch<SettingsController>();

    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.appName)),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppSpacing.maxContentWidth,
            ),
            child: Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.all(AppSpacing.screenPadding),
                    children: [
                      const SizedBox(height: AppSpacing.sm),
                      ExcludeSemantics(
                        child: CircleAvatar(
                          radius: 36,
                          backgroundColor: theme.colorScheme.primaryContainer,
                          child: Icon(
                            AppIcons.privacy,
                            size: 36,
                            color: theme.colorScheme.onPrimaryContainer,
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        AppStrings.onboardingTitle,
                        style: theme.textTheme.headlineSmall,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        AppStrings.onboardingIntro,
                        style: theme.textTheme.bodyLarge,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: AppSpacing.sectionGap),
                      const SectionHeader(title: 'Permissions & why'),
                      const SizedBox(height: AppSpacing.cardGap),
                      Card(
                        margin: EdgeInsets.zero,
                        child: Column(
                          children: [
                            ListTile(
                              leading: Icon(
                                AppIcons.monitorActive,
                                color: theme.colorScheme.primary,
                              ),
                              title: const Text(
                                AppStrings.onboardingMicrophoneTitle,
                              ),
                              subtitle: const Text(
                                AppStrings.onboardingMicrophoneBody,
                              ),
                            ),
                            const Divider(height: 1),
                            ListTile(
                              leading: Icon(
                                AppIcons.location,
                                color: theme.colorScheme.primary,
                              ),
                              title: const Text(
                                AppStrings.onboardingLocationTitle,
                              ),
                              subtitle: const Text(
                                AppStrings.onboardingLocationBody,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sectionGap),
                      const SectionHeader(
                        title: AppStrings.onboardingProcessedTitle,
                      ),
                      const SizedBox(height: AppSpacing.cardGap),
                      const WarningBanner.success(
                        title: 'On-device metrics only',
                        message: AppStrings.onboardingProcessedBody,
                        icon: AppIcons.verified,
                      ),
                      const SizedBox(height: AppSpacing.sectionGap),
                      const SectionHeader(
                        title: AppStrings.onboardingNotCollectedTitle,
                      ),
                      const SizedBox(height: AppSpacing.cardGap),
                      const WarningBanner.info(
                        title: 'Not collected',
                        message: AppStrings.onboardingNotCollectedBody,
                        icon: AppIcons.privacy,
                      ),
                      const SizedBox(height: AppSpacing.cardGap),
                      const WarningBanner.info(
                        title: 'Estimate only',
                        message: AppStrings.measurementDisclaimer,
                        icon: AppIcons.info,
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.screenPadding,
                    AppSpacing.xs,
                    AppSpacing.screenPadding,
                    AppSpacing.md,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: () => settings.completeOnboarding(),
                          icon: const Icon(AppIcons.home),
                          label: const Text(AppStrings.onboardingGetStarted),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: () => settings.completeOnboarding(
                            withoutLocation: true,
                          ),
                          icon: const Icon(AppIcons.locationOff),
                          label: const Text(
                            AppStrings.onboardingWithoutLocation,
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        'No permissions are requested now. You will be asked when you open a feature that needs them.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ],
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
