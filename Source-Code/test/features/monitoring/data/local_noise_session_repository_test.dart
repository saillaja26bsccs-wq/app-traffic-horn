import 'package:flutter_test/flutter_test.dart';
import 'package:honkless/core/models/model_validation.dart';
import 'package:honkless/core/models/record_origin.dart';
import 'package:honkless/core/services/in_memory_local_storage.dart';
import 'package:honkless/features/monitoring/data/local_noise_session_repository.dart';
import 'package:honkless/features/monitoring/domain/models/noise_session.dart';

NoiseSession _session({
  String id = 'session-1',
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

void main() {
  test('stores only minimal numeric summary, optional label and coarse cell',
      () async {
    final db = InMemoryLocalDatabase();
    final repo = LocalNoiseSessionRepository(db);
    await repo.saveSession(_session(label: 'Morning commute'));

    final rows = await db.getAll('noise_sessions');
    expect(rows, hasLength(1));
    expect(rows.single.keys, unorderedEquals([
          'id',
          'startedAt',
          'endedAt',
          'averageDb',
          'peakDb',
          'hornCount',
          'sampleCount',
          'areaCellId',
          'isValid',
          'origin',
          'activeDurationSeconds',
          'pauseCount',
          'endReason',
          'label',
        ]));
    expect(rows.single['label'], 'Morning commute');
    expect(rows.single['origin'], RecordOrigin.userGenerated.name);
    for (final key in rows.single.keys) {
      expect(key, isNot(contains('audio')));
      expect(key, isNot(contains('pcm')));
      expect(rows.single[key], isNot(isA<List<int>>()));
    }
  });

  test('refuses to persist illustrative sessions as user data', () async {
    final db = InMemoryLocalDatabase();
    final repo = LocalNoiseSessionRepository(db);
    final demo = _session().copyWith(origin: RecordOrigin.demo);

    expect(() => repo.saveSession(demo), throwsArgumentError);
    expect(await db.getAll('noise_sessions'), isEmpty);
  });

  test('edits only personal label and removes coarse area cell', () async {
    final db = InMemoryLocalDatabase();
    final repo = LocalNoiseSessionRepository(db);
    final original = _session();
    await repo.saveSession(original);

    await repo.updateSession(
      original.id,
      label: '  Quiet street  ',
      clearLabel: false,
      clearAreaCell: false,
    );
    var row = (await db.getAll('noise_sessions')).single;
    expect(row['label'], 'Quiet street');
    expect(row['areaCellId'], '28.61_77.21');

    await repo.updateSession(
      original.id,
      label: null,
      clearLabel: true,
      clearAreaCell: true,
    );
    row = (await db.getAll('noise_sessions')).single;
    expect(row.containsKey('label'), isFalse);
    expect(row['areaCellId'], isNull);
    expect(row['averageDb'], original.averageDb);
    expect(row['startedAt'], original.startedTimestamp.toIso8601String());
    expect(row['peakDb'], original.peakDb);
    expect(row['sampleCount'], original.sampleCount);
  });

  test('rejects overlong personal labels', () {
    expect(
      () => _session(label: 'x' * (ModelValidation.maxPersonalLabelLength + 1)),
      throwsFormatException,
    );
  });

  test('deletes a single session or all sessions', () async {
    final db = InMemoryLocalDatabase();
    final repo = LocalNoiseSessionRepository(db);
    await repo.saveSession(_session(id: 'a'));
    await repo.saveSession(_session(id: 'b'));

    await repo.deleteSession('a');
    expect((await repo.getRecentSessions()).map((s) => s.id), ['b']);

    await repo.deleteAll();
    expect(await db.getAll('noise_sessions'), isEmpty);
  });

  test('ignores edits and deletes of illustrative rows', () async {
    final db = InMemoryLocalDatabase();
    final repo = LocalNoiseSessionRepository(db);
    final demo = _session().copyWith(origin: RecordOrigin.demo);
    await db.put('noise_sessions', demo.id, demo.toMap());

    await repo.updateSession(
      demo.id,
      label: 'mutated',
      clearLabel: false,
      clearAreaCell: true,
    );
    await repo.deleteSession(demo.id);
    final row = (await db.getAll('noise_sessions')).single;
    expect(row['label'], isNull);
    expect(row['areaCellId'], '28.61_77.21');
  });
}
