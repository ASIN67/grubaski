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
