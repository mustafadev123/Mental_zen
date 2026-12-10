import 'dart:convert';

import 'package:flutter/services.dart';

import '../../domain/models/wellness_resource.dart';

/// The resource catalog shipped with the app (assets/resources/resources.json),
/// so Resources and Crisis Support work offline and on first launch.
abstract final class BundledResources {
  static const String asset = 'assets/resources/resources.json';

  static Future<List<WellnessResource>> load(AssetBundle bundle) async {
    return parse(await bundle.loadString(asset));
  }

  static List<WellnessResource> parse(String json) {
    final list = jsonDecode(json) as List<Object?>;
    return [
      for (final item in list.whereType<Map<String, Object?>>())
        if (item['id'] case final String id when id.isNotEmpty)
          ?WellnessResource.fromMap(id, item),
    ];
  }
}
