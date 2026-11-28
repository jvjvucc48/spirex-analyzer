import 'package:flutter/material.dart';

/// Exact palette extracted from the real Spirex bundle.
/// Dark is the primary theme; light is secondary.
class AppColors {
  AppColors._();

  // backgrounds — layered (dark)
  static const bgRoot = Color(0xFF030F0A); // deepest
  static const bgBase = Color(0xFF071610); // main scaffold
  static const bgCard = Color(0xFF0A2318); // cards
  static const bgElevated = Color(0xFF0B1220); // modals, sheets
  static const bgSurface = Color(0xFF0F172A); // inputs, chips
  static const bgOverlay = Color(0xFF1C201A); // dividers-on-dark
  static const bgCardSoft = Color(0xFF0D1F16);

  // green — primary accent, "up / buy / success"
  static const greenPrimary = Color(0xFF00E692); // main CTA, BUY
  static const greenSecondary = Color(0xFF0ECB81); // charts, positive change
  static const greenBright = Color(0xFF3BFFB3); // neon highlights, pills
  static const greenSoft = Color(0xFF66F9A1); // subtle text
  static const greenDeep = Color(0xFF08A865); // pressed state
  static const greenGhost = Color(0x1A0ECB81); // 10% bg for green chips
  static const greenGhostSoft = Color(0x0D3BFFB3); // 5% bg

  // gold — secondary accent, premium marks, warnings
  static const goldPrimary = Color(0xFFC99A10);
  static const goldBright = Color(0xFFFFCC00);
  static const goldSoft = Color(0xFFFFFBEB);
  static const goldGhost = Color(0x73B8860B); // 45% border
  static const goldGhostLow = Color(0x29B8860B); // 16% bg

  // red — SELL / loss / errors
  static const redPrimary = Color(0xFFC8102E);
  static const redAlt = Color(0xFFCC142B);
  static const redDeep = Color(0xFFBC002D);
  static const redGhost = Color(0x4DDC2626); // 30%
  static const redGhostSoft = Color(0x2EDC2626); // 18%

  // orange — caution
  static const orange = Color(0xFFE07010);

  // text (dark)
  static const textPrimary = Color(0xFFFFFFFF);
  static const textSecondary = Color(0x9EFFFFFF); // 62%
  static const textMuted = Color(0x66FFFFFF); // 40%
  static const textDisabled = Color(0x26FFFFFF); // 15%
  static const textOnGreen = Color(0xFF030F0A); // black on neon green

  // borders
  static const border = Color(0x2EFFFFFF); // 18%
  static const borderSoft = Color(0x15FFFFFF); // 8%
  static const borderGold = Color(0x73B8860B);
  static const borderGreen = Color(0x4D0ECB81);

  // shadows
  static const shadowDeep = Color(0xE61C1C1C); // 90%
  static const shadowCard = Color(0x0D000000); // 5%

  // ---- light theme ----
  static const lightBgRoot = Color(0xFFF2F7EA);
  static const lightBgBase = Color(0xFFF2F7EA);
  static const lightBgCard = Color(0xFFFFFFFF);
  static const lightTextPrimary = Color(0xFF333333);
  static const lightTextSecondary = Color(0xFF666666);
  static const lightBorder = Color(0x14333333);
}
