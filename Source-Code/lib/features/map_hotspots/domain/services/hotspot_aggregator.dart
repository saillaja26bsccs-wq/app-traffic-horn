import '../../../../core/constants/noise_thresholds.dart';
import '../../../../core/models/record_origin.dart';
import '../../../../core/models/record_timestamp.dart';
import '../../../../core/utils/geo_cell_utils.dart';
import '../../../monitoring/domain/models/noise_session.dart';
import '../models/noise_hotspot.dart';
import '../repositories/hotspot_repository.dart';

/// Pure, UI-independent aggregation of local sessions into noisy junction areas
/// by **broad area cell** and **coarse time bucket**.
///
/// Only real user-generated, valid sessions carrying a broad ~2.2 km cell ID
/// contribute. A bucket is published only when it reaches both
/// [RewardConstants.minSamplesForHotspot] samples and
/// [RewardConstants.minSessionsForHotspot] distinct sessions. Output contains
/// aggregate values only: no session IDs, precise coordinates, continuous
/// routes, home/work locations or individual travel histories.
class HotspotAggregator {
  const HotspotAggregator();

  /// Builds the coarse `(area, time window)` aggregates for local display.
  List<NoiseHotspot> aggregate(
    Iterable<NoiseSession> sessions, {
    required TimeWindow window,
    DateTime? now,
  }) {
    final reference = (now ?? DateTime.now()).toUtc();
    final cutoff = reference.subtract(window.lookback);
    final buckets = <_Bucket, List<NoiseSession>>{};

    for (final session in sessions) {
      final cellId = session.areaCellId;
      // Demo/sample records and untagged sessions never influence hotspots.
      if (cellId == null ||
          !GeoCellUtils.isCoarseCellId(cellId) ||
          !session.isValid ||
          !session.isUserGenerated) {
        continue;
      }
      final started = session.startedAt.toUtc();
      if (started.isBefore(cutoff) || started.isAfter(reference)) continue;
      final bucket = _Bucket.forTimestamp(
        cellId: cellId,
        timestamp: started,
        reference: reference,
        window: window,
      );
      (buckets[bucket] ??= <NoiseSession>[]).add(session);
    }

    final updatedAt = RecordTimestamp.now().utc;
    final hotspots = <NoiseHotspot>[];
    for (final entry in buckets.entries) {
      final items = entry.value;
      final sampleCount = items.fold<int>(0, (sum, s) => sum + s.sampleCount);
      if (sampleCount < RewardConstants.minSamplesForHotspot ||
          items.length < RewardConstants.minSessionsForHotspot) {
        continue;
      }
      final center = GeoCellUtils.centerForCellId(entry.key.cellId);
      if (center == null) continue;

      final weightedDb = items.fold<double>(
        0,
        (sum, s) => sum + s.averageDb * s.sampleCount,
      );
      final distinctSessions = items.map((s) => s.id).toSet().length;
      hotspots.add(
        NoiseHotspot(
          areaCellId: entry.key.cellId,
          latitude: center.lat,
          longitude: center.lng,
          averageDb: weightedDb / sampleCount,
          sampleCount: sampleCount,
          sessionCount: distinctSessions,
          hornEvents: items.fold<int>(0, (sum, s) => sum + s.hornCount),
          window: window,
          windowStart: entry.key.start,
          windowEnd: entry.key.end,
          updatedAt: updatedAt,
          origin: RecordOrigin.userGenerated,
        ),
      );
    }
    hotspots.sort((a, b) {
      final byDb = b.averageDb.compareTo(a.averageDb);
      if (byDb != 0) return byDb;
      final byCell = a.areaCellId.compareTo(b.areaCellId);
      return byCell != 0 ? byCell : a.windowStart.compareTo(b.windowStart);
    });
    return hotspots;
  }

  /// Builds the aggregate-only payload eligible for opt-in sharing.
  /// Returns an empty list when the user has not opted in, and never includes
  /// session identifiers, individual timestamps or precise positions.
  List<NoiseHotspot> buildShareableAggregates(
    Iterable<NoiseSession> sessions, {
    required bool aggregationOptIn,
    required TimeWindow window,
    DateTime? now,
  }) {
    if (!aggregationOptIn) return const <NoiseHotspot>[];
    return aggregate(sessions, window: window, now: now);
  }
}

/// Broad `(area cell, coarse time bucket)` key, aligned to UTC day boundaries
/// so buckets do not depend on the exact time the report was opened.
class _Bucket {
  const _Bucket(this.cellId, this.start, this.end);

  factory _Bucket.forTimestamp({
    required String cellId,
    required DateTime timestamp,
    required DateTime reference,
    required TimeWindow window,
  }) {
    final utc = timestamp.toUtc();
    final dayStart = DateTime.utc(utc.year, utc.month, utc.day);
    final start = window == TimeWindow.last7Days
        ? dayStart
        : dayStart.add(
            Duration(hours: (utc.difference(dayStart).inHours ~/ 6) * 6),
          );
    var end = start.add(window.bucketDuration);
    if (end.isAfter(reference)) end = reference;
    if (!end.isAfter(start)) {
      // Exact midnight boundary: fold into the preceding non-empty bucket.
      return _Bucket(
        cellId,
        reference.subtract(window.bucketDuration),
        reference,
      );
    }
    return _Bucket(cellId, start, end);
  }

  final String cellId;
  final DateTime start;
  final DateTime end;

  @override
  bool operator ==(Object other) =>
      other is _Bucket &&
      other.cellId == cellId &&
      other.start == start &&
      other.end == end;

  @override
  int get hashCode => Object.hash(cellId, start, end);
}
