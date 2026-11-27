import '../models.dart';
import 'ta_service.dart';

class MarketRegimeResult {
  const MarketRegimeResult({required this.regime, required this.volatilityPct,
    required this.emaSpreadPct, required this.description});
  final String regime;
  final double? volatilityPct, emaSpreadPct;
  final String description;
}

/// Lightweight, explainable regime classifier. Thresholds are heuristics and
/// must be calibrated per asset class before being used as strategy filters.
class MarketRegimeService {
  const MarketRegimeService();

  MarketRegimeResult classify(List<Candle> candles) {
    if (candles.length < 55) {
      return const MarketRegimeResult(regime: 'UNKNOWN', volatilityPct: null,
        emaSpreadPct: null, description: 'بيانات غير كافية لتصنيف حالة السوق');
    }
    const ta = TaService();
    final closes = candles.map((c) => c.close).toList(growable: false);
    final price = closes.last;
    final ema20 = ta.ema(closes, 20);
    final ema50 = ta.ema(closes, 50);
    final atr = ta.atr(candles, period: 14);
    if (price <= 0 || ema20 == null || ema50 == null || atr == null) {
      return const MarketRegimeResult(regime: 'UNKNOWN', volatilityPct: null,
        emaSpreadPct: null, description: 'تعذر حساب مؤشرات تصنيف السوق');
    }
    final volatility = atr / price * 100;
    final spread = (ema20 - ema50).abs() / price * 100;
    final regime = volatility >= 1.5
        ? 'HIGH_VOLATILITY'
        : spread >= 0.45
            ? 'TRENDING'
            : spread <= 0.15
                ? 'RANGING'
                : 'TRANSITION';
    return MarketRegimeResult(regime: regime, volatilityPct: volatility,
      emaSpreadPct: spread,
      description: 'تصنيف تقريبي يعتمد على ATR وفرق EMA20/EMA50؛ ليس توقعًا للسعر');
  }
}
