import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;

class DevConfig {
  DevConfig({
    required this.devPubkey,
    required this.relays,
    this.devName,
    this.enabled = true,
  });

  factory DevConfig.fromJson(Map<String, dynamic> json) {
    return DevConfig(
      devPubkey: json['devPubkey'] as String? ?? '',
      relays: (json['relays'] as List<dynamic>?)
              ?.map((e) => e as String)
              .toList() ??
          const [],
      devName: json['devName'] as String?,
      enabled: json['enabled'] as bool? ?? true,
    );
  }

  final String devPubkey;
  final List<String> relays;
  final String? devName;
  final bool enabled;

  bool get isValid => enabled && devPubkey.isNotEmpty;

  Map<String, dynamic> toJson() => {
        'devPubkey': devPubkey,
        if (devName != null) 'devName': devName,
        'relays': relays,
        'enabled': enabled,
      };

  static Future<String> _defaultConfigPath() async {
    if (kIsWeb) return '';
    final dir = Directory(
      '${Platform.environment['HOME'] ?? '/tmp'}/.config/dl-news',
    );
    return '${dir.path}/dev_config.json';
  }

  static Future<DevConfig?> load({String? path}) async {
    final resolved = path ?? await _defaultConfigPath();
    if (resolved.isEmpty) return null;
    try {
      final file = File(resolved);
      if (!await file.exists()) return null;
      final contents = await file.readAsString();
      final json = jsonDecode(contents) as Map<String, dynamic>;
      final config = DevConfig.fromJson(json);
      return config.isValid ? config : null;
    } on Object {
      return null;
    }
  }
}
