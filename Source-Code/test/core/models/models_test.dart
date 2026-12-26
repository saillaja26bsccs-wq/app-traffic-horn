import 'package:flutter_test/flutter_test.dart';
import 'package:honkless/core/models/record_origin.dart';
import 'package:honkless/core/models/record_timestamp.dart';
import 'package:honkless/core/services/in_memory_local_storage.dart';
import 'package:honkless/core/services/seed_asset_loader.dart';
import 'package:honkless/features/location/domain/models/location_models.dart';
import 'package:honkless/features/map_hotspots/domain/models/hotspot_confidence.dart';
import 'package:honkless/features/map_hotspots/domain/models/noise_hotspot.dart';
import 'package:honkless/features/map_hotspots/domain/services/hotspot_aggregator.dart';
import 'package:honkless/features/monitoring/data/local_noise_session_repository.dart';
import 'package:honkless/features/monitoring/domain/models/noise_reading.dart';
import 'package:honkless/features/monitoring/domain/models/noise_session.dart';
import 'package:honkless/features/rewards/data/local_reward_repository.dart';
import 'package:honkless/features/rewards/domain/models/reward_models.dart';
import 'package:honkless/features/rewards/domain/services/reward_engine.dart';
import 'package:honkless/features/settings_privacy/domain/models/privacy_models.dart';
import 'package:honkless/features/zones/data/demo_zone_content.dart';
import 'package:honkless/features/zones/data/seed_zone_repository.dart';
import 'package:honkless/features/zones/domain/models/no_honking_zone.dart';
import 'package:honkless/shared/demo/demo_session_content.dart';

const _start = DateTime(2026, 12, 23, 10, 0);
const _end = DateTime(2026, 12, 23, 10, 10);

NoiseSession _realSession({String id = 'real-1', String? cell}) => NoiseSession(
      id: id,
      startedAt: _start,
      endedAt: _end,
      averageDb: 58,
      peakDb: 72,
      hornCount: 1,
      sampleCount: 600,
      areaCellId: cell,
    );

class _StubSeedLoader implements SeedAssetLoader {
  const _StubSeedLoader(this.data);

  final Map<String, dynamic> data;

  @override
  Future<Map<String, dynamic>> load() async => data;
}

