import '../../monitoring/domain/models/noise_session.dart';
import '../../monitoring/domain/repositories/noise_session_repository.dart';
import '../domain/models/noise_hotspot.dart';
import '../domain/repositories/hotspot_repository.dart';
import '../domain/services/hotspot_aggregator.dart';

/// Offline-first hotspot data source: derives aggregated noisy junction areas
/// from locally stored sessions via the pure [HotspotAggregator].
///
/// Session rows are read from [NoiseSessionRepository] at most once until
/// [invalidate] is called, so switching time windows or toggling the demo view
/// does not repeatedly deserialize the same SQLite rows. Aggregation itself
/// runs fresh per call with the current clock so time buckets stay accurate.
class LocalHotspotRepository implements HotspotRepository {
  LocalHotspotRepository(this._sessions)
      : _aggregator = const HotspotAggregator();

  final NoiseSessionRepository _sessions;
  final HotspotAggregator _aggregator;
  List<NoiseSession>? _sessionsCache;

  /// Invalidates the cached session rows after user-controlled history changes
  /// (edit, delete, clear data) or a new session is saved.
  void invalidate() => _sessionsCache = null;

  @override
  Future<List<NoiseHotspot>> getHotspots(TimeWindow window) async {
    final sessions = _sessionsCache ??=
        await _sessions.getRecentSessions(limit: 500);
    return _aggregator.aggregate(sessions, window: window);
  }
}
