/// Spacing, radius, elevation and touch-target scale (dp).
///
/// All screens use this scale for padding, margins and gaps; all interactive
/// controls meet or exceed [minTouchTarget] (Material 3 / WCAG 2.5.8).
class AppSpacing {
  AppSpacing._();

  // 4 dp base grid
  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;
  static const double xxl = 48;

  // Semantic layout aliases
  static const double screenPadding = md;
  static const double cardGap = sm;
  static const double sectionGap = lg;

  // Accessibility minimums and shape tokens
  static const double minTouchTarget = 48;
  static const double minButtonWidth = 64;
  static const double cardRadius = 16;
  static const double buttonRadius = 12;
  static const double dialogRadius = 28;
  static const double chipRadius = 999;
  static const double maxContentWidth = 720;

  // Icon sizes
  static const double iconSmall = 18;
  static const double iconStandard = 24;
  static const double iconEmptyState = 56;
}
