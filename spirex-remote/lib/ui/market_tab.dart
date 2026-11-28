import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/colors.dart';
import '../core/fonts.dart';
import '../services/market_service.dart';
import 'widgets.dart';

/// A lightweight Yahoo quote for the gold/indices strip.
class _StripQuote {
  const _StripQuote(this.symbol, this.price, this.changePercent);
  final String symbol;
  final double price;
  final double changePercent;
}

/// Market screen: Fear & Greed gauge → gold + indices strip → CoinGecko top 10
/// (with sparklines) → latest news strip.
class MarketTab extends StatefulWidget {
  const MarketTab({
    super.key,
    required this.market,
    this.newsItems,
    this.onRefreshNews,
  });

  final MarketService market;
  final List<Map<dynamic, dynamic>>? newsItems;
  final VoidCallback? onRefreshNews;

  @override
  State<MarketTab> createState() => _MarketTabState();
}

class _MarketTabState extends State<MarketTab> {
  FearGreedReading? _fear;
  GoldPrice? _gold;
  List<_StripQuote> _indices = const [];
  List<CoinMarketAsset> _coins = const [];
  bool _loading = true;
  String? _error;

  static const _indexSymbols = [
    'GBPUSD=X',
    'EURUSD=X',
    'USDJPY=X',
    '^GSPC',
    '^IXIC',
  ];

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    var failures = 0;
    try {
      final fear = await widget.market.fetchFearGreedIndex();
      if (mounted) setState(() => _fear = fear);
    } catch (_) {
      failures++;
    }
    try {
      final gold = await widget.market.fetchGoldPrice();
      if (mounted) setState(() => _gold = gold);
    } catch (_) {
      failures++;
    }
    try {
      final quotes = <_StripQuote>[];
      for (final symbol in _indexSymbols) {
        try {
          final chart = await widget.market.fetchYahooChart(symbol);
          quotes.add(
              _StripQuote(symbol, chart.lastPrice, chart.changePercent));
        } catch (_) {
          failures++;
        }
      }
      if (mounted) setState(() => _indices = quotes);
    } catch (_) {
      failures++;
    }
    try {
      final coins =
          await widget.market.fetchTopCoins(perPage: 10, sparkline: true);
      if (mounted) setState(() => _coins = coins);
    } catch (_) {
      failures++;
    }
    if (mounted) {
      setState(() {
        _loading = false;
        _error = failures > 0 && _coins.isEmpty && _fear == null
            ? 'فشل الاتصال — أعد المحاولة'
            : null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final news = widget.newsItems ?? const [];
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 24, top: 8),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
            child: Row(
              children: [
                ArabicText('السوق', fontSize: 24, weight: FontWeight.w700),
                const Spacer(),
                IconButton(
                  onPressed: _load,
                  icon: const Icon(Icons.refresh, color: AppColors.textSecondary),
                  tooltip: 'تحديث',
                ),
              ],
            ),
          ),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(20),
              child: Center(child: CircularProgressIndicator()),
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: ArabicText(_error!,
                  fontSize: 13, color: AppColors.redPrimary),
            ),
          const SizedBox(height: 6),
          _fearGaugeCard(),
          const SizedBox(height: 12),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: ArabicText('الذهب والمؤشرات',
                fontSize: 14, color: AppColors.textMuted, weight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          _instrumentsStrip(),
          const SizedBox(height: 12),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: ArabicText('أعلى 10 عملات',
                fontSize: 14, color: AppColors.textMuted, weight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          if (_coins.isEmpty && !_loading)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: ArabicText('لا توجد بيانات لهذا الرمز',
                  fontSize: 13, color: AppColors.textMuted),
            )
          else
            ..._coins.map(_coinRow),
          if (news.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: ArabicText('آخر الأخبار',
                  fontSize: 14,
                  color: AppColors.textMuted,
                  weight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            SizedBox(
              height: 96,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: news.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final item = news[index];
                  return Container(
                    width: 240,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.bgCard,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.borderSoft),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: ArabicText(
                            '${item['title'] ?? ''}',
                            fontSize: 12,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(height: 4),
                        ArabicText('${item['source'] ?? ''}',
                            fontSize: 10, color: AppColors.textMuted),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ---- Fear & Greed ----
  Widget _fearGaugeCard() {
    final value = _fear?.value ?? 50;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: SpirexCard(
        padding: const EdgeInsets.all(12),
        child: SizedBox(
          height: 148,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _GaugePainter(value: value.toDouble()),
                ),
              ),
              Positioned(
                bottom: 6,
                child: Column(
                  children: [
                    NumberText('$value', fontSize: 48),
                    ArabicText(_fear?.classification ?? '—',
                        fontSize: 12, color: AppColors.textMuted),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---- Gold + indices ----
  Widget _instrumentsStrip() {
    final items = <_StripQuote>[
      if (_gold != null)
        _StripQuote('XAU/USD', _gold!.price, 0),
      ..._indices,
    ];
    if (items.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(horizontal: 16),
        child: ArabicText('لا توجد بيانات لهذا الرمز',
            fontSize: 12, color: AppColors.textMuted),
      );
    }
    return SizedBox(
      height: 74,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: items.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final item = items[index];
          final change = item.changePercent;
          final color = change > 0.05
              ? AppColors.greenSecondary
              : change < -0.05
                  ? AppColors.redPrimary
                  : AppColors.goldPrimary;
          return Container(
            width: 130,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.bgCard,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.borderSoft),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  item.symbol,
                  style: const TextStyle(
                    fontFamily: AppFonts.chakraSemiBold,
                    fontSize: 11,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        formatNumber(item.price,
                            decimals: item.price < 10 ? 4 : 2),
                        style: const TextStyle(
                          fontFamily: AppFonts.chakraBold,
                          fontSize: 14,
                          color: AppColors.textPrimary,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Text(
                      '${change > 0 ? '+' : ''}${change.toStringAsFixed(2)}%',
                      style: TextStyle(
                        fontFamily: AppFonts.chakraSemiBold,
                        fontSize: 10,
                        color: color,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  // ---- CoinGecko top 10 ----
  Widget _coinRow(CoinMarketAsset coin) {
    final change = coin.priceChangePercentage24h ?? 0;
    final color = change >= 0 ? AppColors.greenSecondary : AppColors.redPrimary;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 3),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: AppColors.bgCard,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.borderSoft),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 22,
              child: Text(
                '${coin.marketCapRank ?? ''}',
                style: const TextStyle(
                  fontFamily: AppFonts.chakraMedium,
                  fontSize: 11,
                  color: AppColors.textMuted,
                ),
              ),
            ),
            CircleAvatar(
              radius: 13,
              backgroundColor: AppColors.bgSurface,
              backgroundImage: (coin.imageUrl?.startsWith('http') ?? false)
                  ? NetworkImage(coin.imageUrl!)
                  : null,
              child: (coin.imageUrl?.startsWith('http') ?? false)
                  ? null
                  : Text(
                      coin.symbol.isNotEmpty
                          ? coin.symbol.substring(0, 1).toUpperCase()
                          : '?',
                      style: const TextStyle(
                          fontFamily: AppFonts.chakraBold, fontSize: 11),
                    ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    coin.symbol.toUpperCase(),
                    style: const TextStyle(
                      fontFamily: AppFonts.chakraSemiBold,
                      fontSize: 13,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  Text(
                    coin.name,
                    style: const TextStyle(
                      fontFamily: AppFonts.cairoRegular,
                      fontSize: 10,
                      color: AppColors.textMuted,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            SizedBox(
              width: 58,
              height: 22,
              child: CustomPaint(
                painter: _SparklinePainter(
                  values: coin.sparkline7d.length > 24
                      ? coin.sparkline7d.sublist(coin.sparkline7d.length - 24)
                      : coin.sparkline7d,
                  color: color,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  coin.currentPrice == null
                      ? '—'
                      : '\$${formatNumber(coin.currentPrice!, decimals: coin.currentPrice! < 10 ? 4 : 2)}',
                  style: const TextStyle(
                    fontFamily: AppFonts.chakraBold,
                    fontSize: 12,
                    color: AppColors.textPrimary,
                  ),
                ),
                Text(
                  '${change >= 0 ? '+' : ''}${change.toStringAsFixed(2)}%',
                  style: TextStyle(
                    fontFamily: AppFonts.chakraSemiBold,
                    fontSize: 10,
                    color: color,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _GaugePainter extends CustomPainter {
  _GaugePainter({required this.value});
  final double value;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height * 0.78);
    final radius = math.min(size.width / 2, size.height * 0.72) - 6;
    const startAngle = math.pi * 0.75; // 135°
    const totalSweep = math.pi * 1.5; // 270°

    final zones = <(double, double, Color)>[
      (0.0, 0.25, AppColors.redPrimary),
      (0.25, 0.5, AppColors.orange),
      (0.5, 0.75, AppColors.greenSecondary),
      (0.75, 1.0, AppColors.greenBright),
    ];
    for (final zone in zones) {
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 12
        ..strokeCap = StrokeCap.butt
        ..color = zone.$3.withOpacity(0.85);
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        startAngle + totalSweep * zone.$1 + 0.015,
        totalSweep * (zone.$2 - zone.$1) - 0.03,
        false,
        paint,
      );
    }

    // Needle
    final clamped = value.clamp(0.0, 100.0) / 100.0;
    final needleAngle = startAngle + totalSweep * clamped;
    final needleEnd = Offset(
      center.dx + math.cos(needleAngle) * (radius - 6),
      center.dy + math.sin(needleAngle) * (radius - 6),
    );
    final needlePaint = Paint()
      ..color = Colors.white
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(center, needleEnd, needlePaint);
    canvas.drawCircle(center, 5, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant _GaugePainter oldDelegate) =>
      oldDelegate.value != value;
}

class _SparklinePainter extends CustomPainter {
  _SparklinePainter({required this.values, required this.color});
  final List<double> values;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;
    final min = values.reduce(math.min);
    final max = values.reduce(math.max);
    final range = (max - min).abs();
    final path = Path();
    for (var i = 0; i < values.length; i++) {
      final x = size.width * i / (values.length - 1);
      final y = range == 0
          ? size.height / 2
          : size.height - (values[i] - min) / range * size.height;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _SparklinePainter oldDelegate) =>
      oldDelegate.values != values || oldDelegate.color != color;
}
