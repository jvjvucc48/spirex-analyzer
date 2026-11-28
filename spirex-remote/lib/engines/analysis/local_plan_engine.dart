import 'dart:math' as math;

import '../../models.dart';
import '../multi_timeframe/mtf_engine.dart';

/// Deterministic on-device plan builder. It uses only market data already
/// fetched by the app; it does not call an LLM, a paid API, or a cloud function.
class LocalPlanEngine {
  const LocalPlanEngine();

  static const Set<String> _decisionFrames = {'1h', '4h', '1d'};

  Map<String, dynamic> analyze({
    required MarketSnapshot snapshot,
    required List<MtfFrame> frames,
    required String riskPreset,
    required bool proMode,
  }) {
    final price = snapshot.price;
    final atr = snapshot.atr;
    if (!price.isFinite || price <= 0) {
      return _wait('السعر الحالي غير صالح؛ لم يتم إنشاء خطة تداول.');
    }
    if (atr == null || !atr.isFinite || atr <= 0) {
      return _wait('مؤشر ATR غير متاح أو غير صالح؛ انتظر بيانات كافية.');
    }
    if (snapshot.candles.length < 30) {
      return _wait('عدد الشموع لا يكفي لتأكيد الإعداد محلياً.');
    }

    final decisionFrames = frames
        .where((frame) => _decisionFrames.contains(frame.timeframe))
        .toList(growable: false);
    final upVotes = decisionFrames.where((frame) => frame.trend == 'UP').length;
    final downVotes =
        decisionFrames.where((frame) => frame.trend == 'DOWN').length;
    final requiredVotes = proMode ? 3 : 2;

    final String direction;
    final int votes;
    if (upVotes >= requiredVotes && downVotes == 0) {
      direction = 'BUY';
      votes = upVotes;
    } else if (downVotes >= requiredVotes && upVotes == 0) {
      direction = 'SELL';
      votes = downVotes;
    } else {
      return _wait(proMode
          ? 'الأطر الزمنية الثلاثة لا تتفق على اتجاه واحد؛ لا توجد صفقة مؤكدة.'
          : 'اتجاهات 1h و4h و1d متباينة أو أقل من إطارين متوافقين.');
    }

    final rsi = snapshot.rsi;
    if (rsi == null || !rsi.isFinite) {
      return _wait('قيمة RSI غير متاحة؛ لا يمكن تأكيد الزخم.');
    }
    if ((direction == 'BUY' && rsi > 70) ||
        (direction == 'SELL' && rsi < 30)) {
      return _wait('RSI متطرف باتجاه الصفقة المقترحة؛ تجنب الدخول المتأخر.');
    }
    if ((direction == 'BUY' && snapshot.trend != 'UP') ||
        (direction == 'SELL' && snapshot.trend != 'DOWN')) {
      return _wait('اتجاه الإطار المحدد لا يؤكد توافق الأطر الزمنية.');
    }

    final histogram = snapshot.macd['histogram'];
    if (histogram == null || !histogram.isFinite) {
      return _wait('تأكيد MACD غير متاح؛ لم يتم إنشاء خطة.');
    }
    if ((direction == 'BUY' && histogram <= 0) ||
        (direction == 'SELL' && histogram >= 0)) {
      return _wait('زخم MACD لا يؤكد الاتجاه المقترح.');
    }

    final volumes = snapshot.candles
        .map((candle) => candle.volume)
        .where((volume) => volume.isFinite && volume >= 0)
        .toList(growable: false);
    final hasVolume = volumes.length >= 20 && volumes.last > 0;
    final volumeRequired = snapshot.symbol != 'GOLD' &&
        !snapshot.symbol.endsWith('=X') &&
        !snapshot.symbol.startsWith('^');
    if (volumeRequired && !hasVolume) {
      return _wait('بيانات الحجم الحديثة غير كافية لتأكيد الحركة.');
    }
    if (hasVolume) {
      final sample = volumes.length > 30
          ? volumes.sublist(volumes.length - 30)
          : List<double>.from(volumes);
      final sortedVolumes = List<double>.from(sample)..sort();
      final lowerQuantile =
          sortedVolumes[((sortedVolumes.length - 1) * 0.2).floor()];
      if (volumes.last < lowerQuantile) {
        return _wait('حجم آخر شمعة ضمن الربع الأدنى من العينة الحديثة.');
      }
    }

    final levels = snapshot.pivotLevels
        .where((level) => level.isFinite && level > 0)
        .toList(growable: false);
    final relevant = direction == 'BUY'
        ? levels.where((level) => level <= price).toList()
        : levels.where((level) => level >= price).toList();
    if (relevant.isEmpty) {
      return _wait(direction == 'BUY'
          ? 'لم يُعثر على مستوى دعم محلي أسفل السعر.'
          : 'لم يُعثر على مستوى مقاومة محلي أعلى السعر.');
    }
    final zone = direction == 'BUY'
        ? relevant.reduce(math.max)
        : relevant.reduce(math.min);
    final zoneDistance = (price - zone).abs();
    final maxZoneDistance = math.max(atr * 2, price * 0.01);
    if (zoneDistance > maxZoneDistance) {
      return _wait('السعر بعيد عن أقرب منطقة محورية بما يتجاوز حد المحرك المحلي.');
    }

    final entryBand = math.min(zone * 0.001, atr * 0.1);
    final entryLow = zone - entryBand;
    final entryHigh = zone + entryBand;
    final entry = (entryLow + entryHigh) / 2;
    final entryDistancePct = (entry - price).abs() / price * 100;
    final maxEntryDistancePct = (atr * 4 / price * 100).clamp(1.0, 3.0);
    if (entryDistancePct > maxEntryDistancePct) {
      return _wait('منطقة الدخول بعيدة عن السعر الحالي؛ انتظر اقتراب السعر.');
    }

    final riskDistance = math.max(atr * 1.5, entry * 0.005);
    final stopCapPct = riskPreset.trim().startsWith('0.5') ? 0.5 : 2.0;
    if (riskDistance / entry * 100 > stopCapPct + 1e-9) {
      return _wait('المسافة اللازمة لوقف الخسارة تتجاوز سقف المخاطرة المحدد.');
    }
    final stop = direction == 'BUY' ? entry - riskDistance : entry + riskDistance;
    final target1 = direction == 'BUY'
        ? entry + riskDistance * 2
        : entry - riskDistance * 2;
    final target2 = direction == 'BUY'
        ? entry + riskDistance * 3
        : entry - riskDistance * 3;
    if (stop <= 0 || target1 <= 0 || target2 <= 0) {
      return _wait('حساب مستويات الخطة غير صالح لهذا السعر.');
    }

    final trendFrames = decisionFrames
        .where((frame) => frame.trend == (direction == 'BUY' ? 'UP' : 'DOWN'))
        .map((frame) => frame.timeframe)
        .join('، ');
    final quickRead = direction == 'BUY'
        ? 'اتجاه صاعد متوافق عبر $trendFrames، مع دعم قريب وزخم غير متطرف.'
        : 'اتجاه هابط متوافق عبر $trendFrames، مع مقاومة قريبة وزخم غير متطرف.';
    final zoneName = direction == 'BUY' ? 'الدعم' : 'المقاومة';
    final invalidation = direction == 'BUY'
        ? 'إغلاق السعر أسفل منطقة الدعم ${_price(zone)}.'
        : 'إغلاق السعر أعلى منطقة المقاومة ${_price(zone)}.';
    final rationale = <String>[
      'توافق $votes من الأطر الزمنية المستخدمة: $trendFrames.',
      'RSI ${rsi.toStringAsFixed(1)} وMACD يؤيدان الاتجاه دون تطرف RSI.',
      hasVolume
          ? 'السعر قريب من $zoneName المحوري؛ الحجم قورن بعينة آخر 30 شمعة متاحة.'
          : 'السعر قريب من $zoneName المحوري؛ مصدر السوق لا يوفر حجماً موثوقاً، لذلك لم يدخل الحجم في الترشيح.',
      'لا يتوفر تقويم أحداث اقتصادية داخل التطبيق؛ تحقق من الأخبار يدوياً قبل أي قرار.',
    ];
    final playbook = direction == 'BUY' ? 'ارتداد من دعم' : 'رفض مقاومة';
    final grade = votes >= 3 ? 'A' : 'B';
    final confidence = votes >= 3 ? 'HIGH' : 'MEDIUM';
    final rrText = '1:2';
    return <String, dynamic>{
      'decision': direction,
      'grade': grade,
      'confidence': confidence,
      'quickRead': quickRead,
      'rationale': rationale.join('\n'),
      'playbook': playbook,
      'invalidation': invalidation,
      'conclusion': 'إعداد فني حتمي محسوب محلياً؛ ليس توصية مالية. تحقق من الأخبار والتنفيذ بنفسك.',
      'waitReason': null,
      'entryLow': entryLow,
      'entryHigh': entryHigh,
      'entry': entry,
      'stopLoss': stop,
      'target1': target1,
      'target2': target2,
      'riskReward': rrText,
      'rr': 2.0,
      'localEngine': true,
    };
  }

