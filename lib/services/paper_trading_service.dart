import '../models.dart';

class PaperPosition {
  const PaperPosition({required this.id, required this.direction,
    required this.entry, required this.stop, required this.target,
    required this.status, this.exitPrice, this.exitTime, this.resultR});
  final String id, direction, status;
  final double entry, stop, target;
  final double? exitPrice, resultR;
  final DateTime? exitTime;
}

/// In-memory simulation helper. Persistence is handled by the repository layer.
class PaperTradingService {
  const PaperTradingService();

  PaperPosition open({required String id, required String direction,
    required double entry, required double stop, required double target}) {
    final buy = direction.toUpperCase() == 'BUY';
    if ((!buy && direction.toUpperCase() != 'SELL') ||
        !entry.isFinite || !stop.isFinite || !target.isFinite ||
        entry <= 0 || stop <= 0 || target <= 0 ||
        (buy && !(stop < entry && target > entry)) ||
        (!buy && !(stop > entry && target < entry))) {
      throw ArgumentError('Invalid paper-trade levels');
    }
    return PaperPosition(id: id, direction: buy ? 'BUY' : 'SELL',
      entry: entry, stop: stop, target: target, status: 'PENDING');
  }

  PaperPosition update(PaperPosition position, Candle candle) {
    if (position.status == 'CLOSED' || position.status == 'CANCELLED') return position;
    final buy = position.direction == 'BUY';
    if (position.status == 'PENDING') {
      final entered = candle.low <= position.entry && candle.high >= position.entry;
      if (!entered) return position;
      position = PaperPosition(id: position.id, direction: position.direction,
        entry: position.entry, stop: position.stop, target: position.target, status: 'OPEN');
    }
    final stopHit = buy ? candle.low <= position.stop : candle.high >= position.stop;
    final targetHit = buy ? candle.high >= position.target : candle.low <= position.target;
    if (!stopHit && !targetHit) return position;
    // Conservative OHLC assumption: if both touched in one candle, stop wins.
    final exit = stopHit ? position.stop : position.target;
    final risk = (position.entry - position.stop).abs();
    final r = (buy ? exit - position.entry : position.entry - exit) / risk;
    return PaperPosition(id: position.id, direction: position.direction,
      entry: position.entry, stop: position.stop, target: position.target,
      status: 'CLOSED', exitPrice: exit, exitTime: candle.openTime, resultR: r);
  }
}
