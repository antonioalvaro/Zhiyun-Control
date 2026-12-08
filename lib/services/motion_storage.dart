import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:weebill_joycon/motion/motion_models.dart';

/// Persistence contract for saved keyframe and recorded motion programs.
abstract class MotionStorage {
  Future<List<MotionProgram>?> loadPrograms();
  Future<void> savePrograms(List<MotionProgram> programs);
}

/// Persists motion programs across sessions using `SharedPreferencesAsync`.
class SharedPreferencesMotionStorage implements MotionStorage {
  static const String _storageKey = 'weebill_joycon_motion_programs_v1';

  final SharedPreferencesAsync _prefs = SharedPreferencesAsync();

  @override
  Future<List<MotionProgram>?> loadPrograms() async {
    try {
      final raw = await _prefs.getString(_storageKey);
      if (raw == null || raw.trim().isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! List<dynamic>) return null;
      return decoded
          .whereType<Map<dynamic, dynamic>>()
          .map((e) => MotionProgram.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> savePrograms(List<MotionProgram> programs) async {
    try {
      final encoded = jsonEncode(programs.map((p) => p.toJson()).toList());
      await _prefs.setString(_storageKey, encoded);
    } catch (_) {
      // Ignore persistence failures on constrained platforms.
    }
  }
}

/// In-memory [MotionStorage] useful for tests.
class InMemoryMotionStorage implements MotionStorage {
  List<MotionProgram>? _programs;

  @override
  Future<List<MotionProgram>?> loadPrograms() async {
    if (_programs == null) return null;
    return List<MotionProgram>.from(_programs!);
  }

  @override
  Future<void> savePrograms(List<MotionProgram> programs) async {
    _programs = List<MotionProgram>.from(programs);
  }
}