  Map<String, dynamic> unavailableImagePlan() => _wait(
        'لا يُرسل التطبيق الصور إلى نموذج سحابي مدفوع. لا يتوفر تحليل بصري آلي محلي؛ اختر رمزاً من شاشة التحليل للحصول على تحليل فني محلي مجاني.',
      );

  Map<String, dynamic> unavailableDescriptionPlan(String description) => _wait(
        description.trim().isEmpty
            ? 'أدخل رمز الأصل في شاشة التحليل لتشغيل المحرك المحلي.'
            : 'الوصف اليدوي لا يكفي لحساب خطة موثوقة محلياً. اختر رمز الأصل والإطار الزمني في شاشة التحليل؛ لم يتم إرسال النص إلى خدمة خارجية.',
      );

  Map<String, dynamic> _wait(String reason) => <String, dynamic>{
        'decision': 'WAIT',
        'grade': null,
        'confidence': 'LOW',
        'quickRead': 'لا توجد أدلة كافية لخطة محلية آمنة.',
        'rationale': <String>[
          reason,
          'المحرك المحلي لا يستخدم نماذج أو وظائف سحابية مدفوعة.',
        ].join('\n'),
        'playbook': null,
        'invalidation': null,
        'conclusion': 'انتظر بيانات أوضح؛ لا تعتبر هذه النتيجة نصيحة مالية.',
        'waitReason': reason,
        'entryLow': null,
        'entryHigh': null,
        'entry': null,
        'stopLoss': null,
        'target1': null,
        'target2': null,
        'riskReward': null,
        'rr': null,
        'localEngine': true,
      };

  String _price(double value) =>
      value.toStringAsFixed(value.abs() < 1 ? 5 : 2);
}
