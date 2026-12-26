/// Describes whether an approved external reward provider has been integrated.
///
/// HonkLess v1 ships without any reward provider: points, badges and progress
/// are non-monetary prototype participation credits. Monetary rewards must
/// never be implied unless a real approved provider is explicitly integrated.
class RewardProviderStatus {
  const RewardProviderStatus({this.providerName, this.approved = false})
      : assert(
          approved || providerName == null,
          'A provider name requires explicit approval.',
        );

  static const RewardProviderStatus prototype = RewardProviderStatus();

  final String? providerName;
  final bool approved;

  /// True only when a named, approved external provider is integrated.
  bool get monetaryRewardsAvailable => approved && providerName != null;

  bool get isPrototypeOnly => !monetaryRewardsAvailable;
}
