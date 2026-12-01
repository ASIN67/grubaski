import 'package:intl/intl.dart';

const _quantityPattern = r'(?:\d+\s+\d+/\d+|\d+/\d+|\d+(?:[.,]\d+)?|pół|[¼½¾])';
const _metricUnits = r'mg|dag|kg|g|ml|cl|dl|l';

final _leadingMetric = RegExp(
  '^($_quantityPattern)\\s*($_metricUnits)(?:\\s*\\(([^()]*)\\))?\$',
  caseSensitive: false,
);
final _metricEquivalent = RegExp(
  '\\(($_quantityPattern)\\s*($_metricUnits)(?:\\s+([^()]+))?\\)\$',
  caseSensitive: false,
);
final _count = RegExp('^($_quantityPattern)\\s+(.+)\$', caseSensitive: false);
final _hasQuantity = RegExp(r'\d|pół|[¼½¾]', caseSensitive: false);
final _hasAlternativeCount = RegExp(
  r'(?:\d|pół|[¼½¾]|niecał).*(?:sztuk|szt\.|łyż|krom|szklan|opakow|kost|pęcz)',
  caseSensitive: false,
);

final _numberFormat = NumberFormat('0.###', 'pl_PL');

const _countUnits = [
  ['sztuka', 'sztuki', 'sztuk'],
  ['łyżeczka', 'łyżeczki', 'łyżeczek'],
  ['łyżka', 'łyżki', 'łyżek'],
  ['kromka', 'kromki', 'kromek'],
  ['szklanka', 'szklanki', 'szklanek'],
  ['kostka', 'kostki', 'kostek'],
  ['opakowanie', 'opakowania', 'opakowań'],
  ['pęczek', 'pęczki', 'pęczków'],
  ['ząbek', 'ząbki', 'ząbków'],
  ['plaster', 'plastry', 'plastrów'],
  ['garść', 'garści', 'garści'],
  ['miarka', 'miarki', 'miarek'],
  ['puszka', 'puszki', 'puszek'],
];

/// Returns the ingredient amount for the selected number of servings.
/// Free-form quantities use an explicit multiplier when they cannot be parsed.
String formatRecipeAmount(
  String amount, {
  required int recipeServings,
  required int selectedServings,
}) {
  if (recipeServings <= 0 ||
      selectedServings <= 0 ||
      recipeServings == selectedServings) {
    return amount;
  }

  final factor = selectedServings / recipeServings;
  final trimmed = amount.trim();
  if (!_hasQuantity.hasMatch(trimmed)) return amount;

  final leadingMetric = _leadingMetric.firstMatch(trimmed);
  final metric = leadingMetric ?? _metricEquivalent.firstMatch(trimmed);
  if (metric != null) {
    final scaled = (_parseQuantity(metric[1]!) ?? double.nan) * factor;
    if (scaled.isFinite) {
      final formatted = _numberFormat.format(scaled);
      final unit = metric[2]!;
      final qualifier = metric[3]?.trim() ?? '';
      if (qualifier.isEmpty ||
          (leadingMetric != null && _hasAlternativeCount.hasMatch(qualifier))) {
        return '$formatted $unit';
      }
      return leadingMetric == null
          ? '$formatted $unit $qualifier'
          : '$formatted $unit ($qualifier)';
    }
  }

  final count = _count.firstMatch(trimmed);
  if (count != null) {
    final scaled = (_parseQuantity(count[1]!) ?? double.nan) * factor;
    if (scaled.isFinite) {
      final formatted = _numberFormat.format(scaled);
      final unit = count[2]!.toLowerCase();
      if (unit == 'szt.' || unit == 'szt') return '$formatted szt.';
      for (final forms in _countUnits) {
        if (forms.contains(unit)) {
          return '$formatted ${_pluralUnit(forms, scaled)}';
        }
      }
    }
  }

  return '${_numberFormat.format(factor)} × ($trimmed)';
}

double? _parseQuantity(String value) {
  switch (value.toLowerCase()) {
    case 'pół':
    case '½':
      return 0.5;
    case '¼':
      return 0.25;
    case '¾':
      return 0.75;
  }

  if (!value.contains('/')) return double.tryParse(value.replaceAll(',', '.'));

  final parts = value.split(RegExp(r'[\s/]+')).map(double.parse).toList();
  if (parts.last == 0 || parts.any((part) => !part.isFinite)) return null;
  final whole = parts.length == 3 ? parts.first : 0;
  return whole + parts[parts.length - 2] / parts.last;
}

String _pluralUnit(List<String> forms, double quantity) {
  if (quantity == 1) return forms[0];
  final whole = quantity.truncate();
  if (quantity != whole) return forms[1];

  final last = whole % 10;
  final lastTwo = whole % 100;
  return last >= 2 && last <= 4 && (lastTwo < 12 || lastTwo > 14)
      ? forms[1]
      : forms[2];
}

