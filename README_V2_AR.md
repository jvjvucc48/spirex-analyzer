# Spirex Analyzer 2.0

تحديث شامل لمشروع Flutter الأصلي، مع الحفاظ على واجهته العربية وإضافة محركات مستقلة للتحقق من البيانات والخطط والتحليل الهيكلي والمحاكاة.

## ما تم تنفيذه في هذا المصدر

- إصدار التطبيق `2.0.0+3` وإضافة إطار `15m`.
- فصل بيانات Binance Spot عن Binance USD-M Futures وإضافة اختيار Spot/Futures من الإعدادات.
- إضافة شموع XAU/USD من Yahoo Finance بدل تحليل الذهب من سعر لحظي فقط، مع تجميع 4h حسب حدود الفترات الزمنية. هذا مصدر مرجعي عام وليس تغذية مؤسسية مضمونة.
- إضافة فحص جودة الشموع (OHLC، الترتيب الزمني، التكرار، الفجوات الزمنية).
- تصحيح تهيئة EMA لتبدأ بمتوسط أول فترة SMA، وإضافة ADX وStochastic RSI وVWAP وVolume SMA.
- إضافة رصد BOS وFVG وEqual High/Low وLiquidity Sweep وتصنيف Regime تقريبي، وVolume Profile تقريبي موزع حسب Typical Price للشمعة وليس بيانات Tick-level. لا تمثل هذه النتائج إثباتًا لوجود أوامر مؤسسات.
- إضافة `TradeValidator` لرفض مستويات الدخول/الوقف/الأهداف غير المتسقة وحساب R:R مستقلًا عن النموذج.
- إضافة Backtesting وPaper Trading محافظين؛ عند لمس الوقف والهدف في الشمعة نفسها يُفترض تحقق الوقف أولًا. محرك Paper Trading الحالي يعمل داخل الذاكرة ولم يُربط بعد بواجهة إدارة مستمرة أو مزامنة قاعدة البيانات.
- تحسين أخطاء AI: تمييز HTTP، تقليم تفاصيل الاستجابة، وتحسين استخراج الردود والتحقق من الخطة قبل حفظها.
- إضافة Supabase Edge Function تدعم OpenAI-compatible وDeepSeek، مع مراجع اختياري مستقل.
- إضافة SQL schema للتخزين السحابي مع RLS.

## إعداد Supabase Edge Function

انشر الوظيفة:

```bash
supabase functions deploy spirex-ai
```

اضبط الأسرار على الخادم فقط:

```bash
supabase secrets set AI_API_KEY=YOUR_OPENAI_KEY
supabase secrets set AI_BASE_URL=https://api.openai.com/v1
supabase secrets set AI_MODEL=gpt-4o-mini
```

لتفعيل DeepSeek، أضف:

```bash
supabase secrets set DEEPSEEK_API_KEY=YOUR_DEEPSEEK_KEY
supabase secrets set DEEPSEEK_BASE_URL=https://api.deepseek.com/v1
```

اختر `deepseek-chat` أو `deepseek-reasoner` من إعدادات التطبيق. لا تضع أي مفتاح مزود في Flutter أو APK.

لإضافة نموذج مراجع مستقل اختياري:

```bash
supabase secrets set AI_REVIEWER_API_KEY=YOUR_REVIEWER_KEY
supabase secrets set AI_REVIEWER_BASE_URL=https://api.openai.com/v1
supabase secrets set AI_REVIEWER_MODEL=gpt-4o-mini
```

المراجع اختياري؛ لا يعتبر تصويت النماذج دليلًا على صحة الصفقة. التحقق الرياضي داخل التطبيق هو بوابة قبول منفصلة.

## قاعدة البيانات

```bash
supabase db push
```

ملف المخطط في `supabase/migrations/202611270001_spirex_v2.sql`. الجداول تتطلب مستخدمًا مسجلًا لأن سياسات RLS تربط السجلات بـ `auth.uid()`. سجل التطبيق المحلي الحالي ما زال يعمل عبر التخزين المحلي إلى أن يتم توصيل واجهات المزامنة والمصادقة.

## حدود مهمة معلنة

- ملفات Supabase الأصلية لم تكن ضمن الأرشيف المستلم؛ الوظيفة المضافة بديل جديد ولا يمكن ضمان تطابقها مع إعدادات المشروع البعيد قبل نشرها واختبارها.
- لا توجد بيانات اقتصادية/تقويم أخبار في هذه الحزمة؛ النظام لا يدعي فحص الأحداث القادمة.
- تم ربط Funding Rate وOpen Interest اللحظيين لعقود Binance Futures؛ لا توجد بعد سلسلة تاريخية لـ Open Interest أو بيانات Liquidations.
- رصد SMC الحالي heuristics مبنية على OHLC، وليس خوارزمية ICT معيارية أو دليلًا على تدفق أوامر مؤسسي.
- Backtest engine يستقبل إشارات استراتيجية مولدة مسبقًا؛ لم تتم إضافة مولد استراتيجية دخول تلقائي أو لوحة نتائج مرئية متكاملة، ولا يوجد إثبات للربحية.
- Yahoo Finance قد يقيّد أو يؤخر بيانات بعض الأدوات؛ لا تستخدمه كبديل مضمون لمزود مرخص.
- لا يوجد تنفيذ صفقات حقيقية. المحاكاة فقط.
- لا يوجد Fine-tuning تلقائي لأوزان النموذج؛ يجب جمع بيانات مصنفة كافية واختبارها خارج العينة قبل أي تدريب فعلي.
- لم يكتمل بعد كشف Order Blocks وCHoCH أو ربط تقويم اقتصادي حي؛ لا يطلب النظام من النموذج اختراعها.

## الاختبارات

تمت إضافة اختبارات لوظائف التحقق، جودة البيانات، Backtesting، Paper Trading، Volume Profile، وتصنيف Regime إلى `test/spirex_v2_engine_test.dart`، وتحديث اختبار EMA. شغّل:

```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```

بيئة العمل التي أُنشئت فيها هذه النسخة لا تحتوي على Flutter/Dart SDK؛ لذلك لم يتم الادعاء بأن التحليل الساكن أو بناء APK قد نجحا هنا. يجب تشغيل الأوامر أعلاه على جهاز التطوير بعد ضبط Supabase.
