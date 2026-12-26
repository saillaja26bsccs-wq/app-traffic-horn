import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honkless/core/services/in_memory_local_storage.dart';
import 'package:honkless/core/theme/app_theme.dart';
import 'package:honkless/features/monitoring/data/local_noise_session_repository.dart';
import 'package:honkless/features/monitoring/domain/models/noise_session.dart';
import 'package:honkless/features/monitoring/domain/repositories/noise_session_repository.dart';
import 'package:honkless/features/monitoring/presentation/screens/session_history_screen.dart';
import 'package:honkless/features/rewards/data/local_reward_repository.dart';
import 'package:honkless/features/rewards/domain/models/reward_models.dart';
import 'package:honkless/features/rewards/domain/repositories/reward_repository.dart';
import 'package:honkless/features/zones/data/local_saved_zone_repository.dart';
import 'package:honkless/features/zones/domain/models/no_honking_zone.dart';
import 'package:honkless/features/zones/domain/models/saved_zone_bookmark.dart';
import 'package:honkless/features/zones/domain/repositories/saved_zone_repository.dart';
import 'package:honkless/features/zones/domain/repositories/zone_repository.dart';

Widget _pump(Widget child) => MaterialApp(theme: AppTheme.light(), home: child);

NoiseSession _session({
  String id = 's1',
  String? label,
  String? areaCellId = '28.61_77.21',
}) =>
    NoiseSession(
      id: id,
      startedAt: DateTime.utc(2026, 5, 1, 8),
      endedAt: DateTime.utc(2026, 5, 1, 8, 6),
      averageDb: 52.5,
      peakDb: 60,
      hornCount: 0,
      sampleCount: 360,
      areaCellId: areaCellId,
      label: label,
    );

NoHonkingZone _zone({String id = 'demo-hospital-area'}) => NoHonkingZone(
      id: id,
      name: 'Demonstration: Hospital area (example)',
      category: ZoneCategory.hospital,
      latitude: 28.61,
      longitude: 77.21,
      radiusMeters: 150,
      ruleText: 'Demonstration example only.',
      status: ZoneStatus.pending,
      source: 'Demonstration data (not an official source)',
      updatedAt: DateTime.utc(2026, 1, 1),
    );

class _StubZoneRepository implements ZoneRepository {
  const _StubZoneRepository(this.zones, {this.error});

  final List<NoHonkingZone> zones;
  final Object? error;

  @override
  Future<List<NoHonkingZone>> listZones() async {
    if (error != null) throw error!;
    return zones;
  }

  @override
  Future<void> submitSuggestion(NoHonkingZone zone) async {}
}

class _StubSessionRepository implements UserDataSessionRepository {
  _StubSessionRepository(this.sessions, {this.error});

  final List<NoiseSession> sessions;
  final Object? error;

  @override
  Future<void> saveSession(NoiseSession session) async {}

  @override
  Future<List<NoiseSession>> getRecentSessions({int limit = 50}) async {
    if (error != null) throw error!;
    return sessions.take(limit).toList();
  }

  @override
  Future<void> updateSession(
    String id, {
    required String? label,
    required bool clearLabel,
    required bool clearAreaCell,
  }) async {}

  @override
  Future<void> deleteSession(String id) async {}

  @override
  Future<void> deleteAll() async {}
}

class _DelayedSessionRepository implements UserDataSessionRepository {
  final Completer<List<NoiseSession>> completer = Completer();

  @override
  Future<void> saveSession(NoiseSession session) async {}

  @override
  Future<List<NoiseSession>> getRecentSessions({int limit = 50}) =>
      completer.future;

  @override
  Future<void> updateSession(
    String id, {
    required String? label,
    required bool clearLabel,
    required bool clearAreaCell,
  }) async {}

  @override
  Future<void> deleteSession(String id) async {}

  @override
  Future<void> deleteAll() async {}
}