void main() {
  group('Typed primitives', () {
    test('RecordTimestamp normalizes to UTC and parses ISO-8601', () {
      final local = DateTime(2026, 12, 23, 10, 30);
      final ts = RecordTimestamp(local);
      expect(ts.utc.isUtc, isTrue);
      expect(ts.toIso8601String(), local.toUtc().toIso8601String());
      expect(RecordTimestamp.parse(ts.toIso8601String()), ts);
      expect(ts.toLocal(), local.toLocal());
      expect(() => RecordTimestamp.parse('not-a-date'), throwsFormatException);
      expect(() => RecordTimestamp(DateTime(1999)), throwsFormatException);
      expect(() => RecordTimestamp(DateTime(2200)), throwsFormatException);
    });

    test('RecordOrigin distinguishes real user data from demo/sample', () {
      expect(RecordOrigin.fromMap(null), RecordOrigin.userGenerated);
      expect(RecordOrigin.demo.isIllustrative, isTrue);
      expect(RecordOrigin.sample.isIllustrative, isTrue);
      expect(RecordOrigin.userGenerated.isUserGenerated, isTrue);
      expect(RecordOrigin.fromMap('demo'), RecordOrigin.demo);
      expect(() => RecordOrigin.fromMap('unknown'), throwsFormatException);
    });
  });

  group('Estimated readings and sessions', () {
    test('EstimatedNoiseReading validates and serializes', () {
      final reading = EstimatedNoiseReading(
        timestamp: _start,
        db: 62.4,
        origin: RecordOrigin.sample,
      );
      expect(reading.band, NoiseBand.moderate);
      expect(reading.recordedAt.utc.isUtc, isTrue);
      final restored = EstimatedNoiseReading.fromMap(reading.toMap());
      expect(restored.db, 62.4);
      expect(restored.band, NoiseBand.moderate);
      expect(restored.origin, RecordOrigin.sample);
      expect(restored.id, reading.id);

      expect(
        () => EstimatedNoiseReading(timestamp: _start, db: -1),
        throwsFormatException,
      );
      expect(
        () => EstimatedNoiseReading(timestamp: _start, db: 200),
        throwsFormatException,
      );
      expect(
        () => EstimatedNoiseReading(
          timestamp: _start,
          db: 40,
          band: NoiseBand.veryLoud,
        ),
        throwsFormatException,
      );
    });

    test('HornEvent validates confidence and round-trips', () {
      final event = HornEvent(
        timestamp: _start,
        peakDb: 88.5,
        confidence: 0.8,
      );
      final restored = HornEvent.fromMap(event.toMap());
      expect(restored.peakDb, 88.5);
      expect(restored.confidence, 0.8);
      expect(restored.origin, RecordOrigin.userGenerated);
      expect(
        () => HornEvent(timestamp: _start, peakDb: 80, confidence: 1.2),
        throwsFormatException,
      );
    });

    test('NoiseSession validates invariants and round-trips', () {
      final session = _realSession(cell: '28.61_77.21');
      final restored = NoiseSession.fromMap(session.toMap());
      expect(restored.id, session.id);
      expect(restored.startedTimestamp.utc, _start.toUtc());
      expect(restored.endedTimestamp?.utc, _end.toUtc());
      expect(restored.averageDb, 58);
      expect(restored.peakDb, 72);
      expect(restored.areaCellId, '28.61_77.21');
      expect(restored.duration, const Duration(minutes: 10));
      expect(restored.activeDuration, const Duration(minutes: 10));
      expect(restored.pauseCount, 0);
      expect(restored.endReason, SessionEndReason.userStopped);
      expect(restored.isUserGenerated, isTrue);

      final interrupted = session.copyWith(
        activeDuration: const Duration(minutes: 7),
        pauseCount: 2,
        endReason: SessionEndReason.backgrounded,
      );
      final restoredInterrupted = NoiseSession.fromMap(interrupted.toMap());
      expect(restoredInterrupted.activeDuration, const Duration(minutes: 7));
      expect(restoredInterrupted.pauseCount, 2);
      expect(restoredInterrupted.endReason, SessionEndReason.backgrounded);
      expect(SessionEndReason.backgrounded.isInterruption, isTrue);
      expect(SessionEndReason.userStopped.isInterruption, isFalse);

      expect(
        () => NoiseSession(
          id: '',
          startedAt: _start,
          averageDb: 60,
          peakDb: 70,
          hornCount: 0,
          sampleCount: 1,
        ),
        throwsFormatException,
      );
      expect(
        () => NoiseSession(
          id: 's',
          startedAt: _end,
          endedAt: _start,
          averageDb: 60,
          peakDb: 70,
          hornCount: 0,
          sampleCount: 1,
        ),
        throwsFormatException,
      );
      expect(
        () => NoiseSession(
          id: 's',
          startedAt: _start,
          averageDb: 80,
          peakDb: 70,
          hornCount: 0,
          sampleCount: 1,
        ),
        throwsFormatException,
      );
      expect(
        () => NoiseSession(
          id: 's',
          startedAt: _start,
          endedAt: _end,
          averageDb: 60,
          peakDb: 70,
          hornCount: 0,
          sampleCount: 1,
          activeDuration: const Duration(minutes: 11),
        ),
        throwsFormatException,
      );
      expect(
        () => NoiseSession(
          id: 's',
          startedAt: _start,
          endedAt: _end,
          averageDb: 60,
          peakDb: 70,
          hornCount: 0,
          sampleCount: 1,
          areaCellId: '28.6139_77.2090',
        ),
        throwsFormatException,
      );
      expect(DemoSessionContent.demoSession.origin, RecordOrigin.demo);
      expect(DemoSessionContent.demoSession.isIllustrative, isTrue);
    });
  });

  group('Coarse areas and hotspot summaries', () {
    test('CoarseAreaCell validates bounds and serializes', () {
      final cell = CoarseAreaCell(
        id: '28.61_77.21',
        centerLat: 28.61,
        centerLng: 77.21,
        resolvedAt: _start,
      );
      final restored = CoarseAreaCell.fromMap(cell.toMap());
      expect(restored.id, cell.id);
      expect(restored.resolvedTimestamp?.utc, _start.toUtc());
      expect(restored.origin, RecordOrigin.userGenerated);
      expect(
        () => CoarseAreaCell(id: 'x', centerLat: 91, centerLng: 0),
        throwsFormatException,
      );
      expect(
        () => CoarseAreaCell(
          id: '28.6139_77.2090',
          centerLat: 28.6139,
          centerLng: 77.209,
        ),
        throwsFormatException,
      );

      final point = LocationPoint(
        latitude: 28.61,
        longitude: 77.21,
        accuracyMeters: 20,
        timestamp: _start,
      );
      expect(point.recordedAt.utc, _start.toUtc());
      expect(
        () => LocationPoint(
          latitude: 28.61,
          longitude: 181,
          timestamp: _start,
        ),
        throwsFormatException,
      );
    });

    test('NoiseHotspot validates window and origin round-trips', () {
      final hotspot = NoiseHotspot(
        areaCellId: '28.61_77.21',
        latitude: 28.61,
        longitude: 77.21,
        averageDb: 68.2,
        sampleCount: 25,
        sessionCount: 4,
        hornEvents: 3,
        windowStart: _start,
        windowEnd: _end,
        updatedAt: _end,
        window: TimeWindow.last24Hours,
        origin: RecordOrigin.sample,
      );
      expect(hotspot.hasSufficientData, isTrue);
      expect(hotspot.confidence, HotspotConfidence.moderate);
      expect(hotspot.coverageSummary, contains('4 distinct sessions'));
      final restored = NoiseHotspot.fromMap(hotspot.toMap());
      expect(restored.origin, RecordOrigin.sample);
      expect(restored.sessionCount, 4);
      expect(restored.window, TimeWindow.last24Hours);
      expect(restored.updatedTimestamp.utc, _end.toUtc());
      expect(restored.averageDb, 68.2);
      expect(
        () => NoiseHotspot(
          areaCellId: 'c',
          latitude: 0,
          longitude: 0,
          averageDb: 60,
          sampleCount: 1,
          hornEvents: 0,
          windowStart: _end,
          windowEnd: _start,
          updatedAt: _end,
        ),
        throwsFormatException,
      );
      expect(
        () => NoiseHotspot(
          areaCellId: '28.61_77.21',
          latitude: 28.6139,
          longitude: 77.209,
          averageDb: 60,
          sampleCount: 30,
          hornEvents: 0,
          windowStart: _start,
          windowEnd: _end,
          updatedAt: _end,
        ),
        throwsFormatException,
      );
      expect(
        () => NoiseHotspot(
          areaCellId: '28.61_77.21',
          latitude: 28.61,
          longitude: 77.21,
          averageDb: 60,
          sampleCount: 30,
          sessionCount: 0,
          hornEvents: 0,
          windowStart: _start,
          windowEnd: _end,
          updatedAt: _end,
        ),
        throwsFormatException,
      );
    });

    test('single reading never qualifies as evidence of a noisy junction', () {
      final single = NoiseHotspot(
        areaCellId: '28.61_77.21',
        latitude: 28.61,
        longitude: 77.21,
        averageDb: 95,
        sampleCount: 1,
        sessionCount: 1,
        hornEvents: 1,
        windowStart: _start,
        windowEnd: _end,
        updatedAt: _end,
      );
      expect(single.isSingleReading, isTrue);
      expect(single.confidence, HotspotConfidence.low);
      expect(single.hasSufficientData, isFalse);
      expect(
        HotspotConfidence.forAggregate(sampleCount: 20, sessionCount: 1),
        HotspotConfidence.low,
      );
      expect(
        HotspotConfidence.forAggregate(sampleCount: 120, sessionCount: 7),
        HotspotConfidence.high,
      );
    });
  });

  group('Zones, rewards and preferences', () {
    test('NoHonkingZone validates attribution, categories and demonstrations',
        () async {
      final demonstration = NoHonkingZone(
        id: 'z1',
        name: 'Demonstration: Hospital area (example)',
        category: ZoneCategory.hospital,
        latitude: 28.61,
        longitude: 77.21,
        radiusMeters: 120,
        ruleText: ZoneDemoContent.ruleText,
        status: ZoneStatus.pending,
        source: ZoneDemoContent.source,
        updatedAt: _start,
        origin: RecordOrigin.sample,
      );
      final restored = NoHonkingZone.fromMap(demonstration.toMap());
      expect(restored.origin, RecordOrigin.sample);
      expect(restored.category, ZoneCategory.hospital);
      expect(restored.source, ZoneDemoContent.source);
      expect(restored.updatedTimestamp.utc, _start.toUtc());
      expect(restored.status, ZoneStatus.pending);
      expect(restored.isDemonstration, isTrue);
      expect(restored.isOfficial, isFalse);

      final verifiedOfficial = NoHonkingZone(
        id: 'official-1',
        name: 'Attributed official zone',
        category: ZoneCategory.school,
        latitude: 28.62,
        longitude: 77.20,
        radiusMeters: 80,
        ruleText: 'Rule text from the attributed authority',
        status: ZoneStatus.verified,
        source: 'Municipal traffic authority notice 42/2026',
        verifier: 'City traffic office',
        verifiedAt: _start,
        updatedAt: _end,
        origin: RecordOrigin.userGenerated,
      );
      expect(verifiedOfficial.isOfficial, isTrue);
      expect(verifiedOfficial.verifiedTimestamp?.utc, _start.toUtc());

      expect(
        () => NoHonkingZone(
          id: 'z',
          name: 'Bad',
          category: ZoneCategory.other,
          latitude: 0,
          longitude: 0,
          radiusMeters: 0,
          ruleText: 'No horn',
          status: ZoneStatus.pending,
          source: ZoneDemoContent.source,
          updatedAt: _start,
        ),
        throwsFormatException,
      );
      expect(
        () => NoHonkingZone(
          id: 'z',
          name: 'Unverified',
          category: ZoneCategory.other,
          latitude: 0,
          longitude: 0,
          radiusMeters: 50,
          ruleText: 'No horn',
          status: ZoneStatus.verified,
          source: 'Authority',
          updatedAt: _start,
        ),
        throwsFormatException,
      );
      expect(
        () => NoHonkingZone(
          id: 'z',
          name: 'Sample claiming verification',
          category: ZoneCategory.other,
          latitude: 0,
          longitude: 0,
          radiusMeters: 50,
          ruleText: 'Official restriction',
          status: ZoneStatus.verified,
          source: 'Authority',
          verifier: 'Authority',
          verifiedAt: _start,
          updatedAt: _start,
          origin: RecordOrigin.sample,
        ),
        throwsFormatException,
      );

      // Even if raw seed data asserts official restrictions or verification,
      // the repository strips them into clearly labelled demonstrations.
      final rawAuthorityLike = <String, Object?>{
        ...demonstration.toMap(),
        'id': 'raw-1',
        'ruleText': 'Official no-honking restriction within 500 m',
        'effectiveHours': '24/7',
        'status': 'verified',
        'source': 'Invented authority',
        'verifier': 'Invented verifier',
        'verifiedAt': _start.toUtc().toIso8601String(),
      };
      final repo = SeedZoneRepository(
        const _StubSeedLoader(<String, dynamic>{
          'zones': <Object?>[rawAuthorityLike],
        }),
      );
      final zones = await repo.listZones();
      expect(zones, hasLength(1));
      expect(zones.first.origin, RecordOrigin.sample);
      expect(zones.first.status, ZoneStatus.pending);
      expect(zones.first.isDemonstration, isTrue);
      expect(zones.first.isOfficial, isFalse);
      expect(zones.first.ruleText, ZoneDemoContent.ruleText);
      expect(zones.first.effectiveHours, isNull);
      expect(zones.first.source, ZoneDemoContent.source);
      expect(zones.first.verifier, isNull);
      expect(zones.first.verifiedAt, isNull);

      await repo.submitSuggestion(
        demonstration.copyWith(id: 'user-z1', origin: RecordOrigin.demo),
      );
      final updated = await repo.listZones();
      expect(updated.last.origin, RecordOrigin.userGenerated);
      expect(updated.last.status, ZoneStatus.pending);
      expect(updated.last.source, ZoneDemoContent.suggestionSource);
      expect(updated.last.verifier, isNull);
      expect(updated.last.verifiedAt, isNull);
    });

    test('RewardEvent enforces breakdown sum and round-trips', () {
      final breakdown = RewardBreakdown(
        eligible: true,
        policyVersion: 'v1',
        quietDrivingPoints: 20,
        lowHonkingPoints: 10,
        improvementBonusPoints: 5,
        totalPoints: 35,
        reason: 'Calculated using published v1 rules.',
      );
      final event = RewardEvent(
        id: 'rw-1',
        sessionId: 'real-1',
        createdAt: _end,
        breakdown: breakdown,
      );
      final restored = RewardEvent.fromMap(event.toMap());
      expect(restored.createdTimestamp.utc, _end.toUtc());
      expect(restored.breakdown.totalPoints, 35);
      expect(restored.origin, RecordOrigin.userGenerated);
      expect(restored.claimKey, 'reward:v1:real-1');
      expect(
        () => RewardBreakdown(
          eligible: true,
          policyVersion: 'v1',
          quietDrivingPoints: 20,
          lowHonkingPoints: 10,
          improvementBonusPoints: 5,
          totalPoints: 99,
          reason: 'bad',
        ),
        throwsFormatException,
      );
      expect(
        RewardProfile.fromMap(const RewardProfile(totalPoints: 35, tier: 'Bronze').toMap()).totalPoints,
        35,
      );
    });

    test('PrivacyConsent / UserPreferences validates and round-trips', () {
      const prefs = UserPreferences(
        onboardingCompleted: true,
        locationDeclined: true,
        aggregationOptIn: false,
      );
      final map = prefs.toMap(prefix: 'honkless.consent.');
      expect(
        PrivacyConsent.fromMap(map, prefix: 'honkless.consent.'),
        prefs,
      );
      expect(prefs.aggregationOptIn, isFalse);
      expect(
        () => PrivacyConsent.fromMap(<String, Object?>{'aggregationOptIn': 'yes'}),
        throwsFormatException,
      );
    });
  });

  group('Demo/sample records cannot contaminate real user data', () {
    test('session repository rejects demo writes and hides legacy demo rows', () async {
      final database = InMemoryLocalDatabase();
      await database.initialize();
      final repo = LocalNoiseSessionRepository(database);
      await repo.saveSession(_realSession());
      await database.put(
        'noise_sessions',
        'demo-session',
        DemoSessionContent.demoSession.toMap(),
      );

      expect(() => repo.saveSession(DemoSessionContent.demoSession), throwsA(isA<ArgumentError>()));
      final sessions = await repo.getRecentSessions();
      expect(sessions.map((s) => s.id), ['real-1']);
    });

    test('reward repository ignores illustrative events', () async {
      final database = InMemoryLocalDatabase();
      await database.initialize();
      final repo = LocalRewardRepository(database);
      final breakdown = RewardBreakdown(
        eligible: true,
        policyVersion: 'v1',
        quietDrivingPoints: 20,
        lowHonkingPoints: 10,
        improvementBonusPoints: 0,
        totalPoints: 30,
        reason: 'Real session',
      );
      await repo.saveTransaction(
        RewardEvent(
          id: 'real-rw',
          sessionId: 'real-1',
          createdAt: _end,
          breakdown: breakdown,
        ),
      );
      await database.put(
        'reward_transactions',
        'demo-rw',
        RewardEvent(
          id: 'demo-rw',
          sessionId: 'demo-session',
          createdAt: _end,
          breakdown: breakdown,
          origin: RecordOrigin.demo,
        ).toMap(),
      );
      expect((await repo.getHistory()).map((e) => e.id), ['real-rw']);
      expect((await repo.getProfile()).totalPoints, 30);
      expect(
        () => repo.saveTransaction(
          RewardEvent(
            id: 'sample-rw',
            sessionId: 's',
            createdAt: _end,
            breakdown: breakdown,
            origin: RecordOrigin.sample,
          ),
        ),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('aggregator and reward engine ignore demo sessions', () {
      final demoWithCell = DemoSessionContent.demoSession.copyWith(
        areaCellId: '28.61_77.21',
        sampleCount: 1000,
      );
      final hotspots = const HotspotAggregator().aggregate(
        [
          demoWithCell,
          _realSession(id: 'real-1', cell: '28.60_77.20'),
          _realSession(id: 'real-2', cell: '28.60_77.20'),
          _realSession(id: 'real-3', cell: '28.60_77.20'),
        ],
        window: TimeWindow.last7Days,
        now: DateTime.utc(2026, 12, 23, 12),
      );
      expect(hotspots, hasLength(1));
      expect(hotspots.first.sampleCount, 1800);
      expect(hotspots.first.origin, RecordOrigin.userGenerated);

      final reward = const RewardEngine().evaluate(
        session: demoWithCell,
        quietRatio: 1,
        hornEventsPer10Min: 0,
        improvementBonusEligible: false,
      );
      expect(reward.eligible, isFalse);
      expect(reward.totalPoints, 0);
    });
  });
}
