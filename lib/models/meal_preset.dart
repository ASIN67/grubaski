import 'food_product.dart';
import 'meal_type.dart';

/// Serialization helpers for [FoodProduct] without altering [food_product.dart].
extension FoodProductMapCodec on FoodProduct {
  /// Serializes this product (including nested recipe ingredients) into a JSON-safe map.
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'barcode': barcode,
      'name': name,
      'brand': brand,
      'caloriesPer100g': caloriesPer100g,
      'proteinPer100g': proteinPer100g,
      'carbsPer100g': carbsPer100g,
      'fatPer100g': fatPer100g,
      'fiberPer100g': fiberPer100g,
      'servingSizeGrams': servingSizeGrams,
      'servingName': servingName,
      'isCustom': isCustom,
      'isFavorite': isFavorite,
      'isQuickAdd': isQuickAdd,
      'recipeIngredients': [
        for (final ingredient in recipeIngredients)
          {
            'product': ingredient.product.toMap(),
            'grams': ingredient.grams,
          },
      ],
    };
  }

  /// Reconstructs a [FoodProduct] from a map produced by [toMap].
  static FoodProduct fromMap(Map<String, dynamic> map) {
    final rawIngredients = map['recipeIngredients'];
    final ingredients = <RecipeIngredient>[];
    if (rawIngredients is List) {
      for (final item in rawIngredients) {
        if (item is Map) {
          final ingredientMap = Map<String, dynamic>.from(item);
          final rawProduct = ingredientMap['product'];
          if (rawProduct is Map) {
            ingredients.add(
              RecipeIngredient(
                product: fromMap(Map<String, dynamic>.from(rawProduct)),
                grams: (ingredientMap['grams'] as num?)?.toDouble() ?? 100.0,
              ),
            );
          }
        }
      }
    }

    return FoodProduct(
      id: map['id'] as String? ?? 'unknown',
      barcode: map['barcode'] as String?,
      name: map['name'] as String? ?? 'Produkt',
      brand: map['brand'] as String?,
      caloriesPer100g: (map['caloriesPer100g'] as num?)?.toDouble() ?? 0.0,
      proteinPer100g: (map['proteinPer100g'] as num?)?.toDouble() ?? 0.0,
      carbsPer100g: (map['carbsPer100g'] as num?)?.toDouble() ?? 0.0,
      fatPer100g: (map['fatPer100g'] as num?)?.toDouble() ?? 0.0,
      fiberPer100g: (map['fiberPer100g'] as num?)?.toDouble(),
      servingSizeGrams: (map['servingSizeGrams'] as num?)?.toDouble() ?? 100.0,
      servingName: map['servingName'] as String?,
      isCustom: map['isCustom'] as bool? ?? false,
      isFavorite: map['isFavorite'] as bool? ?? false,
      isQuickAdd: map['isQuickAdd'] as bool? ?? false,
      recipeIngredients: List.unmodifiable(ingredients),
    );
  }
}

/// A single product + portion weight inside a [SavedMealPreset].
class SavedPresetItem {
  final FoodProduct product;
  final double grams;

  const SavedPresetItem({
    required this.product,
    required this.grams,
  });

  double get calories => product.caloriesForGrams(grams);
  double get protein => product.proteinForGrams(grams);
  double get carbs => product.carbsForGrams(grams);
  double get fat => product.fatForGrams(grams);
  double get fiber => product.fiberForGrams(grams);

  Map<String, dynamic> toJson() {
    return {
      'product': product.toMap(),
      'grams': grams,
    };
  }

  factory SavedPresetItem.fromJson(Map<String, dynamic> json) {
    final rawProduct = json['product'];
    final productMap = rawProduct is Map
        ? Map<String, dynamic>.from(rawProduct)
        : <String, dynamic>{};
    return SavedPresetItem(
      product: FoodProductMapCodec.fromMap(productMap),
      grams: (json['grams'] as num?)?.toDouble() ?? 100.0,
    );
  }
}

/// A reusable custom meal preset ("Moje stałe posiłki") composed of saved items.
class SavedMealPreset {
  final String id;
  final String name;
  final MealType? preferredMealType;
  final List<SavedPresetItem> items;
  final DateTime createdAt;

  const SavedMealPreset({
    required this.id,
    required this.name,
    this.preferredMealType,
    required this.items,
    required this.createdAt,
  });

  double get totalCalories =>
      items.fold(0.0, (sum, item) => sum + item.calories);

  double get totalProtein =>
      items.fold(0.0, (sum, item) => sum + item.protein);

  double get totalCarbs => items.fold(0.0, (sum, item) => sum + item.carbs);

  double get totalFat => items.fold(0.0, (sum, item) => sum + item.fat);

  double get totalFiber => items.fold(0.0, (sum, item) => sum + item.fiber);

  SavedMealPreset copyWith({
    String? id,
    String? name,
    MealType? preferredMealType,
    bool clearPreferredMealType = false,
    List<SavedPresetItem>? items,
    DateTime? createdAt,
  }) {
    return SavedMealPreset(
      id: id ?? this.id,
      name: name ?? this.name,
      preferredMealType: clearPreferredMealType
          ? null
          : (preferredMealType ?? this.preferredMealType),
      items: items ?? this.items,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'preferredMealType': preferredMealType?.name,
      'items': [for (final item in items) item.toJson()],
      'createdAt': createdAt.toIso8601String(),
    };
  }

  factory SavedMealPreset.fromJson(Map<String, dynamic> json) {
    final mealTypeName = json['preferredMealType'] as String?;
    MealType? mealType;
    if (mealTypeName != null) {
      for (final value in MealType.values) {
        if (value.name == mealTypeName) {
          mealType = value;
          break;
        }
      }
    }

    final rawItems = json['items'];
    final items = <SavedPresetItem>[];
    if (rawItems is List) {
      for (final rawItem in rawItems) {
        if (rawItem is Map) {
          items.add(
            SavedPresetItem.fromJson(Map<String, dynamic>.from(rawItem)),
          );
        }
      }
    }

    final createdAtRaw = json['createdAt'] as String?;
    final createdAt = createdAtRaw != null
        ? (DateTime.tryParse(createdAtRaw) ?? DateTime.now())
        : DateTime.now();

    return SavedMealPreset(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? 'Mój zestaw',
      preferredMealType: mealType,
      items: List.unmodifiable(items),
      createdAt: createdAt,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SavedMealPreset &&
          runtimeType == other.runtimeType &&
          id == other.id;

  @override
  int get hashCode => id.hashCode;
}
