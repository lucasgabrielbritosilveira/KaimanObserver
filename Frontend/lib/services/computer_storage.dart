import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/computer.dart';

class ComputerStorage {
  static const String _key = 'computers';

  Future<List<Computer>> load() async {
    final preferences = await SharedPreferences.getInstance();

    final data = preferences.getString(_key);

    if (data == null || data.isEmpty) {
      return [];
    }

    try {
      final decoded = jsonDecode(data);

      if (decoded is! List) {
        return [];
      }

      return decoded
          .map(
            (item) => Computer.fromJson(
          Map<String, dynamic>.from(item as Map),
        ),
      )
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> save(List<Computer> computers) async {
    final preferences = await SharedPreferences.getInstance();

    final data = jsonEncode(
      computers.map((computer) => computer.toJson()).toList(),
    );

    await preferences.setString(_key, data);
  }

  Future<void> clear() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove(_key);
  }
}