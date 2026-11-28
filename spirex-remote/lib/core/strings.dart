/// Arabic UI strings and status phrases — extracted from the real Spirex app.
class SpirexStrings {
  SpirexStrings._();

  // App
  static const appName = 'Spirex';
  static const appNameFull = 'Spirex Analyzer';

  // Analysis flow
  static const analyzingMarket = 'جاري تحليل السوق';
  static const stageCollect = 'جمع البيانات…';
  static const stageCandles = 'تحليل الشموع…';
  static const stagePlan = 'بناء الخطة…';
  static const stageReport = 'تجهيز التقرير…';
  static const analyzeNow = 'تحليل الآن';
  static const fastReadsSubtitle = 'قراءات وتحليلات مجانية بلا حد داخل التطبيق · Gold, Forex, Indices, Crypto';
  static const tradeReady = 'الصفقة جاهزة';
  static const waitConditions = 'انتظر — الشروط غير مكتملة';
  static const gradeA = 'التصنيف A — إعداد قوي';
  static const gradeB = 'التصنيف B — إعداد متوسط';

  // Agent statuses
  static const agentWatching = 'تراقب الأسعار محلياً';
  static const agentExecuting = 'تم بلوغ الهدف الأول';
  static const agentRead = 'اكتملت المراقبة';
  static const agentSawCopy = 'الوكيل رأى نسخة';
  static const agentWillStop = 'الوكيل سيتوقف عن المراقبة';
  static const agentBusy = 'الوكيل مشغول الآن. حاول بعد لحظات.';
  static const agentWatchingIt = 'Price checks are local';
  static const agentReads = 'Watch completed';
  static const checkedEvery5 = 'كل 5 دقائق أثناء فتح التطبيق';

  // Screenshot
  static const uploadChart = 'ارفع صورة شارت من TradingView أو MT5';
  static const chartPrompt =
      'Analyze this chart screenshot. Identify the pattern, trend, key levels, and produce a trade plan in the same markdown format.';
  static const describeChart = 'اكتب وصف الشارت';

  // Disclaimers
  static const dataOnly = 'التحليل يعتمد فقط على البيانات المتاحة';
  static const fastReadsCats = 'القراءات السريعة: ذهب، فوركس، مؤشرات، كريبتو';
  static const notFinancialAdvice = 'هذه معلومات تعليمية وليست نصيحة مالية.';

  // Errors
  static const connectionFailed = 'فشل الاتصال — أعد المحاولة';
  static const noDataForSymbol = 'لا توجد بيانات لهذا الرمز';
  static const unsupportedSymbol = 'الرمز غير مدعوم';

  // Watch
  static const watchNow = 'راقب';
  static const watching = 'قيد المراقبة';
  static const watchHitEntry = 'وصل سعر الدخول';
  static const watchHitStop = 'ضُرب وقف الخسارة';
  static const watchHitTarget = 'تحقق الهدف';
  static const watchEntryContinues = 'ستستمر المراقبة ما دام التطبيق مفتوحاً';
  static const watchTarget1Continues = 'تحقق الهدف الأول؛ المراقبة مستمرة';
  static const watchCompleted = 'اكتملت المراقبة';

  // Modes / timeframes
  static const modeNormal = 'عادي';
  static const modePro = 'قوي';
  static const proEngineLabel = 'محرك التحليل الكامل — مجاني';
}
