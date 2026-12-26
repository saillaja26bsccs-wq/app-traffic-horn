import '../../core/models/record_origin.dart';
import '../../features/monitoring/domain/models/noise_session.dart';

/// Illustrative sample session used ONLY when the user has no real sessions.
///
/// Tagged [RecordOrigin.demo] so it is excluded from repositories, hotspots and
/// rewards. Every surface rendering this data must display [AppStrings.demoLabel]
/// and [AppStrings.demoNotice] so demo values are never mistaken for measurements.
abstract final class DemoSessionContent {
  static const label = 'Demo';
  static const caption = 'Illustrative example';

  static NoiseSession get demoSession => NoiseSession(
        id: 'demo-session',
        // Fixed, obviously illustrative timestamp; never presented as real.
        startedAt: DateTime.utc(2026, 1, 1, 9),
        endedAt: DateTime.utc(2026, 1, 1, 9, 12),
        averageDb: 62.4,
        peakDb: 84.1,
        hornCount: 3,
        sampleCount: 720,
        areaCellId: null,
        isValid: true,
        origin: RecordOrigin.demo,
      );
}
