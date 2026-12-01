import 'package:flutter/material.dart';

import '../models/food_product.dart';

/// A selectable unit/portion preset for logging a [FoodProduct].
class PortionPreset {
  final String id;
  final String label;
  final double gramsPerUnit;
  final IconData? icon;
  final bool isDirectUnit;
  final bool isProductServing;

  const PortionPreset({
    required this.id,
    required this.label,
    required this.gramsPerUnit,
    this.icon,
    this.isDirectUnit = false,
    this.isProductServing = false,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PortionPreset &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          label == other.label &&
          gramsPerUnit == other.gramsPerUnit &&
          isDirectUnit == other.isDirectUnit &&
          isProductServing == other.isProductServing;

  @override
  int get hashCode =>
      Object.hash(id, label, gramsPerUnit, isDirectUnit, isProductServing);
}

final RegExp _liquidNamePattern = RegExp(
  r'(?:^|[^\p{L}])('
  r'mlek[oa]|mleku|mlekiem|'
  r'nap[oó]j\p{L}*|'
  r'sok\p{L}*|'
  r'wod[ayę]|'
  r'kaw[ayę]|espresso|cappuccino|latte|americano|matcha|'
  r'herbat\p{L}*|'
  r'cola|coca[\s-]?cola|pepsi|sprite|fanta|tonik|oranżad\p{L}*|lemoniad\p{L}*|'
  r'izotonik\p{L}*|energetyk\p{L}*|red\s*bull|monster|oshee|'
  r'piw[oa]\p{L}*|radler\p{L}*|cydr\p{L}*|win[oa]\p{L}*|prosecco|szampan\p{L}*|'
  r'kefir\p{L}*|maślank\p{L}*|zsiadłe\s+mleko|ayran|'
  r'koktajl\p{L}*|shake\p{L}*|smoothie\p{L}*|'
  r'jogurt\s+pitn\p{L}*|pitny|'
  r'bulion\p{L}*|ros[oó][łl]\p{L}*|zup[ayę]\p{L}*|barszcz\p{L}*|żurek|chłodnik|'
  r'kompot\p{L}*|kakao\s+do\s+picia|napar\p{L}*'
  r')(?=$|[^\p{L}])',
  caseSensitive: false,
  unicode: true,
);

final RegExp _kitchenNamePattern = RegExp(
  r'(?:^|[^\p{L}])('
  r'olej\p{L}*|oliw\p{L}*|ocet|octu|octem|'
  r'sos\p{L}*|ketchup\p{L}*|majonez\p{L}*|musztard\p{L}*|chrzan\p{L}*|pesto|tabasco|sriracha|teriyaki|dressing\p{L}*|'
  r'przypraw\p{L}*|s[oó]l|soli|pieprz\p{L}*|cynamon\p{L}*|kurkum\p{L}*|papryk[ai]\s+w\s+proszku|czosnek\s+granulowany|oregano|bazyli\p{L}*|'
  r'mi[oó]d|miod\p{L}*|syrop\p{L}*|dżem\p{L}*|konfitur\p{L}*|powidł\p{L}*|marmolad\p{L}*|'
  r'masł[oa]\s+orzechow\p{L}*|pasta\s+orzechow\p{L}*|tahini|krem\s+orzechow\p{L}*|krem\s+czekoladow\p{L}*|nutella|'
  r'odżywk\p{L}*|białk[oa]\s+w\s+proszku|wpc|wpi|izolat\p{L}*|koncentrat\s+białk\p{L}*|kreatyn\p{L}*|kolagen\p{L}*|kakao|prosz\p{L}*|mąk[aię]|skrobi\p{L}*|cukier|cukru|erytrytol\p{L}*|ksylitol\p{L}*|'
  r'płatk\p{L}*\s+owsian\p{L}*|owsiank\p{L}*|otręb\p{L}*|siemi[eę]\s+lnian\p{L}*|chia|granola|musli'
  r')(?=$|[^\p{L}])',
  caseSensitive: false,
  unicode: true,
);

final RegExp _servingMlPattern = RegExp(
  r'(?:^|\d|\s)ml(?=$|[^\p{L}])',
  caseSensitive: false,
  unicode: true,
);

final RegExp _leadingSingleCountPattern = RegExp(
  r'^1(?:\s*[x×])?\s+(?=[A-Za-zÀ-žĄąĆćĘęŁłŃńÓóŚśŹźŻż])',
);

final RegExp _nestedSingleCountPattern = RegExp(
  r'\s*/\s*1(?:\s*[x×])?\s+(?=[A-Za-zÀ-žĄąĆćĘęŁłŃńÓóŚśŹźŻż])',
);

final RegExp _hasWeightOrVolumePattern = RegExp(
  r'\d+\s*(?:g|ml)\b',
  caseSensitive: false,
);

final RegExp _compactUnitPattern = RegExp(
  r'(\d+(?:[.,]\d+)?)(g|ml)(?=$|[^A-Za-zÀ-ž])',
  caseSensitive: false,
);

/// Returns true if [product] represents a beverage or liquid dish.
bool isBeverageOrLiquidProduct(FoodProduct product) {
  final name = product.name.trim();
  final servingName = product.servingName?.trim() ?? '';
  if (_liquidNamePattern.hasMatch(name)) {
    return true;
  }
  if (_servingMlPattern.hasMatch(servingName) &&
      !_kitchenNamePattern.hasMatch(name)) {
    return true;
  }
  return false;
}

/// Returns true if [product] is typically measured by spoons, scoops, or handfuls.
bool isKitchenMeasureProduct(FoodProduct product) {
  final name = product.name.trim();
  final servingName = product.servingName?.trim() ?? '';
  if (_kitchenNamePattern.hasMatch(name)) {
    return true;
  }
  if (RegExp(r'(?:łyżk|łyżeczk|miark)', caseSensitive: false)
      .hasMatch(servingName)) {
    return true;
  }
  return false;
}

bool _isNonGenericServingName(String? raw) {
  final trimmed = raw?.trim() ?? '';
  if (trimmed.isEmpty) return false;
  final compact = trimmed.toLowerCase().replaceAll(RegExp(r'\s+'), '');
  return compact != '100g' &&
      compact != '100ml' &&
      compact != 'g' &&
      compact != 'ml' &&
      compact != 'porcja';
}

String _formatWeightNumber(double value) {
  if ((value - value.roundToDouble()).abs() < 1e-6) {
    return value.round().toString();
  }
  return value.toStringAsFixed(1).replaceAll('.', ',');
}

/// Formats a product's defined serving name into a concise preset label.
String formatServingPresetLabel(
  FoodProduct product, {
  required bool isLiquid,
}) {
  final unit = isLiquid ? 'ml' : 'g';
  final formattedWeight = '${_formatWeightNumber(product.servingSizeGrams)} $unit';
  final rawName = product.servingName?.trim() ?? '';
  if (rawName.isEmpty) {
    return 'Porcja ($formattedWeight)';
  }

  var cleaned = rawName
      .replaceFirst(_leadingSingleCountPattern, '')
      .replaceAll(_nestedSingleCountPattern, ' / ')
      .replaceAllMapped(
        _compactUnitPattern,
        (match) => '${match.group(1)} ${match.group(2)!.toLowerCase()}',
      )
      .trim();

  if (cleaned.isNotEmpty) {
    final first = cleaned[0];
    if (first.toUpperCase() != first &&
        !cleaned.startsWith(RegExp(r'\d'))) {
      cleaned = '${first.toUpperCase()}${cleaned.substring(1)}';
    }
  }

  if (cleaned.isEmpty) {
    return 'Porcja ($formattedWeight)';
  }
  if (!_hasWeightOrVolumePattern.hasMatch(cleaned)) {
    return '$cleaned ($formattedWeight)';
  }
  return cleaned;
}

/// Builds deduplicated, product-aware portion presets for [product].
List<PortionPreset> buildPortionPresetsForProduct(FoodProduct product) {
  if (product.usesPortions) {
    return const [
      PortionPreset(
        id: 'portion',
        label: 'Porcja',
        gramsPerUnit: 100.0,
        icon: Icons.restaurant_outlined,
        isProductServing: true,
      ),
    ];
  }

  final isLiquid = isBeverageOrLiquidProduct(product);
  final isKitchen = isKitchenMeasureProduct(product);
  final presets = <PortionPreset>[];

  void addIfDistinct(PortionPreset candidate) {
    if (!candidate.gramsPerUnit.isFinite || candidate.gramsPerUnit <= 0) {
      return;
    }
    if (!candidate.isDirectUnit) {
      final duplicate = presets.any(
        (existing) =>
            !existing.isDirectUnit &&
            (existing.gramsPerUnit - candidate.gramsPerUnit).abs() <= 1.5,
      );
      if (duplicate) return;
    }
    presets.add(candidate);
  }

  final servingSize = product.servingSizeGrams;
  final hasCustomServingSize = servingSize.isFinite &&
      servingSize > 0 &&
      (servingSize - 100.0).abs() > 0.5;
  final hasNamedServing = _isNonGenericServingName(product.servingName);

  if (servingSize.isFinite &&
      servingSize > 0 &&
      (hasCustomServingSize || hasNamedServing)) {
    addIfDistinct(
      PortionPreset(
        id: 'product_serving',
        label: formatServingPresetLabel(product, isLiquid: isLiquid),
        gramsPerUnit: servingSize,
        icon: isLiquid
            ? Icons.local_drink_outlined
            : Icons.restaurant_outlined,
        isProductServing: true,
      ),
    );
  }

  if (isLiquid) {
    addIfDistinct(
      const PortionPreset(
        id: 'glass_250',
        label: 'Szklanka (250 ml)',
        gramsPerUnit: 250,
        icon: Icons.local_drink_outlined,
      ),
    );
    addIfDistinct(
      const PortionPreset(
        id: 'mug_300',
        label: 'Kubek (300 ml)',
        gramsPerUnit: 300,
        icon: Icons.coffee_outlined,
      ),
    );
    addIfDistinct(
      const PortionPreset(
        id: 'can_330',
        label: 'Puszka / mała butelka (330 ml)',
        gramsPerUnit: 330,
        icon: Icons.sports_bar_outlined,
      ),
    );
    addIfDistinct(
      const PortionPreset(
        id: 'bottle_500',
        label: 'Butelka (500 ml)',
        gramsPerUnit: 500,
        icon: Icons.water_drop_outlined,
      ),
    );
  } else if (isKitchen) {
    addIfDistinct(
      const PortionPreset(
        id: 'teaspoon_5',
        label: 'Łyżeczka (5 g)',
        gramsPerUnit: 5,
        icon: Icons.kitchen_outlined,
      ),
    );
    addIfDistinct(
      const PortionPreset(
        id: 'tablespoon_15',
        label: 'Łyżka (15 g)',
        gramsPerUnit: 15,
        icon: Icons.soup_kitchen_outlined,
      ),
    );
    addIfDistinct(
      const PortionPreset(
        id: 'scoop_30',
        label: 'Miarka / Garść (30 g)',
        gramsPerUnit: 30,
        icon: Icons.rice_bowl_outlined,
      ),
    );
  } else {
    addIfDistinct(
      const PortionPreset(
        id: 'handful_30',
        label: 'Garść (30 g)',
        gramsPerUnit: 30,
        icon: Icons.grain_outlined,
      ),
    );
    addIfDistinct(
      const PortionPreset(
        id: 'small_50',
        label: 'Mała porcja (50 g)',
        gramsPerUnit: 50,
        icon: Icons.pie_chart_outline,
      ),
    );
    addIfDistinct(
      const PortionPreset(
        id: 'standard_100',
        label: 'Standardowa porcja (100 g)',
        gramsPerUnit: 100,
        icon: Icons.restaurant_outlined,
      ),
    );
  }

  final directUnit = isLiquid
      ? const PortionPreset(
          id: 'ml',
          label: 'Mililitry (ml)',
          gramsPerUnit: 1.0,
          icon: Icons.straighten_outlined,
          isDirectUnit: true,
        )
      : const PortionPreset(
          id: 'g',
          label: 'Gramy (g)',
          gramsPerUnit: 1.0,
          icon: Icons.scale_outlined,
          isDirectUnit: true,
        );

  // Place the direct gram/ml option right after the primary default preset so
  // both the initial choice and the exact-unit fallback stay visible up front.
  final ordered = <PortionPreset>[];
  final hasPrimaryPreset =
      presets.isNotEmpty && (presets.first.isProductServing || isLiquid || isKitchen);
  if (hasPrimaryPreset) {
    ordered.add(presets.first);
    ordered.add(directUnit);
    ordered.addAll(presets.skip(1));
  } else {
    ordered.add(directUnit);
    ordered.addAll(presets);
  }

  return List.unmodifiable(ordered);
}

/// Checks if [grams] is a clean half-step or whole multiple of [gramsPerUnit].
double? cleanPresetMultiplier(
  double grams,
  double gramsPerUnit, {
  double maxMultiplier = 10.0,
}) {
  if (!grams.isFinite ||
      !gramsPerUnit.isFinite ||
      grams <= 0 ||
      gramsPerUnit <= 1.0) {
    return null;
  }
  final ratio = grams / gramsPerUnit;
  if (ratio < 0.5 - 1e-4 || ratio > maxMultiplier + 1e-4) {
    return null;
  }
  final snapped = (ratio * 2).round() / 2.0;
  if ((ratio - snapped).abs() < 1e-4 &&
      (snapped * gramsPerUnit - grams).abs() < 1e-4) {
    return snapped;
  }
  return null;
}

/// Resolves the initial [PortionPreset] and quantity for [AddPortionSheet].
({PortionPreset preset, double quantity}) resolveInitialPortionSelection(
  FoodProduct product,
  List<PortionPreset> presets, {
  double? initialGrams,
}) {
  if (product.usesPortions) {
    final portionPreset = presets.first;
    final quantity = (initialGrams != null && initialGrams > 0)
        ? initialGrams / portionPreset.gramsPerUnit
        : 1.0;
    return (preset: portionPreset, quantity: quantity);
  }

  final directPreset = presets.firstWhere(
    (preset) => preset.isDirectUnit,
    orElse: () => presets.last,
  );

  if (initialGrams == null || !initialGrams.isFinite || initialGrams <= 0) {
    final productServing =
        presets.where((preset) => preset.isProductServing).firstOrNull;
    if (productServing != null) {
      return (preset: productServing, quantity: 1.0);
    }
    if (isBeverageOrLiquidProduct(product) || isKitchenMeasureProduct(product)) {
      final firstCategoryPreset =
          presets.where((preset) => !preset.isDirectUnit).firstOrNull;
      if (firstCategoryPreset != null) {
        return (preset: firstCategoryPreset, quantity: 1.0);
      }
    }
    final fallbackSize =
        product.servingSizeGrams.isFinite && product.servingSizeGrams > 0
            ? product.servingSizeGrams
            : 100.0;
    return (preset: directPreset, quantity: fallbackSize);
  }

  const genericSolidIds = {'handful_30', 'small_50', 'standard_100'};

  for (final preset in presets.where((p) => p.isProductServing)) {
    final mult = cleanPresetMultiplier(initialGrams, preset.gramsPerUnit);
    if (mult != null) {
      return (preset: preset, quantity: mult);
    }
  }

  final categoryPresets = presets.where(
    (p) => !p.isDirectUnit && !p.isProductServing && !genericSolidIds.contains(p.id),
  );

  for (final preset in categoryPresets) {
    if ((initialGrams - preset.gramsPerUnit).abs() < 1e-4) {
      return (preset: preset, quantity: 1.0);
    }
  }

  for (final preset in categoryPresets) {
    final mult = cleanPresetMultiplier(
      initialGrams,
      preset.gramsPerUnit,
      maxMultiplier: 4.0,
    );
    if (mult != null) {
      return (preset: preset, quantity: mult);
    }
  }

  return (preset: directPreset, quantity: initialGrams);
}
