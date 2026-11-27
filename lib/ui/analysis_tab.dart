import 'dart:async';

import 'package:flutter/material.dart';

import '../core/colors.dart';
import '../core/fonts.dart';
import '../core/strings.dart';
import '../models.dart';
import '../services/market_service.dart';
import 'candlestick_chart.dart';
import 'widgets.dart';

/// A live quote shown inside the symbol strip.
class _StripQuote {
  const _StripQuote(this.price, this.changePercent);
  final double price;
  final double changePercent;
}

/// The primary Analysis screen, rebuilt to the extracted Spirex spec:
/// top bar → symbol strip → timeframe pills → mode pills → big CTA with
/// 4 loading stages → result card → actions → mini candlestick chart,
/// plus the "قيد المراقبة" (agent watching) section above the CTA.
class AnalysisTab extends StatefulWidget {
  const AnalysisTab({
    super.key,
    required this.cryptoSymbols,
    required this.yahooSymbols,
    required this.timeframes,
    required this.onAnalyze,
    required this.market,
    this.result,
    this.onCopy,
    this.onSpeak,
    this.onWatch,
    this.onUnwatch,
    this.watched = const [],
    this.onOpenScreenshot,
    this.onOpenSettings,
  });

  final List<String> cryptoSymbols;
  final List<String> yahooSymbols;
  final List<String> timeframes;
  final Future<void> Function(String symbol, String timeframe, String mode)
      onAnalyze;
  final MarketService market;
  final Map<dynamic, dynamic>? result;
  final ValueChanged<String>? onCopy;
  final ValueChanged<String>? onSpeak;
  final ValueChanged<WatchedTrade>? onWatch;
  final ValueChanged<String>? onUnwatch;
  final List<WatchedTrade> watched;
  final VoidCallback? onOpenScreenshot;
  final VoidCallback? onOpenSettings;

  @override
  State<AnalysisTab> createState() => _AnalysisTabState();
}

class _AnalysisTabState extends State<AnalysisTab> {
  late String _symbol;
  String _timeframe = '4h';
  String _mode = SpirexStrings.modeNormal;
  bool _running = false;
  int _stage = 0;
  Timer? _stageTimer;
  final Map<String, _StripQuote> _quotes = <String, _StripQuote>{};

  static const _modes = [SpirexStrings.modeNormal, SpirexStrings.modePro];
  static const _stages = [
    SpirexStrings.stageCollect,
    SpirexStrings.stageCandles,
    SpirexStrings.stagePlan,
    SpirexStrings.stageReport,
  ];

  List<String> get _allSymbols => [
        ...widget.cryptoSymbols,
        ...widget.yahooSymbols,
      ];

  @override
  void initState() {
    super.initState();
    _symbol = widget.cryptoSymbols.isNotEmpty
        ? widget.cryptoSymbols.first
        : 'BTCUSDT';
    unawaited(_loadStripQuotes());
  }

