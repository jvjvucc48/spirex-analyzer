import 'package:flutter/material.dart';

import 'tabs.dart';

/// Root navigation shell for Spirex Analyzer.
///
/// All data and service interactions are injected by the host app. The UI does
/// not import or assume any application model types.
class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    this.initialTab = 0,
    this.isDark = false,
    this.onThemeChanged,
    this.symbols,
    this.timeframes,
    this.modes,
    this.onAnalyze,
    this.onCopy,
    this.onSpeak,
    this.onSave,
    this.analysisResult,
    this.marketItems,
    this.newsItems,
    this.historyItems,
    this.onLoadMarket,
    this.onLoadNews,
    this.onOpenHistoryItem,
    this.onSettingsChanged,
  });

  final int initialTab;
  final bool isDark;
  final ValueChanged<bool>? onThemeChanged;
  final List<String>? symbols;
  final List<String>? timeframes;
  final List<String>? modes;
  final void Function(String symbol, String timeframe, String mode)? onAnalyze;
  final ValueChanged<String>? onCopy;
  final ValueChanged<String>? onSpeak;
  final ValueChanged<Map<dynamic, dynamic>>? onSave;
  final Map<dynamic, dynamic>? analysisResult;
  final List<Map<dynamic, dynamic>>? marketItems;
  final List<Map<dynamic, dynamic>>? newsItems;
  final List<Map<dynamic, dynamic>>? historyItems;
  final VoidCallback? onLoadMarket;
  final VoidCallback? onLoadNews;
  final ValueChanged<Map<dynamic, dynamic>>? onOpenHistoryItem;
  final ValueChanged<Map<String, dynamic>>? onSettingsChanged;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  late int _index;
  static const _teal = Color(0xFF0E7C66);
  static const _gold = Color(0xFFD4AF37);

  @override
  void initState() {
    super.initState();
    _index = widget.initialTab.clamp(0, 4);
  }

  @override
  Widget build(BuildContext context) {
    final dark = widget.isDark;
    final scheme = ColorScheme.fromSeed(
      seedColor: _teal,
      brightness: dark ? Brightness.dark : Brightness.light,
      primary: _teal,
      secondary: _gold,
    );
    final pages = <Widget>[
      AnalysisTab(
        symbols: widget.symbols,
        timeframes: widget.timeframes,
        modes: widget.modes,
        onAnalyze: widget.onAnalyze,
        onCopy: widget.onCopy,
        onSpeak: widget.onSpeak,
        onSave: widget.onSave,
        result: widget.analysisResult,
      ),
      MarketTab(items: widget.marketItems, onRefresh: widget.onLoadMarket),
      NewsTab(items: widget.newsItems, onRefresh: widget.onLoadNews),
      HistoryTab(items: widget.historyItems, onOpen: widget.onOpenHistoryItem),
      SettingsTab(
        isDark: dark,
        onThemeChanged: widget.onThemeChanged,
        onChanged: widget.onSettingsChanged,
      ),
    ];
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Theme(
        data: ThemeData(
          useMaterial3: true,
          colorScheme: scheme,
          scaffoldBackgroundColor:
              dark ? const Color(0xFF101714) : const Color(0xFFF5F7F5),
          appBarTheme: AppBarTheme(
            backgroundColor:
                dark ? const Color(0xFF101714) : const Color(0xFFF5F7F5),
            surfaceTintColor: Colors.transparent,
            centerTitle: false,
          ),
          cardTheme: CardTheme(
            elevation: 0,
            color: dark ? const Color(0xFF19221E) : Colors.white,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          ),
          inputDecorationTheme: InputDecorationTheme(
            filled: true,
            fillColor: dark ? const Color(0xFF202A25) : const Color(0xFFF1F5F2),
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none),
          ),
        ),
        child: Scaffold(
          body: SafeArea(
            bottom: false,
            child: IndexedStack(index: _index, children: pages),
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _index,
            onDestinationSelected: (value) => setState(() => _index = value),
            destinations: const [
              NavigationDestination(
                  icon: Icon(Icons.insights_outlined),
                  selectedIcon: Icon(Icons.insights),
                  label: 'تحليل'),
              NavigationDestination(
                  icon: Icon(Icons.candlestick_chart_outlined),
                  selectedIcon: Icon(Icons.candlestick_chart),
                  label: 'السوق'),
              NavigationDestination(
                  icon: Icon(Icons.newspaper_outlined),
                  selectedIcon: Icon(Icons.newspaper),
                  label: 'الأخبار'),
              NavigationDestination(
                  icon: Icon(Icons.history),
                  selectedIcon: Icon(Icons.history_toggle_off),
                  label: 'السجل'),
              NavigationDestination(
                  icon: Icon(Icons.tune),
                  selectedIcon: Icon(Icons.tune),
                  label: 'الإعدادات'),
            ],
          ),
        ),
      ),
    );
  }
}
