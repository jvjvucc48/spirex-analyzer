import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Local persistence for user preferences and analysis history.
class StorageService {
  StorageService({SharedPreferences? preferences})
      : _providedPreferences = preferences;

  static const _historyKey = 'analysis_history';
  static const _settingsKey = 'app_settings';
  static const _watchlistKey = 'watchlist';
  static const _disclaimerKey = 'disclaimer_acknowledged';

  final SharedPreferences? _providedPreferences;
  Future<SharedPreferences>? _preferencesFuture;

  Future<SharedPreferences> get _preferences => _providedPreferences != null
      ? Future.value(_providedPreferences)
      : (_preferencesFuture ??= SharedPreferences.getInstance());

  /// Adds a JSON-compatible analysis to history, newest first.
  Future<void> saveAnalysis(Map<String, dynamic> analysis) async {
    try {
      final prefs = await _preferences;
      final history = await getAnalysisHistory();
      final record = <String, dynamic>{
        ...analysis,
        'savedAt':
            analysis['savedAt'] ?? DateTime.now().toUtc().toIso8601String(),
      };
      history.insert(0, record);
      // Keep local preferences storage bounded; detailed snapshots are retained
      // for the latest 50 analyses only.
      if (history.length > 50) history.removeRange(50, history.length);
      await prefs.setString(_historyKey, jsonEncode(history));
    } catch (error) {
      throw StorageServiceException('Could not save analysis history.',
          cause: error);
    }
  }

  Future<List<Map<String, dynamic>>> getAnalysisHistory() async {
    try {
      final raw = (await _preferences).getString(_historyKey);
      if (raw == null || raw.isEmpty) return <Map<String, dynamic>>[];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return <Map<String, dynamic>>[];
      return decoded
          .whereType<Map>()
          .map((entry) => Map<String, dynamic>.from(entry))
          .toList(growable: true);
    } catch (error) {
      throw StorageServiceException('Could not read analysis history.',
          cause: error);
    }
  }

  Future<void> clearAnalysisHistory() async {
    try {
      await (await _preferences).remove(_historyKey);
    } catch (error) {
      throw StorageServiceException('Could not clear analysis history.',
          cause: error);
    }
  }

  /// Replaces the whole history (used when an outcome is marked win/loss).
  Future<void> replaceAnalysisHistory(
      List<Map<String, dynamic>> history) async {
    try {
      await (await _preferences).setString(_historyKey, jsonEncode(history));
    } catch (error) {
      throw StorageServiceException('Could not update analysis history.',
          cause: error);
    }
  }

  Future<void> saveSettings(Map<String, dynamic> settings) async {
    try {
      await (await _preferences).setString(_settingsKey, jsonEncode(settings));
    } catch (error) {
      throw StorageServiceException('Could not save settings.', cause: error);
    }
  }

  Future<Map<String, dynamic>> getSettings() async {
    try {
      final raw = (await _preferences).getString(_settingsKey);
      if (raw == null || raw.isEmpty) return <String, dynamic>{};
      final decoded = jsonDecode(raw);
      return decoded is Map
          ? Map<String, dynamic>.from(decoded)
          : <String, dynamic>{};
    } catch (error) {
      throw StorageServiceException('Could not read settings.', cause: error);
    }
  }

  Future<void> setWatchlist(List<String> symbols) async {
    try {
      final unique = <String>{};
      for (final symbol in symbols) {
        final normalized = symbol.trim().toUpperCase();
        if (normalized.isNotEmpty) unique.add(normalized);
      }
      await (await _preferences).setStringList(_watchlistKey, unique.toList());
    } catch (error) {
      throw StorageServiceException('Could not save watchlist.', cause: error);
    }
  }

  Future<List<String>> getWatchlist() async {
    try {
      return (await _preferences).getStringList(_watchlistKey) ?? <String>[];
    } catch (error) {
      throw StorageServiceException('Could not read watchlist.', cause: error);
    }
  }

  Future<void> setDisclaimerAcknowledged(bool acknowledged) async {
    try {
      await (await _preferences).setBool(_disclaimerKey, acknowledged);
    } catch (error) {
      throw StorageServiceException('Could not save disclaimer state.',
          cause: error);
    }
  }

  Future<bool> isDisclaimerAcknowledged() async {
    try {
      return (await _preferences).getBool(_disclaimerKey) ?? false;
    } catch (error) {
      throw StorageServiceException('Could not read disclaimer state.',
          cause: error);
    }
  }
}

class StorageServiceException implements Exception {
  const StorageServiceException(this.message, {this.cause});
  final String message;
  final Object? cause;

  @override
  String toString() =>
      'StorageServiceException: $message${cause == null ? '' : ' ($cause)'}';
}