/// Returns proper Polish singular/plural label for a serving count.
String formatServingsLabel(int servings) {
  return _pluralUnit(['porcja', 'porcje', 'porcji'], servings.toDouble());
}

/// Returns proper Polish genitive label ("dla 1 porcji", "dla 2 porcji").
String formatServingsGenitive(int servings) {
  return servings == 1 ? '1 porcji' : '$servings porcji';
}

/// Combines two ingredient amounts into a single clean string when compatible
/// (e.g. `'150 g'` + `'200g'` -> `'350 g'`, `'1 kg'` + `'500 g'` -> `'1,5 kg'`,
/// `'2 sztuki'` + `'1 sztuka'` -> `'3 sztuki'`).
String combineRecipeAmounts(String first, String second) {
  final a = first.trim();
  final b = second.trim();
  if (a.isEmpty) return b;
  if (b.isEmpty) return a;
  if (a.toLowerCase() == b.toLowerCase() && !_hasQuantity.hasMatch(a)) {
    return a;
  }

  final parsedA = _parseStructuredAmount(a);
  final parsedB = _parseStructuredAmount(b);

  if (parsedA != null && parsedB != null) {
    if (parsedA.dimension != null &&
        parsedA.dimension == parsedB.dimension) {
      final totalBase = parsedA.baseValue + parsedB.baseValue;
      return _formatBaseMetric(totalBase, parsedA.dimension!);
    }
    if (parsedA.countGroupIndex != null &&
        parsedA.countGroupIndex == parsedB.countGroupIndex) {
      final totalCount = parsedA.baseValue + parsedB.baseValue;
      final forms = _countUnits[parsedA.countGroupIndex!];
      return '${_numberFormat.format(totalCount)} ${_pluralUnit(forms, totalCount)}';
    }
    if (parsedA.isSzt && parsedB.isSzt) {
      final totalCount = parsedA.baseValue + parsedB.baseValue;
      return '${_numberFormat.format(totalCount)} szt.';
    }
  }

  final existingParts = a.split(' + ').map((part) => part.trim()).toList();
  if (!existingParts.contains(b)) {
    return '$a + $b';
  }
  return a;
}

class _ParsedAmount {
  final double baseValue;
  final String? dimension; // 'mass' (g) or 'volume' (ml)
  final int? countGroupIndex;
  final bool isSzt;

  const _ParsedAmount({
    required this.baseValue,
    this.dimension,
    this.countGroupIndex,
    this.isSzt = false,
  });
}

_ParsedAmount? _parseStructuredAmount(String trimmed) {
  final metric =
      _leadingMetric.firstMatch(trimmed) ?? _metricEquivalent.firstMatch(trimmed);
  if (metric != null) {
    final qty = _parseQuantity(metric[1]!);
    if (qty != null && qty.isFinite) {
      final unit = metric[2]!.toLowerCase();
      switch (unit) {
        case 'mg':
          return _ParsedAmount(baseValue: qty / 1000.0, dimension: 'mass');
        case 'g':
          return _ParsedAmount(baseValue: qty, dimension: 'mass');
        case 'dag':
          return _ParsedAmount(baseValue: qty * 10.0, dimension: 'mass');
        case 'kg':
          return _ParsedAmount(baseValue: qty * 1000.0, dimension: 'mass');
        case 'ml':
          return _ParsedAmount(baseValue: qty, dimension: 'volume');
        case 'cl':
          return _ParsedAmount(baseValue: qty * 10.0, dimension: 'volume');
        case 'dl':
          return _ParsedAmount(baseValue: qty * 100.0, dimension: 'volume');
        case 'l':
          return _ParsedAmount(baseValue: qty * 1000.0, dimension: 'volume');
      }
    }
  }

  final count = _count.firstMatch(trimmed);
  if (count != null) {
    final qty = _parseQuantity(count[1]!);
    if (qty != null && qty.isFinite) {
      final unit = count[2]!.trim().toLowerCase();
      if (unit == 'szt.' || unit == 'szt') {
        return _ParsedAmount(baseValue: qty, isSzt: true);
      }
      for (var i = 0; i < _countUnits.length; i++) {
        if (_countUnits[i].contains(unit)) {
          return _ParsedAmount(baseValue: qty, countGroupIndex: i);
        }
      }
    }
  }

  return null;
}

String _formatBaseMetric(double baseValue, String dimension) {
  if (dimension == 'mass') {
    if (baseValue >= 1000) {
      return '${_numberFormat.format(baseValue / 1000.0)} kg';
    }
    return '${_numberFormat.format(baseValue)} g';
  }
  if (baseValue >= 1000) {
    return '${_numberFormat.format(baseValue / 1000.0)} l';
  }
  return '${_numberFormat.format(baseValue)} ml';
}
