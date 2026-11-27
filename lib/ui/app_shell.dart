import 'package:flutter/material.dart';

import '../core/colors.dart';
import '../models.dart';
import '../services/market_service.dart';
import 'analysis_tab.dart';
import 'history_tab.dart';
import 'market_tab.dart';
import 'playbook_tab.dart';
import 'settings_tab.dart';

/// Root navigation shell: Analysis · Market · Playbook · History · Settings.
class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    required this.cryptoSymbols,
    required this.yahooSymbols,
    required this.timeframes,
    required this.market,
    required this.onAnalyze,
    required this.onCopy,
    required this.onSpeak,
    required this.onWatch,
    required this.onUnwatch,
    required this.watched,
    required this.newsItems,
    required this.history,
    required this.onOpenHistoryItem,
    required this.onMarkOutcome,
    required this.onClearHistory,
    required this.themeMode,
    required this.onThemeModeChanged,
    required this.language,
    required this.onLanguageChanged,
    required this.model,
    required this.onModelChanged,
    required this.voice,
    required this.onVoiceChanged,
    required this.ttsEnabled,
    required this.onTtsChanged,
    required this.riskPreset,
    required this.onRiskPresetChanged,
    required this.marketType,
    required this.onMarketTypeChanged,
    required this.onClearWatchlist,
    this.analysisResult,
    this.onOpenScreenshot,
    this.onRefreshNews,
    this.initialTab = 0,
  });

  final List<String> cryptoSymbols;
  final List<String> yahooSymbols;
  final List<String> timeframes;
  final MarketService market;
  final Future<void> Function(String symbol, String timeframe, String mode)
      onAnalyze;
  final ValueChanged<String> onCopy;
  final ValueChanged<String> onSpeak;
  final ValueChanged<WatchedTrade> onWatch;
  final ValueChanged<String> onUnwatch;
  final List<WatchedTrade> watched;
  final List<Map<dynamic, dynamic>>? newsItems;
  final List<Map<String, dynamic>> history;
  final ValueChanged<Map<String, dynamic>> onOpenHistoryItem;
  final void Function(String id, bool win) onMarkOutcome;
  final VoidCallback onClearHistory;
  final String themeMode;
  final ValueChanged<String> onThemeModeChanged;
  final String language;
  final ValueChanged<String> onLanguageChanged;
  final String model;
  final ValueChanged<String> onModelChanged;
  final String voice;
  final ValueChanged<String> onVoiceChanged;
  final bool ttsEnabled;
  final ValueChanged<bool> onTtsChanged;
  final String riskPreset;
  final ValueChanged<String> onRiskPresetChanged;
  final String marketType;
  final ValueChanged<String> onMarketTypeChanged;
  final VoidCallback onClearWatchlist;
  final Map<dynamic, dynamic>? analysisResult;
  final VoidCallback? onOpenScreenshot;
  final VoidCallback? onRefreshNews;
  final int initialTab;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  late int _index = widget.initialTab.clamp(0, 4);

  @override
  Widget build(BuildContext context) {
    final isEnglish = widget.language == 'en';
    final pages = <Widget>[
      AnalysisTab(
        cryptoSymbols: widget.cryptoSymbols,
        yahooSymbols: widget.yahooSymbols,
        timeframes: widget.timeframes,
        onAnalyze: widget.onAnalyze,
        market: widget.market,
        result: widget.analysisResult,
        onCopy: widget.onCopy,
        onSpeak: widget.onSpeak,
        onWatch: widget.onWatch,
        onUnwatch: widget.onUnwatch,
        watched: widget.watched,
        onOpenScreenshot: widget.onOpenScreenshot,
        onOpenSettings: () => setState(() => _index = 4),
      ),
      MarketTab(
        market: widget.market,
        newsItems: widget.newsItems,
        onRefreshNews: widget.onRefreshNews,
      ),
      PlaybookTab(history: widget.history),
      HistoryTab(
        items: widget.history,
        onOpen: widget.onOpenHistoryItem,
        onMarkOutcome: widget.onMarkOutcome,
        onClear: widget.onClearHistory,
      ),
      SettingsTab(
        themeMode: widget.themeMode,
        onThemeModeChanged: widget.onThemeModeChanged,
        language: widget.language,
        onLanguageChanged: widget.onLanguageChanged,
        model: widget.model,
        onModelChanged: widget.onModelChanged,
        voice: widget.voice,
        onVoiceChanged: widget.onVoiceChanged,
        ttsEnabled: widget.ttsEnabled,
        onTtsChanged: widget.onTtsChanged,
        riskPreset: widget.riskPreset,
        onRiskPresetChanged: widget.onRiskPresetChanged,
        marketType: widget.marketType,
        onMarketTypeChanged: widget.onMarketTypeChanged,
        onClearHistory: widget.onClearHistory,
        onClearWatchlist: widget.onClearWatchlist,
      ),
    ];
    return Directionality(
      textDirection: isEnglish ? TextDirection.ltr : TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppColors.bgRoot,
        body: SafeArea(
          bottom: false,
          child: IndexedStack(index: _index, children: pages),
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: (value) => setState(() => _index = value),
          height: 64,
          destinations: [
            NavigationDestination(
              icon: const Icon(Icons.insights_outlined),
              selectedIcon:
                  const Icon(Icons.insights, color: AppColors.greenPrimary),
              label: isEnglish ? 'Analyze' : 'تحليل',
            ),
            NavigationDestination(
              icon: const Icon(Icons.candlestick_chart_outlined),
              selectedIcon: const Icon(Icons.candlestick_chart,
                  color: AppColors.greenPrimary),
              label: isEnglish ? 'Market' : 'السوق',
            ),
            NavigationDestination(
              icon: const Icon(Icons.auto_awesome_outlined),
              selectedIcon:
                  const Icon(Icons.auto_awesome, color: AppColors.goldPrimary),
              label: 'Playbook',
            ),
            NavigationDestination(
              icon: const Icon(Icons.history_outlined),
              selectedIcon:
                  const Icon(Icons.history, color: AppColors.greenPrimary),
              label: isEnglish ? 'History' : 'السجل',
            ),
            NavigationDestination(
              icon: const Icon(Icons.tune),
              selectedIcon: const Icon(Icons.tune, color: AppColors.greenPrimary),
              label: isEnglish ? 'Settings' : 'الإعدادات',
            ),
          ],
        ),
      ),
    );
  }
}
