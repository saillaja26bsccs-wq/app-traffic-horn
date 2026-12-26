import 'package:flutter_test/flutter_test.dart';
import 'package:honkless/core/models/model_validation.dart';
import 'package:honkless/core/models/record_origin.dart';
import 'package:honkless/core/models/record_timestamp.dart';
import 'package:honkless/features/map_hotspots/domain/models/noise_hotspot.dart';
import 'package:honkless/features/map_hotspots/domain/models/time_window.dart';
import 'package:honkless/features/monitoring/domain/models/noise_session.dart';
import 'package:honkless/features/zones/domain/models/no_honking_zone.dart';

const _start = DateTime.utc(2026, 12, 24, 10, 0);
const _end = DateTime.utc(2026, 12, 24, 10, 10);

NoiseSession _session({
  String id = 'session-1',
  double averageDb = 58,
  double peakDb = 72,
  int sampleCount = 300,
  int hornCount = 1,
  String? areaCellId = '28.60_77.20',
  DateTime? startedAt,
  DateTime? endedAt,
  Duration? activeDuration,
  String? label,
  RecordOrigin origin = RecordOrigin.userGenerated,
}) =>
    NoiseSession(
      id: id,
      startedAt: startedAt ?? _start,
      endedAt: endedAt ?? _end,
      averageDb: averageDb,
      peakDb: peakDb,
      hornCount: hornCount,
      sampleCount: sampleCount,
      areaCellId: areaCellId,
      activeDuration: activeDuration,
      label: label,
      origin: origin,
    );

NoiseHotspot _hotspot({
  String areaCellId = '28.60_77.20',
  double latitude = 28.60,
  double longitude = 77.20,
  int sampleCount = 20,
  int sessionCount = 3,
  int hornEvents = 2,
  double averageDb = 65,
}) =>
    NoiseHotspot(
      areaCellId: areaCellId,
      latitude: latitude,
      longitude: longitude,
      averageDb: averageDb,
      sampleCount: sampleCount,
      sessionCount: sessionCount,
      hornEvents: hornEvents,
      window: TimeWindow.last24Hours,
      windowStart: DateTime.utc(2026, 12, 24, 6),
      windowEnd: DateTime.utc(2026, 12, 24, 12),
      updatedAt: DateTime.utc(2026, 12, 24, 12),
    );

