import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

const Color _teal = Color(0xFF0E7C66);
const Color _gold = Color(0xFFD4AF37);

String _text(dynamic value, [String fallback = '—']) =>
    value == null ? fallback : '$value';
double? _number(dynamic value) =>
    value is num ? value.toDouble() : double.tryParse('$value');

class _PageHeader extends StatelessWidget {
  const _PageHeader({required this.title, this.subtitle, this.trailing});
  final String title;
  final String? subtitle;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
        child: Row(children: [
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(title,
                    style: Theme.of(context)
                        .textTheme
                        .headlineSmall
                        ?.copyWith(fontWeight: FontWeight.w800)),
                if (subtitle != null) ...[
                  const SizedBox(height: 4),
                  Text(subtitle!,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color:
                              Theme.of(context).colorScheme.onSurfaceVariant))
                ],
              ])),
          if (trailing != null) trailing!,
        ]),
      );
}

class AnalysisTab extends StatefulWidget {
  const AnalysisTab(
      {super.key,
      this.symbols,
      this.timeframes,
      this.modes,
      this.onAnalyze,
      this.onCopy,
      this.onSpeak,
      this.onSave,
      this.result});
  final List<String>? symbols;
  final List<String>? timeframes;
  final List<String>? modes;
  final void Function(String symbol, String timeframe, String mode)? onAnalyze;
  final ValueChanged<String>? onCopy;
  final ValueChanged<String>? onSpeak;
  final ValueChanged<Map<dynamic, dynamic>>? onSave;
  final Map<dynamic, dynamic>? result;
  @override
  State<AnalysisTab> createState() => _AnalysisTabState();
}