  @override
  void dispose() {
    _stageTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadStripQuotes() async {
    await Future.wait(_allSymbols.map((symbol) async {
      try {
        if (symbol == 'GOLD') {
          final gold = await widget.market.fetchGoldPrice();
          if (mounted) {
            setState(() => _quotes['GOLD'] = _StripQuote(gold.price, 0));
          }
        } else if (MarketService.isYahooSymbol(symbol)) {
          final chart = await widget.market.fetchYahooChart(symbol);
          if (mounted) {
            setState(() => _quotes[symbol] =
                _StripQuote(chart.lastPrice, chart.changePercent));
          }
        } else {
          final ticker = await widget.market.fetchTicker(symbol);
          if (mounted) {
            setState(() => _quotes[symbol] = _StripQuote(
                ticker.lastPrice, ticker.priceChangePercent));
          }
        }
      } catch (_) {
        // One failing symbol must not blank the strip.
      }
    }));
  }

  Future<void> _run() async {
    if (_running) return;
    setState(() {
      _running = true;
      _stage = 0;
    });
    _stageTimer = Timer.periodic(const Duration(milliseconds: 1100), (timer) {
      if (!mounted) return;
      if (_stage < _stages.length - 1) {
        setState(() => _stage++);
      }
    });
    try {
      await widget.onAnalyze(_symbol, _timeframe, _mode);
    } finally {
      _stageTimer?.cancel();
      if (mounted) {
        setState(() => _running = false);
      }
    }
  }

  bool get _isWatchingCurrent =>
      widget.watched.any((trade) =>
          trade.symbol.toUpperCase() == _symbol.toUpperCase() &&
          trade.status == 'watching');

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        _topBar(width),
        const SizedBox(height: 8),
        _symbolStrip(width),
        const SizedBox(height: 10),
        _timeframeControl(),
        const SizedBox(height: 10),
        _modeControl(),
        const SizedBox(height: 12),
        if (widget.watched.isNotEmpty) _watchSection(),
        _ctaButton(),
        if (_running) _loadingStepper(),
        const SizedBox(height: 6),
        if (widget.result != null)
          _ResultCard(
            result: widget.result!,
            onCopy: widget.onCopy,
            onSpeak: widget.onSpeak,
            watching: _isWatchingCurrent,
            onWatch: _watchCurrent,
            onUnwatch: () => widget.onUnwatch
                ?.call(_watchIdFor(widget.result!['symbol'])),
            onOpenScreenshot: widget.onOpenScreenshot,
          ),
        if (widget.result != null) ...[
          const SizedBox(height: 10),
          _chartForResult(widget.result!),
        ],
        const SizedBox(height: 6),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: ArabicText(
            'تنبيه: الأصول الرقمية شديدة التقلب. هذه المعلومات تعليمية ولا تمثل نصيحة مالية أو ضمانًا للنتائج.',
            fontSize: 12,
            color: AppColors.textMuted,
          ),
        ),
      ],
    );
  }

  String _watchIdFor(dynamic symbol, [dynamic market]) {
    final symbolText = symbol?.toString() ?? _symbol;
    final marketText = market?.toString() ?? 'spot';
    return '$symbolText-$marketText'.toUpperCase();
  }

  void _watchCurrent() {
    final result = widget.result;
    if (result == null) return;
    final symbol = result['symbol']?.toString() ?? _symbol;
    final marketType = result['market']?.toString() ?? 'spot';
    final trade = WatchedTrade(
      id: _watchIdFor(symbol, marketType),
      symbol: symbol.toUpperCase(),
      timeframe: result['timeframe']?.toString() ?? _timeframe,
      createdAt: DateTime.now().toUtc(),
      status: 'watching',
      marketType: marketType,
      entryLow: _asDouble(result['entryLow']) ?? _asDouble(result['entry']),
      entryHigh: _asDouble(result['entryHigh']),
      stopLoss: _asDouble(result['stopLoss']),
      target1: _asDouble(result['target1']),
      target2: _asDouble(result['target2']),
      decision: result['decision']?.toString() ?? 'BUY',
    );
    widget.onWatch?.call(trade);
  }

  double? _asDouble(dynamic value) =>
      value is num ? value.toDouble() : double.tryParse('$value');

  // ---- top bar ----
  Widget _topBar(double width) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: Row(
          children: [
            IconButton(
              onPressed: widget.onOpenSettings,
              icon: const Icon(Icons.settings_outlined,
                  color: AppColors.textSecondary),
              tooltip: 'الإعدادات',
            ),
            const Spacer(),
            ArabicText(SpirexStrings.appName,
                fontSize: 24, weight: FontWeight.w700),
            const Spacer(),
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: AppColors.greenPrimary,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                      color: AppColors.greenPrimary.withOpacity(0.6),
                      blurRadius: 6),
                ],
              ),
            ),
            const SizedBox(width: 12),
          ],
        ),
      );

  // ---- symbol strip ----
  Widget _symbolStrip(double width) => SizedBox(
        height: 72,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          itemCount: _allSymbols.length,
          separatorBuilder: (_, __) => const SizedBox(width: 8),
          itemBuilder: (context, index) {
            final symbol = _allSymbols[index];
            return _SymbolChip(
              symbol: symbol,
              quote: _quotes[symbol],
              selected: symbol == _symbol,
              onTap: () => setState(() => _symbol = symbol),
            );
          },
        ),
      );

  // ---- timeframe pills ----
  Widget _timeframeControl() => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            Expanded(
              child: _SegmentedPill(
                height: 40,
                options: widget.timeframes,
                selected: _timeframe,
                onSelected: (value) => setState(() => _timeframe = value),
              ),
            ),
          ],
        ),
      );

  // ---- mode pills ----
  Widget _modeControl() => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            Expanded(
              child: _SegmentedPill(
                height: 40,
                options: _modes,
                selected: _mode,
                onSelected: (value) => setState(() => _mode = value),
                trailingIcon: _mode == SpirexStrings.modePro
                    ? const Icon(Icons.star,
                        size: 14, color: AppColors.goldBright)
                    : null,
              ),
            ),
          ],
        ),
      );

  // ---- CTA ----
  Widget _ctaButton() => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 56,
              child: FilledButton(
                onPressed: _running ? null : _run,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.greenPrimary,
                  foregroundColor: AppColors.textOnGreen,
                  disabledBackgroundColor:
                      AppColors.greenPrimary.withOpacity(0.5),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16)),
                  textStyle: const TextStyle(
                    fontFamily: AppFonts.cairoBold,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                child: ArabicText(SpirexStrings.analyzeNow,
                    fontSize: 18, weight: FontWeight.w700,
                    color: AppColors.textOnGreen),
              ),
            ),
            const SizedBox(height: 6),
            ArabicText(SpirexStrings.fastReadsSubtitle,
                fontSize: 12,
                color: AppColors.textMuted,
                textAlign: TextAlign.center),
          ],
        ),
      );

  // ---- loading stepper ----
  Widget _loadingStepper() => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
        child: SpirexCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < _stages.length; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      if (i < _stage)
                        const Icon(Icons.check_circle,
                            size: 18, color: AppColors.greenSecondary)
                      else if (i == _stage)
                        _PulsingDot()
                      else
                        Icon(Icons.circle_outlined,
                            size: 16, color: AppColors.textDisabled),
                      const SizedBox(width: 10),
                      ArabicText(
                        _stages[i],
                        fontSize: 14,
                        color: i <= _stage
                            ? AppColors.textPrimary
                            : AppColors.textDisabled,
                        weight: i == _stage
                            ? FontWeight.w600
                            : FontWeight.w400,
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      );

  // ---- watch section ----
  Widget _watchSection() => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
              child: Row(
                children: [
                  ArabicText(SpirexStrings.watching,
                      fontSize: 14, weight: FontWeight.w700),
                  const SizedBox(width: 8),
                  ArabicText(SpirexStrings.checkedEvery5,
                      fontSize: 11, color: AppColors.textMuted),
                ],
              ),
            ),
            SizedBox(
              height: 74,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: widget.watched.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (context, index) =>
                    _WatchCard(trade: widget.watched[index]),
              ),
            ),
          ],
        ),
      );

  // ---- chart ----
  Widget _chartForResult(Map<dynamic, dynamic> result) {
    final raw = result['candles'];
    final candles = raw is List
        ? raw.whereType<Candle>().toList(growable: false)
        : <Candle>[];
    if (candles.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: SpirexCard(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ArabicText('الشموع · EMA20',
                    fontSize: 12,
                    color: AppColors.textMuted,
                    weight: FontWeight.w600),
                const SizedBox(width: 8),
                Container(
                  width: 12,
                  height: 2,
                  color: AppColors.goldPrimary.withOpacity(0.6),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SpirexCandlestickChart(candles: candles),
          ],
        ),
      ),
    );
  }
}

