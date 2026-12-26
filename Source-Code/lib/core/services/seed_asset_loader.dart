import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

/// Loads bundled offline seed data from `assets/data/`.
abstract class SeedAssetLoader {
  Future<Map<String, dynamic>> load();
}

class AssetBundleSeedLoader implements SeedAssetLoader {
  const AssetBundleSeedLoader({this.path = 'assets/data/seed_data.json'});

  final String path;

  @override
  Future<Map<String, dynamic>> load() async {
    final text = await rootBundle.loadString(path);
    final decoded = jsonDecode(text);
    if (decoded is Map<String, dynamic>) return decoded;
    throw FormatException('Bundled seed file $path is not a JSON object');
  }
}