class _AnalysisTabState extends State<AnalysisTab>
    with SingleTickerProviderStateMixin {
  late String _symbol, _timeframe, _mode;
  bool _running = false;
  bool _expanded = false;
  int _stage = 0;
  Timer? _timer;
  final _stages = const [
    'جاري التحقق من بيانات السوق…',
    'تحليل الاتجاه والزخم…',
    'حساب مستويات المخاطرة…'
  ];

  @override
  void initState() {
    super.initState();
    _symbol = (widget.symbols?.isNotEmpty ?? false)
        ? widget.symbols!.first
        : 'BTC/USDT';
    _timeframe = (widget.timeframes?.isNotEmpty ?? false)
        ? widget.timeframes!.first
        : '4 ساعات';
    _mode =
        (widget.modes?.isNotEmpty ?? false) ? widget.modes!.first : 'متوازن';
  }

  @override
  void didUpdateWidget(covariant AnalysisTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.result != widget.result &&
        widget.result != null &&
        _running) {
      _timer?.cancel();
      setState(() {
        _running = false;
        _stage = 0;
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _run() {
    if (_running) return;
    setState(() {
      _running = true;
      _stage = 0;
    });
    _timer = Timer.periodic(const Duration(milliseconds: 950), (timer) {
      if (!mounted) return;
      if (_stage < _stages.length - 1) {
        setState(() => _stage++);
      } else {
        timer.cancel();
        setState(() => _running = false);
      }
    });
    widget.onAnalyze?.call(_symbol, _timeframe, _mode);
  }

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    return ListView(padding: const EdgeInsets.only(bottom: 28), children: [
      const _PageHeader(
          title: 'مركز التحليل',
          subtitle: 'تحليل فني منظم — ليس توصية استثمارية'),
      Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Card(
              child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text('إعداد التحليل',
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(fontWeight: FontWeight.bold)),
                        const SizedBox(height: 14),
                        LayoutBuilder(builder: (context, constraints) {
                          final compact = constraints.maxWidth < 480;
                          final fields = [
                            _selector(
                                'الأصل',
                                _symbol,
                                widget.symbols ??
                                    const [
                                      'BTC/USDT',
                                      'ETH/USDT',
                                      'SOL/USDT',
                                      'BNB/USDT'
                                    ],
                                (v) => setState(() => _symbol = v)),
                            _selector(
                                'الإطار الزمني',
                                _timeframe,
                                widget.timeframes ??
                                    const [
                                      '15 دقيقة',
                                      '1 ساعة',
                                      '4 ساعات',
                                      'يومي'
                                    ],
                                (v) => setState(() => _timeframe = v)),
                            _selector(
                                'نمط التحليل',
                                _mode,
                                widget.modes ??
                                    const ['محافظ', 'متوازن', 'نشط'],
                                (v) => setState(() => _mode = v)),
                          ];
                          return compact
                              ? Column(
                                  children: fields
                                      .map((e) => Padding(
                                          padding:
                                              const EdgeInsets.only(bottom: 10),
                                          child: e))
                                      .toList())
                              : Row(
                                  children: fields
                                      .map((e) => Expanded(
                                          child: Padding(
                                              padding:
                                                  const EdgeInsetsDirectional
                                                      .only(end: 8),
                                              child: e)))
                                      .toList());
                        }),
                        const SizedBox(height: 12),
                        FilledButton.icon(
                            onPressed: _running ? null : _run,
                            icon: _running
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2, color: Colors.white))
                                : const Icon(Icons.auto_graph),
                            label:
                                Text(_running ? 'قيد التحليل' : 'ابدأ التحليل'),
                            style: FilledButton.styleFrom(
                                minimumSize: const Size.fromHeight(50))),
                        if (_running) ...[
                          const SizedBox(height: 14),
                          LinearProgressIndicator(
                              value: (_stage + 1) / _stages.length,
                              borderRadius: BorderRadius.circular(8)),
                          const SizedBox(height: 8),
                          Text(_stages[_stage],
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.bodySmall)
                        ],
                      ])))),
      const SizedBox(height: 8),
      if (widget.result != null)
        _ResultCard(
            result: widget.result!,
            onCopy: widget.onCopy,
            onSpeak: widget.onSpeak,
            onSave: widget.onSave,
            expanded: _expanded,
            onExpand: () => setState(() => _expanded = !_expanded))
      else
        _EmptyAnalysis(onTap: _run),
      Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: _RiskTools(width: w)),
      Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
          child: Text(
              'تنبيه: الأصول الرقمية شديدة التقلب. هذه المعلومات تعليمية ولا تمثل نصيحة مالية أو ضمانًا للنتائج. تحقّق بنفسك قبل اتخاذ أي قرار.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant))),
    ]);
  }

  Widget _selector(String label, String value, List<String> options,
          ValueChanged<String> onChanged) =>
      DropdownButtonFormField<String>(
          value: options.contains(value) ? value : options.first,
          decoration: InputDecoration(
              labelText: label,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 10)),
          items: options
              .map((e) => DropdownMenuItem(
                  value: e, child: Text(e, overflow: TextOverflow.ellipsis)))
              .toList(),
          onChanged: (v) {
            if (v != null) onChanged(v);
          });
}

class _EmptyAnalysis extends StatelessWidget {
  const _EmptyAnalysis({required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Card(
          child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(children: [
                Container(
                    width: 54,
                    height: 54,
                    decoration: BoxDecoration(
                        color: _teal.withOpacity(.1), shape: BoxShape.circle),
                    child: const Icon(Icons.show_chart, color: _teal)),
                const SizedBox(height: 12),
                Text('بانتظار بيانات التحليل',
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold)),
                const SizedBox(height: 5),
                Text(
                    'ابدأ التحليل لعرض الملخص والمستويات الفنية عند توفر البيانات.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                    onPressed: onTap,
                    icon: const Icon(Icons.refresh),
                    label: const Text('بدء التحليل'))
              ]))));
}