class _PulsingDot extends StatefulWidget {
  @override
  State<_PulsingDot> createState() => _PulsingDotState();
}

class _PulsingDotState extends State<_PulsingDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 900))
    ..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: Tween<double>(begin: 0.3, end: 1).animate(_controller),
        child: Container(
          width: 10,
          height: 10,
          decoration: const BoxDecoration(
            color: AppColors.greenPrimary,
            shape: BoxShape.circle,
          ),
        ),
      );
}

class _SymbolChip extends StatelessWidget {
  const _SymbolChip({
    required this.symbol,
    required this.selected,
    required this.onTap,
    this.quote,
  });

  final String symbol;
  final bool selected;
  final VoidCallback onTap;
  final _StripQuote? quote;

  @override
  Widget build(BuildContext context) {
    final change = quote?.changePercent ?? 0;
    final Color changeColor = change > 0.05
        ? AppColors.greenSecondary
        : change < -0.05
            ? AppColors.redPrimary
            : AppColors.goldPrimary;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 108,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.greenGhost : Colors.transparent,
          border: Border(
            bottom: BorderSide(
              color: selected ? AppColors.greenPrimary : Colors.transparent,
              width: 2,
            ),
          ),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(10)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Row(
              children: [
                _symbolIcon(symbol),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    _ticker(symbol),
                    style: const TextStyle(
                      fontFamily: AppFonts.chakraSemiBold,
                      fontSize: 13,
                      color: AppColors.textPrimary,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: Text(
                    quote == null
                        ? '…'
                        : formatNumber(quote!.price,
                            decimals: quote!.price < 10 ? 4 : 2),
                    style: const TextStyle(
                      fontFamily: AppFonts.chakraBold,
                      fontSize: 13,
                      color: AppColors.textPrimary,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 4),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  decoration: BoxDecoration(
                    color: changeColor.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    quote == null
                        ? ''
                        : '${change > 0 ? '+' : ''}${change.toStringAsFixed(1)}%',
                    style: TextStyle(
                      fontFamily: AppFonts.chakraSemiBold,
                      fontSize: 10,
                      color: changeColor,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _ticker(String symbol) => switch (symbol) {
        'BTCUSDT' => 'BTC',
        'ETHUSDT' => 'ETH',
        'SOLUSDT' => 'SOL',
        'BNBUSDT' => 'BNB',
        'XRPUSDT' => 'XRP',
        'DOGEUSDT' => 'DOGE',
        'ADAUSDT' => 'ADA',
        'AVAXUSDT' => 'AVAX',
        'LINKUSDT' => 'LINK',
        'TONUSDT' => 'TON',
        'GOLD' => 'XAU',
        'GBPUSD=X' => 'GBP/USD',
        'EURUSD=X' => 'EUR/USD',
        'USDJPY=X' => 'USD/JPY',
        'XAUUSD=X' => 'XAU/USD',
        '^GSPC' => 'SPX',
        '^IXIC' => 'NDX',
        '^DJI' => 'DJI',
        _ => symbol,
      };

  Widget _symbolIcon(String symbol) {
    final normalized = symbol.toUpperCase();
    if (MarketService.isYahooSymbol(normalized)) {
      return Container(
        width: 18,
        height: 18,
        decoration: BoxDecoration(
          color: AppColors.goldGhostLow,
          shape: BoxShape.circle,
        ),
        child: const Icon(Icons.trending_up,
            size: 11, color: AppColors.goldPrimary),
      );
    }
    return Container(
      width: 18,
      height: 18,
      decoration: BoxDecoration(
        color: AppColors.greenGhost,
        shape: BoxShape.circle,
      ),
      child: Center(
        child: Text(
          _ticker(symbol).substring(0, 1),
          style: const TextStyle(
            fontFamily: AppFonts.chakraBold,
            fontSize: 9,
            color: AppColors.greenSecondary,
          ),
        ),
      ),
    );
  }
}

class _SegmentedPill extends StatelessWidget {
  const _SegmentedPill({
    required this.height,
    required this.options,
    required this.selected,
    required this.onSelected,
    this.trailingIcon,
  });

  final double height;
  final List<String> options;
  final String selected;
  final ValueChanged<String> onSelected;
  final Widget? trailingIcon;

  @override
  Widget build(BuildContext context) => Container(
        height: height,
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: AppColors.bgSurface,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            for (final option in options) ...[
              Expanded(
                child: GestureDetector(
                  onTap: () => onSelected(option),
                  child: Container(
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: option == selected
                          ? AppColors.greenPrimary
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          option,
                          style: TextStyle(
                            fontFamily: option == SpirexStrings.modePro
                                ? AppFonts.cairoSemiBold
                                : AppFonts.chakraSemiBold,
                            fontSize: 13,
                            color: option == selected
                                ? AppColors.textOnGreen
                                : AppColors.textSecondary,
                          ),
                        ),
                        if (option == selected && trailingIcon != null) ...[
                          const SizedBox(width: 5),
                          trailingIcon!,
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              if (option != options.last) const SizedBox(width: 4),
            ],
          ],
        ),
      );
}

class _WatchCard extends StatelessWidget {
  const _WatchCard({required this.trade});

  final WatchedTrade trade;

  @override
  Widget build(BuildContext context) {
    final statusText = switch (trade.status) {
      'triggered' => SpirexStrings.agentExecuting,
      'completed' => SpirexStrings.agentRead,
      _ => SpirexStrings.agentWatching,
    };
    final statusColor = switch (trade.status) {
      'triggered' => AppColors.orange,
      'completed' => AppColors.greenSecondary,
      _ => AppColors.greenPrimary,
    };
    return Container(
      width: 190,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.bgCard,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.borderGreen),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${trade.symbol} · ${relativeTimeArabic(trade.createdAt)}',
                  style: const TextStyle(
                    fontFamily: AppFonts.cairoSemiBold,
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Icon(Icons.visibility, size: 14, color: statusColor),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              if (trade.target1 != null)
                Text(
                  '🎯 ${formatNumber(trade.target1!, decimals: trade.target1! < 10 ? 4 : 2)}',
                  style: const TextStyle(
                    fontFamily: AppFonts.chakraSemiBold,
                    fontSize: 11,
                    color: AppColors.greenSecondary,
                  ),
                ),
              const SizedBox(width: 10),
              if (trade.stopLoss != null)
                Text(
                  '🛑 ${formatNumber(trade.stopLoss!, decimals: trade.stopLoss! < 10 ? 4 : 2)}',
                  style: const TextStyle(
                    fontFamily: AppFonts.chakraSemiBold,
                    fontSize: 11,
                    color: AppColors.redPrimary,
                  ),
                ),
            ],
          ),
          const Spacer(),
          Text(
            statusText,
            style: TextStyle(
              fontFamily: AppFonts.cairoRegular,
              fontSize: 10,
              color: statusColor,
            ),
          ),
        ],
      ),
    );
  }
}

/// The main result card: decision + grade header, plan box, chips, rationale,
/// invalidation, conclusion and the action buttons.
class _ResultCard extends StatelessWidget {
  const _ResultCard({
    required this.result,
    required this.watching,
    required this.onWatch,
    required this.onUnwatch,
    this.onCopy,
    this.onSpeak,
    this.onOpenScreenshot,
  });

  final Map<dynamic, dynamic> result;
  final bool watching;
  final VoidCallback onWatch;
  final VoidCallback onUnwatch;
  final ValueChanged<String>? onCopy;
  final ValueChanged<String>? onSpeak;
  final VoidCallback? onOpenScreenshot;

  String _field(String key) => result[key]?.toString() ?? '';

  String _value(dynamic value) {
    if (value == null) return '—';
    final number = value is num
        ? value.toDouble()
        : double.tryParse(value.toString());
    if (number == null) return value.toString();
    return formatNumber(number, decimals: number < 10 ? 4 : 2);
  }

  @override
  Widget build(BuildContext context) {
    final decision = _field('decision');
    final grade = _field('grade');
    final quickRead = _field('quickRead');
    final rationale = _field('rationale');
    final playbook = _field('playbook');
    final invalidation = _field('invalidation');
    final conclusion = _field('conclusion');
    final waitReason = _field('waitReason');
    final confidence = _field('confidence');
    final riskReward = _field('riskReward');
    final createdAt = DateTime.tryParse(_field('createdAt'));
    final fullText = result['rawMarkdown']?.toString() ??
        [quickRead, rationale, invalidation, conclusion]
            .where((part) => part.isNotEmpty)
            .join('\n');

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: SpirexCard(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header: BUY/SELL/WAIT + grade.
            Row(
              children: [
                DirectionBadge(decision: decision.isEmpty ? null : decision),
                const SizedBox(width: 8),
                GradeBadge(grade: grade.isEmpty ? null : grade),
                const Spacer(),
                ArabicText(
                  '${_field('symbol')} · ${_field('timeframe')}',
                  fontSize: 12,
                  color: AppColors.textMuted,
                  weight: FontWeight.w600,
                ),
                if (createdAt != null) ...[
                  const SizedBox(width: 8),
                  ArabicText(relativeTimeArabic(createdAt),
                      fontSize: 12, color: AppColors.textMuted),
                ],
              ],
            ),
            const SizedBox(height: 16),
            if (decision == 'WAIT')
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ArabicText(SpirexStrings.waitConditions,
                      fontSize: 14, weight: FontWeight.w700,
                      color: AppColors.goldPrimary),
                  const SizedBox(height: 8),
                  ArabicText(waitReason.isEmpty ? quickRead : waitReason,
                      fontSize: 13, color: AppColors.textSecondary),
                ],
              )
            else ...[
              // Plan box.
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.bgBase,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.borderSoft),
                ),
                child: Column(
                  children: [
                    PlanRow(
                      label: 'الدخول',
                      value: result['entryLow'] != null
                          ? '${_value(result['entryLow'])} - ${_value(result['entryHigh'] ?? result['entry'])}'
                          : _value(result['entry']),
                    ),
                    PlanRow(label: 'الوقف', value: _value(result['stopLoss']),
                        valueColor: AppColors.redPrimary),
                    PlanRow(
                      label: 'الهدف 1',
                      value: _value(result['target1']),
                      valueColor: AppColors.greenSecondary,
                      trailing: const GradeBadge(grade: 'A', small: true),
                    ),
                    PlanRow(
                      label: 'الهدف 2',
                      value: _value(result['target2']),
                      valueColor: AppColors.greenSecondary,
                      trailing: const GradeBadge(grade: 'B', small: true),
                    ),
                    PlanRow(
                        label: 'R:R',
                        value: riskReward.isEmpty ? '—' : riskReward),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (confidence.isNotEmpty)
                    InfoChip(
                      label: 'Confidence $confidence',
                      icon: Icons.bolt,
                      color: switch (confidence.toUpperCase()) {
                        'HIGH' => AppColors.greenSecondary,
                        'MEDIUM' => AppColors.goldPrimary,
                        _ => AppColors.orange,
                      },
                    ),
                  InfoChip(
                    label: playbook.isEmpty
                        ? 'Playbook: لا يوجد نمط محدد'
                        : 'Playbook: $playbook',
                    icon: Icons.auto_awesome,
                    color: AppColors.goldPrimary,
                  ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            if (quickRead.isNotEmpty && decision != 'WAIT') ...[
              ArabicText('القراءة السريعة',
                  fontSize: 13,
                  color: AppColors.textMuted,
                  weight: FontWeight.w600),
              const SizedBox(height: 4),
              ArabicText(quickRead, fontSize: 13),
              const SizedBox(height: 10),
            ],
            if (rationale.isNotEmpty) ...[
              ArabicText('المنطق',
                  fontSize: 13,
                  color: AppColors.textMuted,
                  weight: FontWeight.w600),
              const SizedBox(height: 4),
              ArabicText(rationale, fontSize: 13),
            ],
            if (invalidation.isNotEmpty) ...[
              const SizedBox(height: 10),
              ArabicText('إبطال الفكرة',
                  fontSize: 13,
                  color: AppColors.orange,
                  weight: FontWeight.w600),
              const SizedBox(height: 4),
              ArabicText(invalidation,
                  fontSize: 13, color: AppColors.textSecondary),
            ],
            if (conclusion.isNotEmpty) ...[
              const SizedBox(height: 10),
              ArabicText('الخلاصة',
                  fontSize: 13,
                  color: AppColors.greenSoft,
                  weight: FontWeight.w600),
              const SizedBox(height: 4),
              ArabicText(conclusion, fontSize: 13),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _ActionButton(
                    icon: Icons.volume_up_outlined,
                    label: 'استماع',
                    onTap: onSpeak == null ? null : () => onSpeak!(fullText),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _ActionButton(
                    icon: Icons.copy_outlined,
                    label: 'نسخ',
                    onTap: onCopy == null ? null : () => onCopy!(fullText),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _ActionButton(
                    icon: watching
                        ? Icons.visibility
                        : Icons.visibility_outlined,
                    label: watching ? 'يراقب' : 'راقب',
                    emphasized: watching,
                    onTap: watching ? onUnwatch : onWatch,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                if (watching)
                  Expanded(
                    child: ArabicText(
                      '🟢 ${SpirexStrings.agentWatching} · ${SpirexStrings.checkedEvery5}',
                      fontSize: 11,
                      color: AppColors.greenSecondary,
                    ),
                  ),
                Expanded(
                  child: _ActionButton(
                    icon: Icons.image_outlined,
                    label: 'تحليل صورة',
                    onTap: onOpenScreenshot,
                    outline: true,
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

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.icon,
    required this.label,
    this.onTap,
    this.emphasized = false,
    this.outline = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool emphasized;
  final bool outline;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 44,
        child: outline
            ? OutlinedButton.icon(
                onPressed: onTap,
                icon: Icon(icon, size: 16),
                label: Text(label),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.textSecondary,
                  side: const BorderSide(color: AppColors.border),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                  textStyle: const TextStyle(
                      fontFamily: AppFonts.cairoSemiBold, fontSize: 13),
                ),
              )
            : FilledButton.icon(
                onPressed: onTap,
                icon: Icon(icon, size: 16),
                label: Text(label),
                style: FilledButton.styleFrom(
                  backgroundColor: emphasized
                      ? AppColors.greenGhost
                      : AppColors.bgSurface,
                  foregroundColor: emphasized
                      ? AppColors.greenSecondary
                      : AppColors.textPrimary,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                  textStyle: const TextStyle(
                      fontFamily: AppFonts.cairoSemiBold, fontSize: 13),
                ),
              ),
      );
}
