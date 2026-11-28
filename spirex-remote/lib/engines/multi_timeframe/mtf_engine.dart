import '../../data/repositories/market_data_repository.dart';
import '../../models.dart';
import '../../services/ta_service.dart';

class MtfFrame {
  const MtfFrame({required this.timeframe, this.trend, this.rsi});
  final String timeframe;
  final String? trend; // UP / DOWN / SIDEWAYS / unavailable
  final double? rsi;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'trend': trend,
        if (rsi != null) 'rsi': rsi,
      };
}

/// Multi-timeframe context: 15m / 1h / 4h / 1d trends and RSI, plus an
/// alignment verdict. The pipeline refuses to treat divergence as a setup.
class MtfEngine {
  const MtfEngine({this.ta = const TaService()});

  final TaService ta;

  static const frames = ['15m', '1h', '4h', '1d'];

  Future<List<MtfFrame>> analyze({
    required MarketDataRepository repository,
    required String symbol,
    required String timeframe,
    required List<Candle> baseCandles,
  }) async {
    final result = <MtfFrame>[];
    for (final frame in frames) {
      try {
        final candles = frame == timeframe
            ? baseCandles
            : await repository.candles(symbol, frame, limit: 120);
        if (candles.length < 30) {
          result.add(MtfFrame(timeframe: frame, trend: 'unavailable'));
          continue;
        }
        final closes =
            candles.map((candle) => candle.close).toList(growable: false);
        result.add(MtfFrame(
          timeframe: frame,
          trend: ta.trend(closes),
          rsi: ta.rsi(closes, 14),
        ));
      } catch (_) {
        result.add(MtfFrame(timeframe: frame, trend: 'unavailable'));
      }
    }
    return result;
  }

  String alignmentOf(List<MtfFrame> frames) {
    var up = 0;
    var down = 0;
    for (final frame in frames) {
      if (frame.trend == 'UP') up++;
      if (frame.trend == 'DOWN') down++;
    }
    if (up >= 2 && down == 0) return 'bullish';
    if (down >= 2 && up == 0) return 'bearish';
    return 'mixed';
  }

  List<String> linesOf(List<MtfFrame> frames) => frames
      .map((frame) =>
          ' ${frame.timeframe}: trend=${frame.trend ?? 'n/a'} RSI=${frame.rsi == null ? 'n/a' : frame.rsi!.toStringAsFixed(1)}')
      .toList(growable: false);
}
