import 'package:flutter_test/flutter_test.dart';
import 'package:honkless/core/utils/geo_cell_utils.dart';
import 'package:honkless/features/monitoring/domain/models/noise_session.dart';

void main() {
  test('quantizes precise coordinates to broad ~2.2 km cells', () {
    expect(
      GeoCellUtils.cellIdFor(28.6139, 77.2090),
      '28.62_77.20',
    );
    expect(
      GeoCellUtils.cellIdFor(28.6199, 77.2010),
      '28.62_77.20',
    );
    expect(
      GeoCellUtils.cellIdFor(-33.8688, 151.2093),
      '-33.86_151.20',
    );
    expect(GeoCellUtils.centerForCellId('28.62_77.20'), (lat: 28.62, lng: 77.20));
    expect(GeoCellUtils.centerForCellId('28.6139_77.2090'), isNull);
    expect(GeoCellUtils.centerForCellId('not_a_cell'), isNull);
  });

  test('session summaries persist no precise coordinates, routes or history',
      () {
    final session = NoiseSession(
      id: 's1',
      startedAt: DateTime.utc(2026, 12, 23, 10),
      endedAt: DateTime.utc(2026, 12, 23, 10, 10),
      averageDb: 60,
      peakDb: 75,
      hornCount: 1,
      sampleCount: 60,
      areaCellId: '28.62_77.20',
    );
    final map = session.toMap();
    expect(map['areaCellId'], '28.62_77.20');
    for (final forbidden in [
      'latitude',
      'longitude',
      'lat',
      'lng',
      'route',
      'polyline',
      'track',
      'locations',
      'samples',
    ]) {
      expect(map.keys, isNot(contains(forbidden)));
    }
    expect(NoiseSession.fromMap(map).areaCellId, '28.62_77.20');
  });
}