class _ResultCard extends StatelessWidget {
  const _ResultCard(
      {required this.result,
      required this.expanded,
      required this.onExpand,
      this.onCopy,
      this.onSpeak,
      this.onSave});
  final Map<dynamic, dynamic> result;
  final bool expanded;
  final VoidCallback onExpand;
  final ValueChanged<String>? onCopy;
  final ValueChanged<String>? onSpeak;
  final ValueChanged<Map<dynamic, dynamic>>? onSave;
  @override
  Widget build(BuildContext context) {
    final signal = _text(
        result['signal'] ?? result['recommendation'] ?? result['direction'],
        'محايد');
    final confidence = result['confidence'] ?? result['confidence_pct'] ?? '—';
    final isUp = signal.toLowerCase().contains('شراء') ||
        signal.toLowerCase().contains('buy') ||
        signal.toLowerCase().contains('صاعد');
    final color = isUp
        ? _teal
        : signal.contains('بيع') || signal.toLowerCase().contains('sell')
            ? Colors.redAccent
            : _gold;
    final summary = _text(
        result['summary'] ?? result['analysis'] ?? result['reasoning'],
        'لا يتوفر ملخص نصي لهذه النتيجة.');
    return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Card(
            child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(children: [
                        const Icon(Icons.bolt, color: _gold),
                        const SizedBox(width: 8),
                        Expanded(
                            child: Text('نتيجة التحليل',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleMedium
                                    ?.copyWith(fontWeight: FontWeight.bold))),
                        Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 7),
                            decoration: BoxDecoration(
                                color: color.withOpacity(.12),
                                borderRadius: BorderRadius.circular(30)),
                            child: Text(signal,
                                style: TextStyle(
                                    color: color, fontWeight: FontWeight.bold)))
                      ]),
                      const SizedBox(height: 14),
                      Row(children: [
                        _Metric(
                            label: 'الثقة',
                            value:
                                '$confidence${confidence is num || '$confidence'.contains('%') ? '' : ''}'),
                        _Metric(
                            label: 'السعر',
                            value: _text(
                                result['price'] ?? result['current_price'])),
                        _Metric(
                            label: 'الإطار', value: _text(result['timeframe']))
                      ]),
                      const SizedBox(height: 14),
                      Text(summary,
                          maxLines: expanded ? null : 3,
                          overflow: expanded ? null : TextOverflow.ellipsis),
                      if (expanded) ...[
                        const SizedBox(height: 10),
                        Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              'entry',
                              'target',
                              'stop_loss',
                              'support',
                              'resistance'
                            ]
                                .where(result.containsKey)
                                .map((key) => Chip(
                                    label:
                                        Text('${_label(key)}: ${result[key]}')))
                                .toList()),
                        if (result['snapshot'] != null)
                          Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Text(_text(result['snapshot']),
                                  style:
                                      Theme.of(context).textTheme.bodySmall)),
                      ],
                      TextButton.icon(
                          onPressed: onExpand,
                          icon: Icon(
                              expanded ? Icons.expand_less : Icons.expand_more),
                          label: Text(
                              expanded ? 'عرض أقل' : 'تفاصيل ومستويات أكثر')),
                      Row(children: [
                        Expanded(
                            child: OutlinedButton.icon(
                                onPressed: onSpeak == null
                                    ? null
                                    : () => onSpeak!(summary),
                                icon: const Icon(Icons.volume_up_outlined),
                                label: const Text('استماع'))),
                        const SizedBox(width: 8),
                        Expanded(
                            child: OutlinedButton.icon(
                                onPressed: onCopy == null
                                    ? null
                                    : () => onCopy!(summary),
                                icon: const Icon(Icons.copy_outlined),
                                label: const Text('نسخ الملخص'))),
                        const SizedBox(width: 10),
                        Expanded(
                            child: FilledButton.tonalIcon(
                                onPressed: onSave == null
                                    ? null
                                    : () => onSave!(result),
                                icon: const Icon(Icons.bookmark_add_outlined),
                                label: const Text('حفظ')))
                      ]),
                    ]))));
  }

  String _label(String key) =>
      const {
        'entry': 'دخول',
        'target': 'هدف',
        'stop_loss': 'وقف',
        'support': 'دعم',
        'resistance': 'مقاومة'
      }[key] ??
      key;
}

class _Metric extends StatelessWidget {
  const _Metric({required this.label, required this.value});
  final String label, value;
  @override
  Widget build(BuildContext context) => Expanded(
      child: Container(
          margin: const EdgeInsetsDirectional.only(end: 7),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
              color: Theme.of(context)
                  .colorScheme
                  .surfaceContainerHighest
                  .withOpacity(.5),
              borderRadius: BorderRadius.circular(12)),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: Theme.of(context).textTheme.labelSmall),
            const SizedBox(height: 3),
            Text(value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context)
                    .textTheme
                    .titleSmall
                    ?.copyWith(fontWeight: FontWeight.bold))
          ])));
}

