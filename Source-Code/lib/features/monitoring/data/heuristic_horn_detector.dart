import '../domain/models/noise_reading.dart';
import '../domain/models/noise_session.dart';
import '../domain/services/monitoring_services.dart';

class HeuristicHornDetector implements HornDetector {
  @override
  HornEvent? evaluate(NoiseReading reading) {
    // TODO(MIC-3): implement debounced spike/window heuristic.
    return null;
  }

  @override
  void reset() {}
}
