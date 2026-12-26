import 'package:flutter_test/flutter_test.dart';
import 'package:honkless/core/services/in_memory_local_storage.dart';

void main() {
  test('put, getAll, delete and clear isolate collections', () async {
    final db = InMemoryLocalDatabase();
    await db.initialize();

    await db.put('sessions', 'a', <String, Object?>{'value': 1});
    await db.put('sessions', 'b', <String, Object?>{'value': 2});
    await db.put('rewards', 'a', <String, Object?>{'value': 3});

    expect(await db.getAll('sessions'), hasLength(2));
    expect(await db.getAll('rewards'), hasLength(1));

    await db.delete('sessions', 'a');
    expect(await db.getAll('sessions'), hasLength(1));

    await db.clear();
    expect(await db.getAll('sessions'), isEmpty);
    expect(await db.getAll('rewards'), isEmpty);
  });
}
