import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../core/colors.dart';
import '../core/strings.dart';
import 'widgets.dart';

/// Local-only chart preview. This free release deliberately does not upload or
/// pretend to interpret chart images without an on-device vision engine.
class ScreenshotPage extends StatefulWidget {
  const ScreenshotPage({super.key});

  @override
  State<ScreenshotPage> createState() => _ScreenshotPageState();
}

class _ScreenshotPageState extends State<ScreenshotPage> {
  Uint8List? _bytes;
  String? _error;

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
        _error = null;
      });
    } catch (error) {
      if (mounted) setState(() => _error = 'تعذر فتح المعرض: $error');
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: AppBar(
            leading: IconButton(
              onPressed: () => Navigator.of(context).maybePop(),
              icon: const Icon(Icons.arrow_back, color: AppColors.textPrimary),
            ),
            title: ArabicText('معاينة صورة الشارت',
                fontSize: 18, weight: FontWeight.w700),
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              GestureDetector(
                onTap: _pick,
                child: Container(
                  height: 240,
                  decoration: BoxDecoration(
                    color: AppColors.bgCard,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                        color: AppColors.borderGreen, width: 1.5),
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
                            const ArabicText('المعاينة تبقى على هاتفك',
                                fontSize: 11, color: AppColors.textMuted),
                          ],
                        )
                      : ClipRRect(
                          borderRadius: BorderRadius.circular(20),
                          child: Image.memory(_bytes!, fit: BoxFit.contain),
                        ),
                ),
              ),
              const SizedBox(height: 14),
              if (_error != null) ...[
                ArabicText(_error!,
                    fontSize: 12, color: AppColors.redPrimary),
                const SizedBox(height: 10),
              ],
              SpirexCard(
                padding: const EdgeInsets.all(16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.lock_outline,
                        color: AppColors.goldPrimary),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: ArabicText(
                        'لا يتوفر تحليل بصري محلي موثوق في هذا الإصدار المجاني. لا يتم رفع الصورة أو الوصف إلى أي خادم. لتحليل فني مجاني، ارجع إلى شاشة التحليل واختر رمز الأصل والإطار الزمني.',
                        fontSize: 13,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 46,
                child: OutlinedButton.icon(
                  onPressed: _pick,
                  icon: const Icon(Icons.photo_library_outlined),
                  label: const Text('اختيار صورة للمعاينة'),
                ),
              ),
            ],
          ),
        ),
      );
}
