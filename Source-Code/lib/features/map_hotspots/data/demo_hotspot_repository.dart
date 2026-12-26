import '../../../core/models/record_origin.dart';
import '../../../core/utils/geo_cell_utils.dart';
import '../domain/models/noise_hotspot.dart';
import '../domain/models/time_window.dart';
import '../domain/repositories/hotspot_repository.dart';

/// Clearly marked illustrative hotspot areas for previewing the map/list UI.
///
/// These records are **not** derived from the user's measurements, never
/// aggregated into real hotspots, and never award points. Every record carries
/// [RecordOrigin.demo] so the UI can label it unmistakably.
class DemoHotspotRepository implements HotspotRepository {
  const DemoHotspotRepository({DateTime Function()? clock}) : _clock = clock;

  final DateTime Function()? _clock;

  static const List<_DemoArea> _areas = <_DemoArea>[
    _DemoArea(
      cellId: '28.61_77.21',
      averageDb: 78.4,
      sampleCount: 64,
      sessionCount: 7,
      hornEvents: 9,
    ),
    _DemoArea(
      cellId: '28.62_77.20',
      averageDb: 71.2,
      sampleCount: 36,
      sessionCount: 4,
      hornEvents: 4,
    ),
    _DemoArea(
      cellId: '28.60_77.22',
      averageDb: 63.0,
      sampleCount: 26,
      sessionCount: 3,
      hornEvents: 1,
    ),
  ];

  @override
  Future<List<NoiseHotspot>> getHotspots(TimeWindow window) async {
    final now = (_clock?.call() ?? DateTime.now()).toUtc();
    final dayStart = DateTime.utc(now.year, now.month, now.day);
    final start = window == TimeWindow.last7Days
        ? dayStart
        : dayStart.add(
            Duration(hours: (now.difference(dayStart).inHours ~/ 6) * 6),
          );

    return [
      for (final area in _areas)
        NoiseHotspot(
          areaCellId: area.cellId,
          latitude: GeoCellUtils.centerForCellId(area.cellId)!.lat,
          longitude: GeoCellUtils.centerForCellId(area.cellId)!.lng,
          averageDb: area.averageDb,
          sampleCount: area.sampleCount,
          sessionCount: area.sessionCount,
          hornEvents: area.hornEvents,
          window: window,
          windowStart: start,
          windowEnd: now,
          updatedAt: now,
          origin: RecordOrigin.demo,
        ),
    ];
  }
}

class _DemoArea {
  const _DemoArea({
    required this.cellId,
    required this.averageDb,
    required this.sampleCount,
    required this.sessionCount,
    required this.hornEvents,
  });

  final String cellId;
  final double averageDb;
  final int sampleCount;
  final int sessionCount;
  final int hornEvents;
}
