import 'package:flutter/material.dart';

import '../core/colors.dart';
import '../core/fonts.dart';
import '../models.dart';
import '../services/ta_service.dart';

/// Candlestick chart matching the real app's component:
/// 40 candles, 1px wicks, ~6px bodies, EMA20 overlay in gold at 60% opacity
/// (1.5px), volume bars below (30px, same colors at 40% opacity), no grid, no
/// axis labels and a tap tooltip with O/H/L/C in ChakraPetch 11.
class SpirexCandlestickChart extends StatefulWidget {
  const SpirexCandlestickChart({
    super.key,
    required this.candles,
    this.visibleCandles = 40,
    this.height = 150,
  });

  final List<Candle> candles;
  final int visibleCandles;
  final double height;

  @override
  State<SpirexCandlestickChart> createState() => _SpirexCandlestickChartState();
}

class _SpirexCandlestickChartState extends State<SpirexCandlestickChart> {
  int? _selected;

  @override
  Widget build(BuildContext context) {
    final data = widget.candles.length > widget.visibleCandles
        ? widget.candles.sublist(
            widget.candles.length - widget.visibleCandles)
        : widget.candles;
    if (data.isEmpty) {
      return SizedBox(
        height: widget.height,
        child: const Center(child: Text('لا توجد بيانات شموع')),
      );
    }
    const ta = TaService();
    final closes = data.map((candle) => candle.close).toList(growable: false);
    final ema = ta.emaSeries(closes, 20);


    return SizedBox(
      height: widget.height,
      child: LayoutBuilder(builder: (context, constraints) {
        final plotWidth = constraints.maxWidth - 8;
        return GestureDetector(
          onTapDown: (details) {
            final index =
                ((details.localPosition.dx - 4) / plotWidth * data.length)
                    .floor()
                    .clamp(0, data.length - 1);
            setState(() => _selected = index);
          },
          child: Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _CandlePainter(
                    candles: data,
                    ema: ema,
                    selected: _selected,
                  ),
                ),
              ),
              if (_selected != null && _selected! < data.length)
                Positioned(
                  top: 4,
                  left: 4,
                  child: _Tooltip(candle: data[_selected!]),
                ),
            ],
          ),
        );
      }),
    );
  }
}

class _Tooltip extends StatelessWidget {
  const _Tooltip({required this.candle});

  final Candle candle;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: AppColors.bgElevated,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _line('O', candle.open),
            _line('H', candle.high),
            _line('L', candle.low),
            _line('C', candle.close),
          ],
        ),
      );

  Widget _line(String label, double value) => Text(
        '$label: ${value.toStringAsFixed(2)}',
        style: const TextStyle(
          fontFamily: AppFonts.chakraBold,
          fontSize: 11,
          color: AppColors.textPrimary,
        ),
      );
}

class _CandlePainter extends CustomPainter {
  _CandlePainter({
    required this.candles,
    required this.ema,
    this.selected,
  });

  final List<Candle> candles;
  final List<double?> ema;
  final int? selected;

  static const _volumeBand = 32.0;

  @override
  void paint(Canvas canvas, Size size) {
    const left = 4.0;
    final plotWidth = size.width - 8;
    final plotHeight = size.height - _volumeBand - 4;
    final count = candles.length;

    var minY = candles.first.low;
    var maxY = candles.first.high;
    for (final candle in candles) {
      if (candle.low < minY) minY = candle.low;
      if (candle.high > maxY) maxY = candle.high;
    }
    for (final value in ema) {
      if (value == null) continue;
      if (value < minY) minY = value;
      if (value > maxY) maxY = value;
    }
    final padding = (maxY - minY) * 0.05 + 1e-9;
    minY -= padding;
    maxY += padding;

    double yFor(double price) =>
        plotHeight - (price - minY) / (maxY - minY) * plotHeight;

    final slot = plotWidth / count;
    final bodyWidth = (slot * 0.62).clamp(2.0, 6.0).toDouble();

    // Volume bars first (behind).
    var maxVolume = 0.0;
    for (final candle in candles) {
      if (candle.volume > maxVolume) maxVolume = candle.volume;
    }
    final volumeTop = plotHeight + 4;
    for (var i = 0; i < count; i++) {
      final candle = candles[i];
      final height = maxVolume == 0
          ? 1.0
          : (candle.volume / maxVolume * (_volumeBand - 4))
              .clamp(1.0, _volumeBand)
              .toDouble();
      final rect = Rect.fromLTWH(
        left + slot * i + slot / 2 - bodyWidth / 2,
        volumeTop + (_volumeBand - 4 - height),
        bodyWidth,
        height,
      );
      canvas.drawRect(
        rect,
        Paint()
          ..color = (candle.close >= candle.open
                  ? AppColors.greenSecondary
                  : AppColors.redPrimary)
              .withOpacity(0.4),
      );
    }

    // Candles.
    for (var i = 0; i < count; i++) {
      final candle = candles[i];
      final isUp = candle.close >= candle.open;
      final color = isUp ? AppColors.greenSecondary : AppColors.redPrimary;
      final centerX = left + slot * i + slot / 2;

      canvas.drawLine(
        Offset(centerX, yFor(candle.high)),
        Offset(centerX, yFor(candle.low)),
        Paint()
          ..color = color
          ..strokeWidth = 1,
      );
      final openY = yFor(candle.open);
      final closeY = yFor(candle.close);
      final top = openY < closeY ? openY : closeY;
      final height =
          (openY - closeY).abs().clamp(1.0, double.infinity).toDouble();
      final rect = Rect.fromLTWH(
        centerX - bodyWidth / 2,
        top,
        bodyWidth,
        height,
      );
      if (i == selected) {
        canvas.drawRect(rect, Paint()..color = Colors.white.withOpacity(0.9));
      } else {
        canvas.drawRect(rect, Paint()..color = color);
      }
    }

    // EMA20 line.
    final path = Path();
    var started = false;
    for (var i = 0; i < ema.length && i < count; i++) {
      final value = ema[i];
      if (value == null || !value.isFinite) continue;
      final point = Offset(left + slot * i + slot / 2, yFor(value));
      if (!started) {
        path.moveTo(point.dx, point.dy);
        started = true;
      } else {
        path.lineTo(point.dx, point.dy);
      }
    }
    if (started) {
      canvas.drawPath(
        path,
        Paint()
          ..color = AppColors.goldPrimary.withOpacity(0.6)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CandlePainter oldDelegate) =>
      oldDelegate.candles != candles ||
      oldDelegate.ema != ema ||
      oldDelegate.selected != selected;
}