class _RiskTools extends StatefulWidget {
  const _RiskTools({required this.width});
  final double width;
  @override
  State<_RiskTools> createState() => _RiskToolsState();
}

class _RiskToolsState extends State<_RiskTools> {
  final _balance = TextEditingController();
  final _risk = TextEditingController(text: '1');
  final _entry = TextEditingController();
  final _stop = TextEditingController();
  bool _check1 = false, _check2 = false, _check3 = false;
  @override
  void dispose() {
    _balance.dispose();
    _risk.dispose();
    _entry.dispose();
    _stop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Card(
          child: ExpansionTile(
              leading: const Icon(Icons.shield_outlined, color: _teal),
              title: const Text('أدوات إدارة المخاطر',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              subtitle: const Text('حجم المركز وقائمة ما قبل التداول'),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              children: [
            Wrap(spacing: 10, runSpacing: 8, children: [
              for (final field in [
                ('الرصيد', _balance),
                ('مخاطرة %', _risk),
                ('سعر الدخول', _entry),
                ('وقف الخسارة', _stop)
              ])
                SizedBox(
                    width: widget.width < 480
                        ? (widget.width - 74) / 2
                        : (widget.width - 90) / 4,
                    child: TextField(
                        controller: field.$2,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: InputDecoration(
                            labelText: field.$1, isDense: true)))
            ]),
            Builder(builder: (context) {
              final balance = _number(_balance.text) ?? 0,
                  risk = (_number(_risk.text) ?? 0) / 100,
                  entry = _number(_entry.text) ?? 0,
                  stop = _number(_stop.text) ?? 0;
              final units = entry != stop && entry > 0
                  ? balance * risk / (entry - stop).abs()
                  : 0;
              return Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Row(children: [
                    const Icon(Icons.calculate_outlined, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                        child: Text(
                            'حجم تقريبي: ${units > 0 ? units.toStringAsFixed(4) : 'أدخل القيم لحسابه'}',
                            style:
                                const TextStyle(fontWeight: FontWeight.w600)))
                  ]));
            }),
            const Divider(height: 22),
            CheckboxListTile(
                value: _check1,
                onChanged: (v) => setState(() => _check1 = v ?? false),
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: const Text('حددتُ نقطة إبطال الفكرة قبل الدخول')),
            CheckboxListTile(
                value: _check2,
                onChanged: (v) => setState(() => _check2 = v ?? false),
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: const Text('حجم المخاطرة مناسب لخطة محفظتي')),
            CheckboxListTile(
                value: _check3,
                onChanged: (v) => setState(() => _check3 = v ?? false),
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: const Text('تحققتُ من السيولة والرسوم والأخبار')),
          ]));
}

class MarketTab extends StatelessWidget {
  const MarketTab({super.key, this.items, this.onRefresh});
  final List<Map<dynamic, dynamic>>? items;
  final VoidCallback? onRefresh;
  @override
  Widget build(BuildContext context) => Column(children: [
        _PageHeader(
            title: 'السوق',
            subtitle: 'نظرة سريعة على الأصول',
            trailing: IconButton(
                onPressed: onRefresh, icon: const Icon(Icons.refresh))),
        Expanded(
            child: items == null
                ? _LoadingPlaceholder(
                    label: 'يتم تحميل بيانات السوق عند ربط مصدر البيانات…',
                    onRetry: onRefresh)
                : items!.isEmpty
                    ? const _Blank(label: 'لا توجد بيانات سوق متاحة حاليًا.')
                    : RefreshIndicator(
                        onRefresh: () async => onRefresh?.call(),
                        child: ListView.builder(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            itemCount: items!.length,
                            itemBuilder: (context, i) =>
                                _MarketCard(item: items![i]))))
      ]);
}

class _MarketCard extends StatelessWidget {
  const _MarketCard({required this.item});
  final Map<dynamic, dynamic> item;
  @override
  Widget build(BuildContext context) {
    final change =
        _number(item['change24h'] ?? item['change'] ?? item['change_pct']) ?? 0;
    return Card(
        child: ListTile(
            leading: CircleAvatar(
                backgroundColor: _teal.withOpacity(.1),
                child: const Icon(Icons.currency_bitcoin, color: _teal)),
            title: Text(_text(item['symbol'] ?? item['name']),
                style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle:
                Text('حجم 24س: ${_text(item['volume'] ?? item['volume24h'])}'),
            trailing: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(_text(item['price'] ?? item['lastPrice']),
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  Text('${change > 0 ? '+' : ''}${change.toStringAsFixed(2)}%',
                      style: TextStyle(
                          color: change >= 0 ? _teal : Colors.red,
                          fontSize: 12))
                ])));
  }
}

class NewsTab extends StatelessWidget {
  const NewsTab({super.key, this.items, this.onRefresh});
  final List<Map<dynamic, dynamic>>? items;
  final VoidCallback? onRefresh;
  @override
  Widget build(BuildContext context) => Column(children: [
        _PageHeader(
            title: 'الأخبار',
            subtitle: 'تابع المستجدات المؤثرة على السوق',
            trailing: IconButton(
                onPressed: onRefresh, icon: const Icon(Icons.refresh))),
        Expanded(
            child: items == null
                ? _LoadingPlaceholder(
                    label: 'سيظهر موجز الأخبار بعد ربط مزود البيانات.',
                    onRetry: onRefresh)
                : items!.isEmpty
                    ? const _Blank(label: 'لا توجد أخبار لعرضها الآن.')
                    : RefreshIndicator(
                        onRefresh: () async => onRefresh?.call(),
                        child: ListView.builder(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            itemCount: items!.length,
                            itemBuilder: (context, i) {
                              final item = items![i];
                              return Card(
                                  child: ListTile(
                                      onTap: () async {
                                        final link = Uri.tryParse(
                                            _text(item['link'], ''));
                                        if (link != null &&
                                            (link.scheme == 'https' ||
                                                link.scheme == 'http')) {
                                          await launchUrl(link,
                                              mode: LaunchMode
                                                  .externalApplication);
                                        }
                                      },
                                      isThreeLine: true,
                                      leading: const CircleAvatar(
                                          child: Icon(Icons.article_outlined)),
                                      title: Text(
                                          _text(item['title'] ??
                                              item['headline']),
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w700)),
                                      subtitle: Text(
                                          '${_text(item['source'], 'مصدر غير محدد')}  •  ${_text(item['publishedAt'] ?? item['date'])}\n${_text(item['summary'] ?? item['description'], '')}',
                                          maxLines: 3,
                                          overflow: TextOverflow.ellipsis)));
                            })))
      ]);
}

