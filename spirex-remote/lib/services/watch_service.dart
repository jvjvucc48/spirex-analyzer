import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants.dart';
import '../core/strings.dart';
import '../models.dart';
import 'market_service.dart';
import 'notification_service.dart';

/// The watch feature: every 5 minutes while the app is alive it fetches the
/// live price and checks entry, stop and targets. Hits fire a local
/// notification whose payload carries the symbol (deep link into analysis).
class WatchService {
  WatchService({
    MarketService? market,
    NotificationService? notifications,
    SharedPreferences? preferences,
    this.checkInterval = watchCheckInterval,
  })  : _market = market ?? MarketService(),
        _notifications = notifications ?? NotificationService(),
        _preferences = preferences;

  static const _storageKey = 'watched_trades';

  final MarketService _market;
  final NotificationService _notifications;
  final SharedPreferences? _preferences;
  final Duration checkInterval;

  final List<WatchedTrade> _watched = <WatchedTrade>[];
  Timer? _timer;
  bool _checking = false;

  /// Notifies listeners whenever the watched list or a status changes.
  void Function(List<WatchedTrade> trades)? onChanged;

  List<WatchedTrade> get watched => List<WatchedTrade>.unmodifiable(_watched);

  Future<SharedPreferences> get _prefs async =>
      _preferences ?? await SharedPreferences.getInstance();

  Future<void> load() async {
    try {
      final prefs = await _prefs;
      final raw = prefs.getString(_storageKey);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;
      _watched
        ..clear()
        ..addAll(decoded
            .whereType<Map>()
            .map((entry) =>
                WatchedTrade.fromJson(Map<String, dynamic>.from(entry)))
            .toList(growable: false));
      onChanged?.call(watched);
    } catch (_) {
      // Corrupted local state must never crash the app.
    }
  }

  Future<void> _persist() async {
    final prefs = await _prefs;
    await prefs.setString(
        _storageKey, jsonEncode(_watched.map((trade) => trade.toJson()).toList()));
  }

  bool isWatching(String symbol) {
    final normalized = symbol.toUpperCase();
    return _watched.any((trade) =>
        trade.symbol.toUpperCase() == normalized && trade.status == 'watching');
  }

  Future<void> add(WatchedTrade trade) async {
    _watched.removeWhere((existing) => existing.symbol == trade.symbol);
    _watched.insert(0, trade);
    await _persist();
    onChanged?.call(watched);
  }

  Future<void> remove(String id) async {
    _watched.removeWhere((trade) => trade.id == id);
    await _persist();
    onChanged?.call(watched);
  }

  Future<void> clear() async {
    _watched.clear();
    await _persist();
    onChanged?.call(watched);
  }

  /// Starts the 5-minute agent loop. While the app is alive the checks run in
  /// a Dart timer; watched state survives restarts via SharedPreferences.
  void start() {
    _timer ??= Timer.periodic(checkInterval, (_) => unawaited(_checkAll()));
    unawaited(_checkAll());
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  Future<void> _checkAll() async {
    if (_checking) return;
    _checking = true;
    try {
      final active = _watched
          .where((trade) => trade.status == 'watching' || trade.status == 'triggered')
          .toList();
      for (final trade in active) {
        await _checkOne(trade);
      }
    } finally {
      _checking = false;
    }
  }

  Future<void> _checkOne(WatchedTrade trade) async {
    try {
      final price = await _market.fetchPrice(trade.symbol);
      final direction = (trade.decision ?? 'BUY').toUpperCase() == 'SELL';
      final stop = trade.stopLoss;
      final target1 = trade.target1;
      final target2 = trade.target2;

      String? hit;
      String? message;
      String? nextStatus;
      var entryTriggered = trade.entryTriggered;
      var target1Triggered = trade.target1Triggered;

      if (stop != null &&
          (direction ? price >= stop : price <= stop)) {
        hit = 'stop';
        message = '${SpirexStrings.watchHitStop} · $price';
        nextStatus = 'completed';
      } else if (!target1Triggered && target1 != null &&
          (direction ? price <= target1 : price >= target1)) {
        hit = 'target1';
        message = '${SpirexStrings.watchHitTarget} 1 · $price';
        nextStatus = 'triggered';
        target1Triggered = true;
      } else if (target1Triggered && target2 != null &&
          (direction ? price <= target2 : price >= target2)) {
        hit = 'target2';
        message = '${SpirexStrings.watchHitTarget} 2 · $price';
        nextStatus = 'completed';
      } else if (trade.entryLow != null && trade.entryHigh != null &&
          !entryTriggered &&
          price >= trade.entryLow! && price <= trade.entryHigh!) {
        hit = 'entry';
        message = '${SpirexStrings.watchHitEntry} · $price';
        entryTriggered = true;
      }

      if (hit == null) return;

      final updated = trade.copyWith(
        status: nextStatus ?? trade.status,
        message: message,
        entryTriggered: entryTriggered,
        target1Triggered: target1Triggered,
      );
      final index = _watched.indexWhere((existing) => existing.id == trade.id);
      if (index >= 0) {
        _watched[index] = updated;
        await _persist();
        onChanged?.call(watched);
      }

      await _notifications.show(
        id: trade.id.hashCode & 0x7fffffff,
        title: 'Spirex · ${trade.symbol}',
        body: '$message — ${switch (hit) {
          'stop' || 'target2' => SpirexStrings.watchCompleted,
          'target1' => SpirexStrings.watchTarget1Continues,
          _ => SpirexStrings.watchEntryContinues,
        }}',
        payload: trade.symbol,
      );
    } catch (_) {
      // A transient network error must not stop the watch loop.
    }
  }
}
