import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Gadidost's own truck illustrations, one per truck category.
///
/// Drawn by `tool/gen_truck_svgs.py`; edit that script and re-run it rather
/// than editing the SVG files by hand.
class TruckArt extends StatelessWidget {
  const TruckArt({
    super.key,
    required this.category,
    this.width,
    this.height,
    this.fit = BoxFit.contain,
    this.alignment = Alignment.center,
  });

  /// A truck category (`tata_ace`, `14ft`, `part`, …) or a display label
  /// ("14ft Truck", "Tata Ace"). Unknown values get a generic truck.
  final String category;
  final double? width;
  final double? height;
  final BoxFit fit;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    return SvgPicture.asset(
      truckArtAsset(category),
      width: width,
      height: height,
      fit: fit,
      alignment: alignment,
      excludeFromSemantics: true,
    );
  }
}

const _artKeys = {
  '3_wheeler',
  'tata_ace',
  'pickup_8ft',
  'pickup_10ft',
  '14ft',
  '17ft',
  '19ft',
  '22ft',
  '32ft_sxl',
  '32ft_mxl',
  'part',
};

/// Art key (file name without `.svg`) for a category or label.
String truckArtKey(String category) {
  var key = category.trim().toLowerCase().replaceAll(RegExp(r'[\s-]+'), '_');
  if (_artKeys.contains(key)) return key;

  if (key.contains('wheeler')) return '3_wheeler';
  if (key.contains('ace')) return 'tata_ace';
  if (key.contains('pool') || key.startsWith('part')) return 'part';
  final feet = RegExp(r'(\d+)_?ft').firstMatch(key)?.group(1);
  if (key.contains('pickup')) {
    return feet == '10' ? 'pickup_10ft' : 'pickup_8ft';
  }
  if (feet != null) {
    if (feet == '32') return key.contains('sxl') ? '32ft_sxl' : '32ft_mxl';
    final candidate = '${feet}ft';
    if (_artKeys.contains(candidate)) return candidate;
    final n = int.tryParse(feet) ?? 0;
    if (n <= 9) return 'pickup_8ft';
    if (n <= 12) return 'pickup_10ft';
    if (n <= 15) return '14ft';
    if (n <= 18) return '17ft';
    if (n <= 20) return '19ft';
    if (n <= 26) return '22ft';
    return '32ft_mxl';
  }
  switch (key) {
    case 'small':
    case 'small_truck':
      return 'tata_ace';
    case 'medium':
    case 'medium_truck':
      return '14ft';
    case 'large':
    case 'big':
    case 'big_truck':
      return '22ft';
  }
  return '14ft';
}

String truckArtAsset(String category) =>
    'packages/gadidost_core/assets/trucks/svg/${truckArtKey(category)}.svg';
