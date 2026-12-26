import 'package:flutter_test/flutter_test.dart';
import 'package:honkless/features/map_hotspots/data/local_hotspot_repository.dart';
import 'package:honkless/features/map_hotspots/domain/models/noise_hotspot.dart';
import 'package:honkless/features/monitoring/domain/models/noise_session.dart';
import 'package:honkless/features/monitoring/domain/repositories/noise_session_repository.dart';

class _CountingSessionRepository implements NoiseSessionRepository {
  _CountingSessionRepository(this.sessions);

  List<NoiseSession> sessions;
  int reads = 0;

  @override
  Future<void> saveSession(NoiseSession session) async {
    sessions = <NoiseSession>[...sessions, session];
  }

  @override
  Future<List<NoiseSession>> getRecentSessions({int limit = 50}) async {
    reads++;
    return sessions.take(limit).toList();
  }

  @override
  Future<void> deleteAll() async {
    sessions = const [];
  }
}

void main() {
  test('reads local session rows once until invalidated', () async {
    final sessions = _CountingSessionRepository(const []);
    final repository = LocalHotspotRepository(sessions);

    await repository.getHotspots(TimeWindow.last24Hours);
    await repository.getHotspots(TimeWindow.last7Days);
    expect(sessions.reads, 1);

    await repository.invalidate();
    final added = NoiseSession(
      id: 'new-session',
      startedAt: DateTime.utc(2026, 12, 24, 10),
      endedAt: DateTime.utc(2026, 12, 24, 10, 6),
      averageDb: 62,
      peakDb: 80,
      hornCount: 0,
      sampleCount: 360,
      areaCellId: '12.34',
    );
    await sessions.saveSession(added);
    await repository.getHotspots(TimeWindow.last24Hours);
    expect(sessions.reads, 2);
  });
}