void main() {
  group('ModelValidation — strings', () {
    test('nonEmptyString accepts normal and exact maxLength boundary', () {
      expect(ModelValidation.nonEmptyString('ok', 'name'), 'ok');
      expect(
        ModelValidation.nonEmptyString('  padded  ', 'name'),
        '  padded  ',
      );
      expect(
        ModelValidation.nonEmptyString('12345', 'name', maxLength: 5),
        '12345',
      );
    });

    test('nonEmptyString rejects empty, whitespace, null, non-string and overflow',
        () {
      for (final value in <Object?>[
        null,
        '',
        '   ',
        '\n\t',
        42,
        true,
        <String>['x'],
      ]) {
        expect(
          () => ModelValidation.nonEmptyString(value, 'name'),
          throwsFormatException,
          reason: '$value',
        );
      }
      expect(
        () => ModelValidation.nonEmptyString('123456', 'name', maxLength: 5),
        throwsFormatException,
      );
    });

    test('optionalString accepts null and rejects blank or overlong values', () {
      expect(ModelValidation.optionalString(null, 'label'), isNull);
      expect(ModelValidation.optionalString('Home', 'label'), 'Home');
      expect(
        () => ModelValidation.optionalString('  ', 'label'),
        throwsFormatException,
      );
      expect(
        () => ModelValidation.optionalString(
          'x' * (ModelValidation.maxPersonalLabelLength + 1),
          'label',
          maxLength: ModelValidation.maxPersonalLabelLength,
        ),
        throwsFormatException,
      );
    });
  });

  group('ModelValidation — numbers', () {
    test('finiteDouble accepts ints and inclusive min/max boundaries', () {
      expect(ModelValidation.finiteDouble(3, 'x'), 3.0);
      expect(
        ModelValidation.finiteDouble(0, 'x', min: 0, max: 10),
        0.0,
      );
      expect(
        ModelValidation.finiteDouble(10, 'x', min: 0, max: 10),
        10.0,
      );
    });

    test('finiteDouble rejects NaN, infinity, non-numbers and out-of-range', () {
      for (final value in <Object?>[
        null,
        '3',
        double.nan,
        double.infinity,
        -double.infinity,
        -0.1,
        10.1,
      ]) {
        expect(
          () => ModelValidation.finiteDouble(value, 'x', min: 0, max: 10),
          throwsFormatException,
          reason: '$value',
        );
      }
    });

    test('finiteInt accepts integral numbers at inclusive boundaries', () {
      expect(ModelValidation.finiteInt(0, 'count'), 0);
      expect(ModelValidation.finiteInt(5.0, 'count'), 5);
      expect(
        ModelValidation.finiteInt(1 << 30, 'count'),
        1 << 30,
      );
    });

    test('finiteInt rejects fractions, non-numerics and out-of-range', () {
      for (final value in <Object?>[
        null,
        '5',
        1.5,
        double.nan,
        double.infinity,
        -1,
        (1 << 30) + 1,
      ]) {
        expect(
          () => ModelValidation.finiteInt(value, 'count'),
          throwsFormatException,
          reason: '$value',
        );
      }
    });

    test('boolean uses fallback only for null and rejects non-bools', () {
      expect(ModelValidation.boolean(null, 'flag'), isFalse);
      expect(ModelValidation.boolean(null, 'flag', fallback: true), isTrue);
      expect(ModelValidation.boolean(true, 'flag'), isTrue);
      expect(ModelValidation.boolean(false, 'flag'), isFalse);
      expect(() => ModelValidation.boolean('true', 'flag'),
          throwsFormatException);
      expect(() => ModelValidation.boolean(1, 'flag'), throwsFormatException);
    });

    test('db, latitude and longitude enforce physical bounds', () {
      expect(ModelValidation.db(0, 'db'), 0);
      expect(ModelValidation.db(ModelValidation.maxDb, 'db'),
          ModelValidation.maxDb);
      expect(() => ModelValidation.db(-0.01, 'db'), throwsFormatException);
      expect(
        () => ModelValidation.db(ModelValidation.maxDb + 0.01, 'db'),
        throwsFormatException,
      );

      expect(ModelValidation.latitude(-90, 'lat'), -90);
      expect(ModelValidation.latitude(90, 'lat'), 90);
      expect(() => ModelValidation.latitude(-90.01, 'lat'),
          throwsFormatException);
      expect(() => ModelValidation.latitude(90.01, 'lat'),
          throwsFormatException);

      expect(ModelValidation.longitude(-180, 'lng'), -180);
      expect(ModelValidation.longitude(180, 'lng'), 180);
      expect(() => ModelValidation.longitude(-180.01, 'lng'),
          throwsFormatException);
      expect(() => ModelValidation.longitude(180.01, 'lng'),
          throwsFormatException);
    });
  });

  group('ModelValidation — timestamps, maps and enums', () {
    test('timestamp normalizes to UTC and enforces year bounds', () {
      final local = DateTime(2026, 12, 24, 10, 0);
      expect(ModelValidation.timestamp(local, 't').isUtc, isTrue);
      expect(ModelValidation.timestamp(local, 't'), local.toUtc());
      expect(
        ModelValidation.timestamp('2026-12-24T10:00:00Z', 't'),
        _start,
      );
      expect(
        ModelValidation.timestamp(
          DateTime.utc(ModelValidation.minYear, 1, 1),
          't',
        ).year,
        ModelValidation.minYear,
      );
      expect(
        ModelValidation.timestamp(
          DateTime.utc(ModelValidation.maxYear, 12, 31),
          't',
        ).year,
        ModelValidation.maxYear,
      );
      for (final value in <Object?>[
        null,
        'not-a-date',
        12345,
        DateTime.utc(1999, 12, 31),
        DateTime.utc(2101, 1, 1),
      ]) {
        expect(
          () => ModelValidation.timestamp(value, 't'),
          throwsFormatException,
          reason: '$value',
        );
      }
      expect(ModelValidation.optionalTimestamp(null, 't'), isNull);
      expect(
        () => RecordTimestamp.parse('bad'),
        throwsFormatException,
      );
    });

    test('map coerces keys to strings and rejects non-maps', () {
      expect(ModelValidation.map({'a': 1}, 'm'), {'a': 1});
      expect(ModelValidation.map({1: 'one'}, 'm'), {'1': 'one'});
      expect(ModelValidation.optionalMap(null, 'm'), isNull);
      expect(() => ModelValidation.map('not a map', 'm'),
          throwsFormatException);
      expect(() => ModelValidation.map(<List<int>>[], 'm'),
          throwsFormatException);
    });

    test('enumValue matches names, falls back on null and rejects unknown', () {
      expect(
        ModelValidation.enumValue('demo', 'origin', RecordOrigin.values),
        RecordOrigin.demo,
      );
      expect(
        ModelValidation.enumValue(
          null,
          'origin',
          RecordOrigin.values,
          fallback: RecordOrigin.userGenerated,
        ),
        RecordOrigin.userGenerated,
      );
      for (final value in <Object?>[null, 'unknown', 7]) {
        expect(
          () => ModelValidation.enumValue(value, 'origin', RecordOrigin.values),
          throwsFormatException,
          reason: '$value',
        );
      }
    });

    test('check throws a coded FormatException when the invariant fails', () {
      expect(() => ModelValidation.check(true, 'ok'), returnsNormally);
      expect(
        () => ModelValidation.check(false, 'bad row', code: 'endedAt'),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('endedAt: bad row'),
          ),
        ),
      );
    });
  });

  group('Domain model invariants — normal, boundary and invalid', () {
    test('NoiseSession accepts zero duration and 60-char label boundaries', () {
      final zero = _session(startedAt: _start, endedAt: _start);
      expect(zero.duration, Duration.zero);
      expect(zero.activeDuration, Duration.zero);
      expect(zero.startedTimestamp.utc, _start);

      final maxLabel = _session(label: 'x' * 60);
      expect(maxLabel.label, 'x' * 60);
      expect(NoiseSession.fromMap(maxLabel.toMap()).label, maxLabel.label);
    });

    test('NoiseSession rejects cross-field and range violations', () {
      final cases = <(String, NoiseSession Function())>[
        ('average > peak', () => _session(averageDb: 80, peakDb: 70)),
        ('negative average', () => _session(averageDb: -1, peakDb: 70)),
        ('db > 140', () => _session(averageDb: 141, peakDb: 141)),
        (
          'ended before started',
          () => _session(startedAt: _end, endedAt: _start),
        ),
        (
          'active > wall clock',
          () => _session(activeDuration: const Duration(minutes: 11)),
        ),
        (
          'negative active',
          () => _session(activeDuration: const Duration(seconds: -1)),
        ),
        ('fine cell', () => _session(areaCellId: '28.6139_77.2090')),
        ('malformed cell', () => _session(areaCellId: 'north')),
        ('negative samples', () => _session(sampleCount: -1)),
        ('negative horns', () => _session(hornCount: -1)),
        ('blank id', () => _session(id: '   ')),
        ('label > 60 chars', () => _session(label: 'x' * 61)),
      ];
      for (final (label, build) in cases) {
        expect(build, throwsFormatException, reason: label);
      }
      expect(
        () => NoiseSession.fromMap(<String, Object?>{
          ..._session().toMap(),
          'origin': 'fabricated',
        }),
        throwsFormatException,
      );
    });

    test('NoiseHotspot enforces broad cell center and aggregate counts', () {
      final valid = _hotspot();
      expect(valid.hasSufficientData, isTrue);
      expect(valid.isSingleReading, isFalse);
      expect(NoiseHotspot.fromMap(valid.toMap()).id, valid.id);

      final cases = <(String, NoiseHotspot Function())>[
        (
          'fine cell',
          () => _hotspot(areaCellId: '28.6139_77.2090', latitude: 28.6139, longitude: 77.2090),
        ),
        ('offset center', () => _hotspot(latitude: 28.61)),
        ('zero samples', () => _hotspot(sampleCount: 0, sessionCount: 0)),
        ('more sessions than samples', () => _hotspot(sampleCount: 2, sessionCount: 3)),
        ('negative horn events', () => _hotspot(hornEvents: -1)),
      ];
      for (final (label, build) in cases) {
        expect(build, throwsFormatException, reason: label);
      }
      expect(
        () => _hotspot().copyWith(
          windowStart: DateTime.utc(2026, 12, 24, 13),
        ),
        throwsFormatException,
      );
    });

    test('NoHonkingZone requires full attribution before verified status', () {
      final verified = NoHonkingZone(
        id: 'z-verified',
        name: 'Hospital area',
        category: ZoneCategory.hospital,
        latitude: 28.6139,
        longitude: 77.2090,
        radiusMeters: 100,
        ruleText: 'No honking near hospital entrances.',
        status: ZoneStatus.verified,
        source: 'Municipal transport department',
        verifier: 'City noise office',
        verifiedAt: _start,
        updatedAt: _end,
        origin: RecordOrigin.userGenerated,
      );
      expect(verified.isOfficial, isTrue);
      expect(verified.isDemonstration, isFalse);
      expect(NoHonkingZone.fromMap(verified.toMap()).verifiedTimestamp?.utc,
          _start);

      final invalid = <(String, NoHonkingZone Function())>[
        (
          'demo cannot be verified',
          () => NoHonkingZone(
            id: 'z-demo',
            name: 'Demo',
            category: ZoneCategory.school,
            latitude: 28.6,
            longitude: 77.2,
            radiusMeters: 100,
            ruleText: 'Demonstration text',
            status: ZoneStatus.verified,
            source: 'Example source',
            verifier: 'Example verifier',
            verifiedAt: _start,
            updatedAt: _end,
            origin: RecordOrigin.sample,
          ),
        ),
        (
          'verified without verifier',
          () => verified.copyWith(verifier: null),
        ),
        (
          'verified without verifiedAt',
          () => verified.copyWith(verifiedAt: null),
        ),
        (
          'radius out of bounds',
          () => verified.copyWith(radiusMeters: 10001),
        ),
        (
          'invalid latitude',
          () => verified.copyWith(latitude: 91),
        ),
      ];
      for (final (label, build) in invalid) {
        expect(build, throwsFormatException, reason: label);
      }
    });
  });
}
