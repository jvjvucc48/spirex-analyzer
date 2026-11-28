import '../models.dart';

/// Derives Playbook statistics and the winning streak from saved history.
///
/// History items may carry a `playbook` name, a `decision` (BUY/SELL/WAIT) and
/// a `win` flag (true/false). A WAIT or a loss resets the streak.
class PlaybookService {
  PlaybookService._();

  static const knownPlaybooks = [
    'FVG fill',
    'Breakout retest',
    'Liquidity grab',
    'Order block bounce',
  ];

  static String? playbookOf(Map<String, dynamic> item) {
    final raw = item['playbook']?.toString() ?? '';
    if (raw.isEmpty) return null;
    final normalized = raw.replaceAll('**', '').trim();
    return normalized.contains('لا يوجد نمط') || normalized.contains('No pattern')
        ? null
        : normalized;
  }

  static List<PlaybookStat> computeStats(
      List<Map<String, dynamic>> history) {
    final names = <String>{...knownPlaybooks};
    for (final item in history) {
      final playbook = playbookOf(item);
      if (playbook != null && playbook.isNotEmpty) names.add(playbook);
    }

    final stats = <PlaybookStat>[];
    for (final name in names) {
      final matching = history
          .where((item) => playbookOf(item) == name)
          .toList(growable: false);
      final decided = matching.where((item) => item['win'] is bool).toList();
      final wins = decided.where((item) => item['win'] == true).length;
      final timesUsed = matching.length;
      final winRate = decided.isEmpty ? 0.0 : wins / decided.length * 100;
      var rrSum = 0.0;
      var rrCount = 0;
      for (final item in matching) {
        final rr = _parseRiskReward(item['riskReward']);
        if (rr != null) {
          rrSum += rr;
          rrCount++;
        }
      }
      stats.add(PlaybookStat(
        name: name,
        winRate: winRate,
        timesUsed: timesUsed,
        avgRiskReward: rrCount == 0 ? 0.0 : rrSum / rrCount,
      ));
    }
    stats.sort((a, b) {
      final byUses = b.timesUsed.compareTo(a.timesUsed);
      if (byUses != 0) return byUses;
      return b.winRate.compareTo(a.winRate);
    });
    return stats;
  }

  /// Counts consecutive winning calls from the newest item. Stops at the first
  /// WAIT, loss, or item without an outcome.
  static int computeStreak(List<Map<String, dynamic>> history) {
    var streak = 0;
    for (final item in history) {
      final direction =
          item['decision']?.toString().toUpperCase() ??
          item['signal']?.toString().toUpperCase() ??
          '';
      if (direction.contains('WAIT')) break;
      final win = item['win'];
      if (win == true) {
        streak++;
      } else if (win == false) {
        break;
      } else {
        // No recorded outcome yet: keep counting only if nothing after it.
        break;
      }
    }
    return streak;
  }

  /// Parses "1:2.5" / "2.5" style risk-reward into the reward side.
  static double? _parseRiskReward(Object? value) {
    if (value == null) return null;
    final text = value.toString().trim();
    final colon = text.split(':');
    if (colon.length == 2) {
      return double.tryParse(colon[1].trim());
    }
    return double.tryParse(text);
  }
}
