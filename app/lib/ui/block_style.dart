import 'package:flutter/material.dart';

/// Accent colour per block category (used in cards and the palette).
Color categoryColor(String category) => switch (category) {
      'time' => const Color(0xFF3F51B5),
      'io' => const Color(0xFF00897B),
      'sensors' => const Color(0xFFEF6C00),
      'math' => const Color(0xFF7B1FA2),
      'logic' => const Color(0xFF2E7D32),
      'actuators' => const Color(0xFFC62828),
      'comms' => const Color(0xFF1565C0),
      'control' => const Color(0xFF6D4C41),
      'ai' => const Color(0xFFAD1457),
      _ => const Color(0xFF546E7A),
    };

IconData categoryIcon(String category) => switch (category) {
      'time' => Icons.timer_outlined,
      'io' => Icons.settings_input_component_outlined,
      'sensors' => Icons.sensors,
      'math' => Icons.calculate_outlined,
      'logic' => Icons.call_split,
      'actuators' => Icons.bolt_outlined,
      'comms' => Icons.wifi_tethering,
      'control' => Icons.tune,
      'ai' => Icons.auto_awesome,
      _ => Icons.widgets_outlined,
    };