class HistoryTab extends StatelessWidget {
  const HistoryTab({super.key, this.items, this.onOpen});
  final List<Map<dynamic, dynamic>>? items;
  final ValueChanged<Map<dynamic, dynamic>>? onOpen;
  @override
  Widget build(BuildContext context) => Column(children: [
        const _PageHeader(
            title: 'سجل التحليلات',
            subtitle: 'التحليلات المحفوظة للرجوع إليها'),
        Expanded(
            child: items == null
                ? const _Blank(label: 'سيظهر سجلّك هنا بعد حفظ التحليلات.')
                : items!.isEmpty
                    ? const _Blank(label: 'لم تحفظ أي تحليل بعد.')
                    : ListView.builder(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        itemCount: items!.length,
                        itemBuilder: (context, i) {
                          final item = items![i];
                          final signal = _text(
                              item['signal'] ?? item['recommendation'],
                              'تحليل محفوظ');
                          return Card(
                              child: ListTile(
                                  onTap: onOpen == null
                                      ? null
                                      : () => onOpen!(item),
                                  leading: const CircleAvatar(
                                      child: Icon(Icons.query_stats)),
                                  title: Text(
                                      '${_text(item['symbol'])}  •  $signal',
                                      style: const TextStyle(
                                          fontWeight: FontWeight.bold)),
                                  subtitle: Text(
                                      '${_text(item['timeframe'])}  •  ${_text(item['createdAt'] ?? item['date'])}'),
                                  trailing: const Icon(Icons.chevron_left)));
                        }))
      ]);
}