void main() {
  testWidgets('shows loading then labelled demo summary when no real sessions',
      (tester) async {
    final repo = _DelayedSessionRepository();
    await tester.pumpWidget(
      _pump(SessionHistoryScreen(
        repository: repo,
        bookmarkRepository: LocalSavedZoneRepository(InMemoryLocalDatabase()),
        zoneRepository: _StubZoneRepository(const []),
      )),
    );
    await tester.pump();
    expect(find.text('Loading your sessions…'), findsOneWidget);

    repo.completer.complete(const []);
    await tester.pumpAndSettle();
    expect(find.text('Minimal local data — no audio saved'), findsOneWidget);
    expect(find.text('Demo session (illustrative)'), findsOneWidget);
    expect(find.text('Demo'), findsWidgets);
    expect(find.text('Delete all measurement summaries'), findsNothing);
  });

  testWidgets('views, edits label, clears coarse area and deletes a session',
      (tester) async {
    final db = InMemoryLocalDatabase();
    final sessions = LocalNoiseSessionRepository(db);
    final rewards = LocalRewardRepository(db);
    final bookmarks = LocalSavedZoneRepository(db);
    await sessions.saveSession(_session());
    await rewards.saveTransaction(RewardEvent(
      id: 'rw1',
      sessionId: 's1',
      createdAt: DateTime.utc(2026, 5, 1, 9),
      breakdown: const RewardBreakdown(
        eligible: true,
        policyVersion: 'v1',
        quietDrivingPoints: 20,
        lowHonkingPoints: 0,
        improvementBonusPoints: 0,
        totalPoints: 20,
        reason: 'Quiet average',
      ),
    ));

    var changes = 0;
    await tester.pumpWidget(
      _pump(SessionHistoryScreen(
        repository: sessions,
        rewardRepository: rewards,
        bookmarkRepository: bookmarks,
        zoneRepository: _StubZoneRepository(const []),
        onDataChanged: () => changes++,
      )),
    );
    await tester.pumpAndSettle();
    expect(find.text('1 saved measurement summary'), findsOneWidget);
    expect(find.text('52.5 dB rel.'), findsWidgets);
    expect(find.text('Edit label / area'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);

    // Edit label and remove the optional broad area cell.
    await tester.tap(find.text('Edit label / area'));
    await tester.pumpAndSettle();
    expect(find.text('Estimated levels, UTC timestamps and validity are derived and cannot be edited.'), findsOneWidget);
    await tester.enterText(
      find.byType(TextField),
      'Morning ride',
    );
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    final updated = await sessions.getRecentSessions();
    expect(updated.single.label, 'Morning ride');
    expect(updated.single.areaCellId, isNull);
    expect(updated.single.averageDb, 52.5);
    expect(updated.single.startedAt, DateTime.utc(2026, 5, 1, 8));
    expect(changes, 1);
    expect(find.text('Morning ride'), findsWidgets);

    // Delete the summary; the linked reward claim must also disappear.
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Delete measurement summary?'), findsOneWidget);
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();
    expect(await sessions.getRecentSessions(), isEmpty);
    expect(await rewards.getHistory(), isEmpty);
    expect(changes, 2);
  });

  testWidgets('deletes all measurement summaries with confirmation',
      (tester) async {
    final db = InMemoryLocalDatabase();
    final sessions = LocalNoiseSessionRepository(db);
    await sessions.saveSession(_session(id: 's1'));
    await sessions.saveSession(_session(id: 's2'));

    await tester.pumpWidget(
      _pump(SessionHistoryScreen(
        repository: sessions,
        rewardRepository: LocalRewardRepository(db),
        bookmarkRepository: LocalSavedZoneRepository(db),
        zoneRepository: _StubZoneRepository(const []),
      )),
    );
    await tester.pumpAndSettle();
    expect(find.text('2 saved measurement summaries'), findsOneWidget);

    await tester.tap(find.text('Delete all measurement summaries'));
    await tester.pumpAndSettle();
    expect(find.text('Delete all measurement summaries?'), findsOneWidget);
    await tester.tap(find.text('Delete all').last);
    await tester.pumpAndSettle();
    expect(await sessions.getRecentSessions(), isEmpty);
    expect(find.text('Demo session (illustrative)'), findsOneWidget);
  });

  testWidgets('shows session loading error with retry', (tester) async {
    final repo = _StubSessionRepository(const [], error: StateError('disk full'));
    await tester.pumpWidget(
      _pump(SessionHistoryScreen(
        repository: repo,
        bookmarkRepository: LocalSavedZoneRepository(InMemoryLocalDatabase()),
        zoneRepository: _StubZoneRepository(const []),
      )),
    );
    await tester.pumpAndSettle();
    expect(find.text('Unable to load measurement summaries'), findsOneWidget);
    expect(find.textContaining('disk full'), findsWidgets);
    expect(find.text('Try again'), findsOneWidget);
  });

  testWidgets('bookmarks, edits label, removes bookmarks and shows read-only zone info',
      (tester) async {
    final db = InMemoryLocalDatabase();
    final bookmarks = LocalSavedZoneRepository(db);
    final zones = _StubZoneRepository([_zone()], error: null);
    final zone = _zone();
    await bookmarks.saveBookmark(
      SavedZoneBookmark(zoneId: zone.id, savedAt: DateTime.utc(2026, 5, 2, 10)),
    );

    await tester.pumpWidget(
      _pump(SessionHistoryScreen(
        initialTab: HistoryTab.savedPlaces,
        repository: LocalNoiseSessionRepository(db),
        bookmarkRepository: bookmarks,
        zoneRepository: zones,
        rewardRepository: LocalRewardRepository(db),
      )),
    );
    await tester.pumpAndSettle();
    expect(find.text('Saved places store minimal data'), findsOneWidget);
    expect(find.text('1 saved place'), findsOneWidget);
    expect(find.text('Demonstration: Hospital area (example)'), findsWidgets);
    expect(find.textContaining('2026-05-02 10:00 UTC'), findsOneWidget);
    expect(find.text('Demonstration entry — not an official no-honking restriction.'), findsOneWidget);
    expect(find.text('Edit label'), findsOneWidget);
    expect(find.text('Remove'), findsOneWidget);

    await tester.tap(find.text('Edit label'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Clinic nearby');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    final stored = await bookmarks.listBookmarks();
    expect(stored.single.label, 'Clinic nearby');
    expect(stored.single.zoneId, zone.id);
    expect(find.text('Clinic nearby'), findsWidgets);

    // Verify minimal persisted row even after editing.
    final row = (await db.getAll('zone_bookmarks')).single;
    expect(row.keys, unorderedEquals(['zoneId', 'label', 'savedAt']));

    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(find.text('Remove saved place?'), findsOneWidget);
    await tester.tap(find.text('Remove').last);
    await tester.pumpAndSettle();
    expect(await bookmarks.listBookmarks(), isEmpty);
    expect(find.text('No saved places yet'), findsOneWidget);
  });

  testWidgets('shows saved-place load error and empty-state action to zones',
      (tester) async {
    var openedZones = 0;
    await tester.pumpWidget(
      _pump(SessionHistoryScreen(
        initialTab: HistoryTab.savedPlaces,
        repository: LocalNoiseSessionRepository(InMemoryLocalDatabase()),
        bookmarkRepository: LocalSavedZoneRepository(InMemoryLocalDatabase()),
        zoneRepository: _StubZoneRepository(
          const [],
          error: StateError('seed asset missing'),
        ),
        onOpenZones: () => openedZones++,
      )),
    );
    await tester.pumpAndSettle();
    expect(find.text('Unable to load saved places'), findsOneWidget);
    expect(find.textContaining('seed asset missing'), findsWidgets);
    expect(find.text('Try again'), findsOneWidget);

    // Recover with a working zone repository and check the empty-state action.
    await tester.pumpWidget(
      _pump(SessionHistoryScreen(
        initialTab: HistoryTab.savedPlaces,
        repository: LocalNoiseSessionRepository(InMemoryLocalDatabase()),
        bookmarkRepository: LocalSavedZoneRepository(InMemoryLocalDatabase()),
        zoneRepository: _StubZoneRepository(const []),
        onOpenZones: () => openedZones++,
      )),
    );
    await tester.pumpAndSettle();
    expect(find.text('No saved places yet'), findsOneWidget);
    await tester.tap(find.text('Browse no-honking zones'));
    expect(openedZones, 1);
  });

  testWidgets('switches between measurement summaries and saved places',
      (tester) async {
    await tester.pumpWidget(
      _pump(SessionHistoryScreen(
        repository: LocalNoiseSessionRepository(InMemoryLocalDatabase()),
        bookmarkRepository: LocalSavedZoneRepository(InMemoryLocalDatabase()),
        zoneRepository: _StubZoneRepository(const []),
      )),
    );
    await tester.pumpAndSettle();
    expect(find.text('Demo session (illustrative)'), findsOneWidget);
    await tester.tap(find.text('Saved places'));
    await tester.pumpAndSettle();
    expect(find.text('No saved places yet'), findsOneWidget);
    await tester.tap(find.text('Measurement summaries'));
    await tester.pumpAndSettle();
    expect(find.text('Demo session (illustrative)'), findsOneWidget);
  });
}
