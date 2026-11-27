import 'package:flutter/material.dart';

import '../core/colors.dart';
import '../core/constants.dart';
import '../core/fonts.dart';
import 'widgets.dart';

/// Settings: language, theme, model, TTS, voice, risk preset, clearing and
/// about — everything the real app exposes.
class SettingsTab extends StatelessWidget {
  const SettingsTab({
    super.key,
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
    this.onClearHistory,
    this.onClearWatchlist,
  });

  final String themeMode; // dark | light | system
  final ValueChanged<String> onThemeModeChanged;
  final String language; // ar | en
  final ValueChanged<String> onLanguageChanged;
  final String model;
  final ValueChanged<String> onModelChanged;
  final String voice;
  final ValueChanged<String> onVoiceChanged;
  final bool ttsEnabled;
  final ValueChanged<bool> onTtsChanged;
  final String riskPreset; // 1% | 2% | 0.5%
  final ValueChanged<String> onRiskPresetChanged;
  final String marketType;
  final ValueChanged<String> onMarketTypeChanged;
  final VoidCallback? onClearHistory;
  final VoidCallback? onClearWatchlist;

  @override
  Widget build(BuildContext context) {
    final isArabic = language != 'en';
    return ListView(
      padding: const EdgeInsets.only(bottom: 24, top: 8),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
          child: ArabicText(isArabic ? 'الإعدادات' : 'Settings',
              fontSize: 24, weight: FontWeight.w700),
        ),
        _sectionCard(title: isArabic ? 'المظهر واللغة' : 'Appearance', children: [
          _settingRow(
            label: isArabic ? 'اللغة' : 'Language',
            child: _segmented(
              options: const ['العربية', 'English'],
              selected: isArabic ? 'العربية' : 'English',
              onSelected: (value) =>
                  onLanguageChanged(value == 'العربية' ? 'ar' : 'en'),
            ),
          ),
          _divider(),
          _settingRow(
            label: isArabic ? 'الثيم' : 'Theme',
            child: _segmented(
              options: const ['داكن', 'فاتح', 'النظام'],
              selected: switch (themeMode) {
                'light' => 'فاتح',
                'system' => 'النظام',
                _ => 'داكن',
              },
              onSelected: (value) => onThemeModeChanged(switch (value) {
                'فاتح' => 'light',
                'النظام' => 'system',
                _ => 'dark',
              }),
            ),
          ),
        ]),
        _sectionCard(title: isArabic ? 'المحرك' : 'Engine', children: [
          _settingRow(
            label: isArabic ? 'النموذج' : 'Model',
            child: DropdownButton<String>(
              value: supportedAiModels.contains(model)
                  ? model
                  : supportedAiModels.first,
              underline: const SizedBox.shrink(),
              style: const TextStyle(
                fontFamily: AppFonts.chakraSemiBold,
                fontSize: 13,
                color: AppColors.textPrimary,
              ),
              dropdownColor: AppColors.bgElevated,
              items: supportedAiModels
                  .map((item) => DropdownMenuItem(
                      value: item,
                      child: Text(item,
                          style: const TextStyle(
                              fontFamily: AppFonts.chakraSemiBold,
                              fontSize: 13,
                              color: AppColors.textPrimary))))
                  .toList(),
              onChanged: (value) {
                if (value != null) onModelChanged(value);
              },
            ),
          ),
          _divider(),
          _settingRow(
            label: isArabic ? 'سوق العملات الرقمية' : 'Crypto market',
            child: _segmented(
              options: const ['Spot', 'Futures'],
              selected: marketType == 'futures' ? 'Futures' : 'Spot',
              onSelected: (value) => onMarketTypeChanged(
                  value == 'Futures' ? 'futures' : 'spot'),
            ),
          ),
          _divider(),
          _settingRow(
            label: isArabic ? 'إدارة المخاطرة' : 'Risk preset',
            child: DropdownButton<String>(
              value: ['1%', '2%', '0.5%'].contains(riskPreset)
                  ? riskPreset
                  : '1%',
              underline: const SizedBox.shrink(),
              style: const TextStyle(
                fontFamily: AppFonts.chakraSemiBold,
                fontSize: 13,
                color: AppColors.textPrimary,
              ),
              dropdownColor: AppColors.bgElevated,
              items: const ['1%', '2%', '0.5%']
                  .map((item) => DropdownMenuItem(
                      value: item,
                      child: Text(
                        item == '0.5%' ? '0.5% (expert)' : item,
                        style: const TextStyle(
                            fontFamily: AppFonts.chakraSemiBold,
                            fontSize: 13,
                            color: AppColors.textPrimary),
                      )))
                  .toList(),
              onChanged: (value) {
                if (value != null) onRiskPresetChanged(value);
              },
            ),
          ),
        ]),
        _sectionCard(title: isArabic ? 'الصوت' : 'Voice', children: [
          SwitchListTile(
            value: ttsEnabled,
            onChanged: onTtsChanged,
            contentPadding: EdgeInsets.zero,
            secondary: const Icon(Icons.volume_up_outlined,
                color: AppColors.textSecondary),
            title: ArabicText(isArabic ? 'تشغيل الصوت' : 'TTS',
                fontSize: 14, weight: FontWeight.w600),
            activeColor: AppColors.greenPrimary,
          ),
          _divider(),
          _settingRow(
            label: isArabic ? 'الصوت' : 'Voice',
            child: DropdownButton<String>(
              value: supportedVoices.contains(voice)
                  ? voice
                  : supportedVoices.first,
              underline: const SizedBox.shrink(),
              style: const TextStyle(
                fontFamily: AppFonts.chakraSemiBold,
                fontSize: 13,
                color: AppColors.textPrimary,
              ),
              dropdownColor: AppColors.bgElevated,
              items: supportedVoices
                  .map((item) => DropdownMenuItem(
                      value: item,
                      child: Text(item,
                          style: const TextStyle(
                              fontFamily: AppFonts.chakraSemiBold,
                              fontSize: 13,
                              color: AppColors.textPrimary))))
                  .toList(),
              onChanged: (value) {
                if (value != null) onVoiceChanged(value);
              },
            ),
          ),
        ]),
        _sectionCard(title: isArabic ? 'البيانات' : 'Data', children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.delete_outline,
                color: AppColors.textSecondary),
            title: ArabicText(isArabic ? 'مسح السجل' : 'Clear history',
                fontSize: 14, weight: FontWeight.w600),
            trailing: const Icon(Icons.chevron_left,
                size: 18, color: AppColors.textMuted),
            onTap: onClearHistory,
          ),
          _divider(),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.visibility_off_outlined,
                color: AppColors.textSecondary),
            title: ArabicText(isArabic ? 'مسح قائمة المراقبة' : 'Clear watchlist',
                fontSize: 14, weight: FontWeight.w600),
            trailing: const Icon(Icons.chevron_left,
                size: 18, color: AppColors.textMuted),
            onTap: onClearWatchlist,
          ),
        ]),
        _sectionCard(title: isArabic ? 'حول التطبيق' : 'About', children: [
          Row(
            children: [
              const Icon(Icons.info_outline,
                  color: AppColors.goldPrimary, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: ArabicText(
                  'Spirex Analyzer — أدوات لمتابعة السوق وتحليل البيانات. علمي وتعليمي فقط، ليس نصيحة مالية.',
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              ArabicText(isArabic ? 'الإصدار' : 'Version',
                  fontSize: 12, color: AppColors.textMuted),
              const Spacer(),
              Text(
                appVersion,
                style: const TextStyle(
                  fontFamily: AppFonts.chakraSemiBold,
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ]),
      ],
    );
  }

  Widget _sectionCard({required String title, required List<Widget> children}) =>
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
        child: SpirexCard(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ArabicText(title,
                  fontSize: 13,
                  color: AppColors.greenSecondary,
                  weight: FontWeight.w600),
              const SizedBox(height: 6),
              ...children,
            ],
          ),
        ),
      );

  Widget _settingRow({required String label, required Widget child}) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            Expanded(
              child: ArabicText(label, fontSize: 14, weight: FontWeight.w600),
            ),
            child,
          ],
        ),
      );

  Widget _segmented({
    required List<String> options,
    required String selected,
    required ValueChanged<String> onSelected,
  }) =>
      Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: AppColors.bgSurface,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final option in options)
              GestureDetector(
                onTap: () => onSelected(option),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: option == selected
                        ? AppColors.greenPrimary
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: ArabicText(
                    option,
                    fontSize: 12,
                    weight: FontWeight.w600,
                    color: option == selected
                        ? AppColors.textOnGreen
                        : AppColors.textSecondary,
                  ),
                ),
              ),
          ],
        ),
      );

  Widget _divider() =>
      const Divider(height: 1, color: AppColors.borderSoft);
}
