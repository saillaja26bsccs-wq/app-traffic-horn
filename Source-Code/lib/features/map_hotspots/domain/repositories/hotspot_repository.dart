import '../models/noise_hotspot.dart';
import '../models/time_window.dart';

export '../models/time_window.dart';

abstract class HotspotRepository {
  Future<List<NoiseHotspot>> getHotspots(TimeWindow window);
}
