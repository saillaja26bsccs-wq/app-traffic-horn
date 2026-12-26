import 'dart:io' show SocketException;

import 'package:flutter_test/flutter_test.dart';
import 'package:honkless/core/utils/error_messaging.dart';

void main() {
  test('dataLoad includes exact error and actionable guidance', () {
    final malformed = ErrorMessaging.dataLoad(
      'measurement summaries',
      const FormatException('bad row'),
    );
    expect(malformed, contains('measurement summaries'));
    expect(malformed, contains('bad row'));
    expect(malformed, contains('malformed'));
    expect(malformed, contains('Delete local data'));

    final network = ErrorMessaging.dataLoad(
      'aggregated insights',
      const SocketException('timed out'),
    );
    expect(network, contains('timed out'));
    expect(network, contains('Check your connection'));
    expect(network, contains('exact matching snapshot'));

    final storage = ErrorMessaging.dataLoad(
      'reward history',
      StateError('disk full'),
    );
    expect(storage, contains('disk full'));
    expect(storage, contains('device storage'));
  });

  test('mapTiles preserves exact error and offers safe fallbacks', () {
    final network = ErrorMessaging.mapTiles(const SocketException('offline'));
    expect(network, contains('offline'));
    expect(network, contains('retry map tiles'));
    expect(network, contains('falsely current'));

    final service = ErrorMessaging.mapTiles(
      StateError('tile service 503'),
    );
    expect(service, contains('tile service 503'));
    expect(service, contains('list view'));
  });

  test('localWrite distinguishes malformed stored data from storage errors',
      () {
    final malformed = ErrorMessaging.localWrite(
      'Saving your change',
      const FormatException('corrupt JSON'),
    );
    expect(malformed, contains('corrupt JSON'));
    expect(malformed, contains('Nothing unverified was saved'));

    final storage = ErrorMessaging.localWrite(
      'Clearing local data',
      StateError('no space'),
    );
    expect(storage, contains('no space'));
    expect(storage, contains('device storage'));
  });
}
