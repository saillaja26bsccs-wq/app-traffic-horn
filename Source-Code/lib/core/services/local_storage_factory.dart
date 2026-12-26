import 'local_storage.dart';
import 'in_memory_local_storage.dart'
    if (dart.library.io) 'sqflite_local_storage.dart' as impl;

/// Selects SQLite on native platforms and an in-memory store on web/tests.
LocalDatabase createLocalDatabase() => impl.createLocalDatabase();
