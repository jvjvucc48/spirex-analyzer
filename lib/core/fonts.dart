/// Font families shipped with the app (assets/fonts/).
///
/// Rule: ALL Arabic text uses Cairo (Regular for body, SemiBold for labels,
/// Bold for headings, ExtraBold/Black for hero numbers with Arabic).
/// ALL numbers, prices, percentages, timestamps, and English text use
/// ChakraPetch. Prices always in ChakraPetch-Bold.
class AppFonts {
  AppFonts._();

  static const cairoRegular = 'Cairo-Regular';
  static const cairoSemiBold = 'Cairo-SemiBold';
  static const cairoBold = 'Cairo-Bold';
  static const cairoExtraBold = 'Cairo-ExtraBold';
  static const cairoBlack = 'Cairo-Black';
  static const chakraMedium = 'ChakraPetch-Medium';
  static const chakraSemiBold = 'ChakraPetch-SemiBold';
  static const chakraBold = 'ChakraPetch-Bold';
}