class SettingsTab extends StatefulWidget {
  const SettingsTab(
      {super.key, required this.isDark, this.onThemeChanged, this.onChanged});
  final bool isDark;
  final ValueChanged<bool>? onThemeChanged;
  final ValueChanged<Map<String, dynamic>>? onChanged;
  @override
  State<SettingsTab> createState() => _SettingsTabState();
}

class _SettingsTabState extends State<SettingsTab> {
  bool _alerts = true, _confirm = true;
  String _currency = 'USD';
  void _notify(String k, dynamic v) => widget.onChanged?.call({k: v});
  @override
  Widget build(BuildContext context) =>
      ListView(padding: const EdgeInsets.only(bottom: 24), children: [
        const _PageHeader(
            title: 'الإعدادات', subtitle: 'خصّص تجربة Spirex Analyzer'),
        Card(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Column(children: [
              SwitchListTile(
                  value: widget.isDark,
                  onChanged: widget.onThemeChanged,
                  secondary: const Icon(Icons.dark_mode_outlined),
                  title: const Text('المظهر الداكن'),
                  subtitle: const Text('تبديل بين المظهرين الفاتح والداكن')),
              const Divider(height: 0, indent: 60),
              SwitchListTile(
                  value: _alerts,
                  onChanged: (v) => setState(() {
                        _alerts = v;
                        _notify('alerts', v);
                      }),
                  secondary: const Icon(Icons.notifications_none),
                  title: const Text('تنبيهات السوق')),
              const Divider(height: 0, indent: 60),
              SwitchListTile(
                  value: _confirm,
                  onChanged: (v) => setState(() {
                        _confirm = v;
                        _notify('confirmRisk', v);
                      }),
                  secondary: const Icon(Icons.verified_user_outlined),
                  title: const Text('عرض تنبيه المخاطر')),
              const Divider(height: 0, indent: 60),
              ListTile(
                  leading: const Icon(Icons.payments_outlined),
                  title: const Text('عملة العرض'),
                  trailing: DropdownButton<String>(
                      value: _currency,
                      items: const [
                        DropdownMenuItem(value: 'USD', child: Text('USD')),
                        DropdownMenuItem(value: 'USDT', child: Text('USDT')),
                        DropdownMenuItem(value: 'EUR', child: Text('EUR'))
                      ],
                      onChanged: (v) => setState(() {
                            _currency = v ?? _currency;
                            _notify('currency', _currency);
                          })))
            ])),
        const Card(
            margin: EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Padding(
                padding: EdgeInsets.all(18),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('حول التطبيق',
                          style: TextStyle(fontWeight: FontWeight.bold)),
                      SizedBox(height: 8),
                      Text(
                          'Spirex Analyzer — أدوات لمتابعة السوق وتحليل البيانات. لا يقدم التطبيق استشارات مالية أو توصيات مضمونة.'),
                      SizedBox(height: 8),
                      Text(
                          'الأصول الرقمية عالية المخاطر؛ قد تخسر جزءًا من رأس المال أو كله.',
                          style: TextStyle(
                              color: Colors.orange,
                              fontWeight: FontWeight.w600))
                    ])))
      ]);
}

class _LoadingPlaceholder extends StatelessWidget {
  const _LoadingPlaceholder({required this.label, this.onRetry});
  final String label;
  final VoidCallback? onRetry;
  @override
  Widget build(BuildContext context) => Center(
      child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            Text(label, textAlign: TextAlign.center),
            if (onRetry != null)
              TextButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh),
                  label: const Text('إعادة المحاولة'))
          ])));
}

class _Blank extends StatelessWidget {
  const _Blank({required this.label});
  final String label;
  @override
  Widget build(BuildContext context) => Center(
      child: Padding(
          padding: const EdgeInsets.all(30),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.inbox_outlined,
                size: 42,
                color: Theme.of(context).colorScheme.onSurfaceVariant),
            const SizedBox(height: 12),
            Text(label,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium)
          ])));
}
