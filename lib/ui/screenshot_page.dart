import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../core/colors.dart';
import '../core/fonts.dart';
import '../core/analysis/diagnostics.dart';
import '../core/strings.dart';
import 'widgets.dart';

/// Screenshot analysis (NEW): pick a TradingView / MT5 chart screenshot, send it
/// to the AI with the chart instruction. If the backend rejects image content,
/// fall back to a text description field.
class ScreenshotPage extends StatefulWidget {
  const ScreenshotPage({
    super.key,
    required this.analyzeImage,
    required this.analyzeText,
  });

  /// Sends the image (bytes) and returns the parsed plan.
  final Future<Map<String, dynamic>> Function(Uint8List bytes) analyzeImage;

  /// Fallback: analyzes a written chart description.
  final Future<Map<String, dynamic>> Function(String description) analyzeText;

  @override
  State<ScreenshotPage> createState() => _ScreenshotPageState();
}

class _ScreenshotPageState extends State<ScreenshotPage> {
  Uint8List? _bytes;
  bool _running = false;
  bool _imageRejected = false;
  Map<String, dynamic>? _result;
  String? _error;
  final _description = TextEditingController();

  @override
  void dispose() {
    _description.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1400,
        imageQuality: 85,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      setState(() {
        _bytes = bytes;
        _result = null;
        _error = null;
        _imageRejected = false;
      });
    } catch (error) {
      if (mounted) setState(() => _error = 'تعذر فتح المعرض: $error');
    }
  }

  Future<void> _analyzeImage() async {
    final bytes = _bytes;
    if (bytes == null || _running) return;
    setState(() {
      _running = true;
      _error = null;
    });
    try {
      final result = await widget.analyzeImage(bytes);
      if (mounted) setState(() => _result = result);
    } on AnalysisException catch (error) {
      if (mounted) {
        setState(() {
          _error = error.userMessage;
          _imageRejected = error.code == AnalysisErrorCode.aiRequestFailed ||
              error.code == AnalysisErrorCode.aiSchemaInvalid;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'فشل الاتصال — أعد المحاولة');
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  Future<void> _analyzeText() async {
    if (_running) return;
    final description = _description.text.trim();
    if (description.isEmpty) {
      setState(() => _error = 'اكتب وصف الشارت');
      return;
    }
    setState(() {
      _running = true;
      _error = null;
    });
    try {
      final result = await widget.analyzeText(description);
      if (mounted) setState(() => _result = result);
    } catch (_) {
      if (mounted) setState(() => _error = 'فشل الاتصال — أعد المحاولة');
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.arrow_back, color: AppColors.textPrimary),
          ),
          title: ArabicText('تحليل صورة', fontSize: 18, weight: FontWeight.w700),
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            GestureDetector(
              onTap: _pick,
              child: Container(
                height: 220,
                decoration: BoxDecoration(
                  color: AppColors.bgCard,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: AppColors.borderGreen,
                    width: 1.5,
                  ),
                ),
                child: _bytes == null
                    ? Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.image_outlined,
                              size: 44, color: AppColors.greenSecondary),
                          const SizedBox(height: 12),
                          ArabicText(SpirexStrings.uploadChart,
                              fontSize: 14,
                              weight: FontWeight.w600,
                              textAlign: TextAlign.center),
                          const SizedBox(height: 6),
                          ArabicText(
                              'TradingView · MT5 · أي شارت',
                              fontSize: 11,
                              color: AppColors.textMuted),
                        ],
                      )
                    : ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: Image.memory(_bytes!, fit: BoxFit.contain),
                      ),
              ),
            ),
            const SizedBox(height: 12),
            if (_bytes != null)
              SizedBox(
                height: 48,
                child: FilledButton(
                  onPressed: _running ? null : _analyzeImage,
                  child: ArabicText(
                    _running ? SpirexStrings.analyzingMarket : 'تحليل الصورة',
                    fontSize: 16,
                    weight: FontWeight.w700,
                    color: AppColors.textOnGreen,
                  ),
                ),
              ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              ArabicText(_error!, fontSize: 12, color: AppColors.redPrimary),
            ],
            if (_imageRejected) ...[
              const SizedBox(height: 10),
              ArabicText('تعذر قراءة الصورة من الخادم — اكتب وصف الشارت بدلاً منها.',
                  fontSize: 12, color: AppColors.orange),
              const SizedBox(height: 8),
              TextField(
                controller: _description,
                maxLines: 4,
                style: const TextStyle(
                    fontFamily: AppFonts.cairoRegular,
                    fontSize: 13,
                    color: AppColors.textPrimary),
                decoration: InputDecoration(
                  hintText: SpirexStrings.describeChart,
                  filled: true,
                  fillColor: AppColors.bgSurface,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 44,
                child: OutlinedButton(
                  onPressed: _running ? null : _analyzeText,
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: AppColors.borderGreen),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  child: const Text('تحليل الوصف'),
                ),
              ),
            ],
            if (_result != null) ...[
              const SizedBox(height: 14),
              _ScreenshotResult(result: _result!),
            ],
            const SizedBox(height: 10),
            ArabicText(SpirexStrings.dataOnly,
                fontSize: 11, color: AppColors.textMuted),
          ],
        ),
      ),
    );
  }
}

class _ScreenshotResult extends StatelessWidget {
  const _ScreenshotResult({required this.result});

  final Map<String, dynamic> result;

  String _value(dynamic value) {
    if (value == null) return '—';
    final number = value is num ? value.toDouble() : double.tryParse('$value');
    if (number == null) return '$value';
    return formatNumber(number, decimals: number < 10 ? 4 : 2);
  }

  @override
  Widget build(BuildContext context) {
    final decision = result['decision']?.toString();
    final grade = result['grade']?.toString();
    return SpirexCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              DirectionBadge(decision: decision),
              const SizedBox(width: 8),
              GradeBadge(grade: grade),
              const Spacer(),
              ArabicText('قراءة الشارت',
                  fontSize: 12,
                  color: AppColors.textMuted,
                  weight: FontWeight.w600),
            ],
          ),
          const SizedBox(height: 12),
          if (decision == 'WAIT')
            ArabicText(result['waitReason']?.toString() ?? SpirexStrings.waitConditions,
                fontSize: 13, color: AppColors.goldPrimary)
          else ...[
            PlanRow(label: 'الدخول', value: _value(result['entry'])),
            PlanRow(
                label: 'الوقف',
                value: _value(result['stopLoss']),
                valueColor: AppColors.redPrimary),
            PlanRow(
                label: 'الهدف 1',
                value: _value(result['target1']),
                valueColor: AppColors.greenSecondary),
            PlanRow(
                label: 'الهدف 2',
                value: _value(result['target2']),
                valueColor: AppColors.greenSecondary),
            if ((result['riskReward']?.toString() ?? '').isNotEmpty)
              PlanRow(
                  label: 'R:R', value: result['riskReward'].toString()),
          ],
          if ((result['rationale']?.toString() ?? '').isNotEmpty) ...[
            const SizedBox(height: 10),
            ArabicText('المنطق',
                fontSize: 12,
                color: AppColors.textMuted,
                weight: FontWeight.w600),
            const SizedBox(height: 4),
            ArabicText(result['rationale'].toString(), fontSize: 13),
          ],
          if ((result['conclusion']?.toString() ?? '').isNotEmpty) ...[
            const SizedBox(height: 8),
            ArabicText(result['conclusion'].toString(),
                fontSize: 13, color: AppColors.greenSoft),
          ],
        ],
      ),
    );
  }
}
