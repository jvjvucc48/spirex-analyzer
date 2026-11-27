import '../models.dart';

class VolumeNode {
  const VolumeNode({required this.lower, required this.upper, required this.volume});
  final double lower, upper, volume;
  Map<String, double> toJson() => {'lower': lower, 'upper': upper, 'volume': volume};
}

class VolumeProfileResult {
  const VolumeProfileResult({required this.nodes, required this.pointOfControl,
    required this.valueAreaLow, required this.valueAreaHigh,
    required this.totalVolume});
  final List<VolumeNode> nodes;
  final double? pointOfControl, valueAreaLow, valueAreaHigh;
  final double totalVolume;

  Map<String, Object?> toJson() => {
    'method': 'candle_typical_price_approximation',
    'poc': pointOfControl, 'valueAreaLow': valueAreaLow,
    'valueAreaHigh': valueAreaHigh, 'totalVolume': totalVolume,
    'nodes': nodes.map((n) => n.toJson()).toList(),
  };
}

/// Approximate volume profile: each candle's entire volume is assigned to the
/// bin containing its typical price. It is not exchange tick-level volume-at-price.
class VolumeProfileService {
  const VolumeProfileService();

  VolumeProfileResult calculate(List<Candle> candles,
      {int bins = 24, double valueAreaFraction = 0.70}) {
    if (bins < 2 || bins > 200) throw ArgumentError.value(bins, 'bins');
    if (!valueAreaFraction.isFinite || valueAreaFraction <= 0 || valueAreaFraction > 1) {
      throw ArgumentError.value(valueAreaFraction, 'valueAreaFraction');
    }
    if (candles.isEmpty) {
      return const VolumeProfileResult(nodes: [], pointOfControl: null,
        valueAreaLow: null, valueAreaHigh: null, totalVolume: 0);
    }
    final minPrice = candles.map((c) => c.low).reduce((a, b) => a < b ? a : b);
    final maxPrice = candles.map((c) => c.high).reduce((a, b) => a > b ? a : b);
    if (!minPrice.isFinite || !maxPrice.isFinite || maxPrice <= minPrice) {
      return const VolumeProfileResult(nodes: [], pointOfControl: null,
        valueAreaLow: null, valueAreaHigh: null, totalVolume: 0);
    }
    final width = (maxPrice - minPrice) / bins;
    final volumes = List<double>.filled(bins, 0);
    for (final candle in candles) {
      if (!candle.volume.isFinite || candle.volume <= 0) continue;
      final typical = (candle.high + candle.low + candle.close) / 3;
      final index = (((typical - minPrice) / width).floor()).clamp(0, bins - 1).toInt();
      volumes[index] += candle.volume;
    }
    final nodes = List<VolumeNode>.generate(bins, (i) => VolumeNode(
      lower: minPrice + width * i,
      upper: i == bins - 1 ? maxPrice : minPrice + width * (i + 1),
      volume: volumes[i],
    ));
    final total = volumes.fold<double>(0, (a, b) => a + b);
    if (total <= 0) {
      return VolumeProfileResult(nodes: List.unmodifiable(nodes),
        pointOfControl: null, valueAreaLow: null, valueAreaHigh: null, totalVolume: 0);
    }
    final pocIndex = volumes.indexOf(volumes.reduce((a, b) => a > b ? a : b));
    final sortedIndices = List<int>.generate(bins, (i) => i)
      ..sort((a, b) => volumes[b].compareTo(volumes[a]));
    var accumulated = 0.0;
    var lowIndex = bins - 1, highIndex = 0;
    for (final index in sortedIndices) {
      accumulated += volumes[index];
      if (index < lowIndex) lowIndex = index;
      if (index > highIndex) highIndex = index;
      if (accumulated >= total * valueAreaFraction) break;
    }
    return VolumeProfileResult(nodes: List.unmodifiable(nodes),
      pointOfControl: (nodes[pocIndex].lower + nodes[pocIndex].upper) / 2,
      valueAreaLow: nodes[lowIndex].lower,
      valueAreaHigh: nodes[highIndex].upper,
      totalVolume: total);
  }
}
