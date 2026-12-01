import 'food_product.dart';
import 'meal_type.dart';
import 'recipe_model.dart';

/// A single item on the user's grocery shopping list, either generated from
/// one or more recipes or added manually.
class ShoppingListItem {
  final String id;
  final String name;
  final String amount;
  final bool isChecked;
  final String? recipeTitle;

  const ShoppingListItem({
    required this.id,
    required this.name,
    required this.amount,
    this.isChecked = false,
    this.recipeTitle,
  });

  ShoppingListItem copyWith({
    String? id,
    String? name,
    String? amount,
    bool? isChecked,
    String? recipeTitle,
    bool clearRecipeTitle = false,
  }) {
    return ShoppingListItem(
      id: id ?? this.id,
      name: name ?? this.name,
      amount: amount ?? this.amount,
      isChecked: isChecked ?? this.isChecked,
      recipeTitle: clearRecipeTitle ? null : (recipeTitle ?? this.recipeTitle),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'amount': amount,
      'isChecked': isChecked,
      'recipeTitle': recipeTitle,
    };
  }

  factory ShoppingListItem.fromJson(Map<String, dynamic> json) {
    return ShoppingListItem(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      amount: json['amount']?.toString() ?? '',
      isChecked: json['isChecked'] == true,
      recipeTitle: json['recipeTitle']?.toString(),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ShoppingListItem &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          name == other.name &&
          amount == other.amount &&
          isChecked == other.isChecked &&
          recipeTitle == other.recipeTitle;

  @override
  int get hashCode => Object.hash(id, name, amount, isChecked, recipeTitle);
}

/// A planned recipe meal scheduled for a specific date and [MealType].
class PlannedMealEntry {
  final String id;
  final String dateKey;
  final MealType mealType;
  final String recipeId;
  final String recipeTitle;
  final int servingsCount;
  final int caloriesPerServing;
  final double proteinPerServing;
  final double carbsPerServing;
  final double fatPerServing;
  final List<RecipeIngredientItem> ingredients;

  const PlannedMealEntry({
    required this.id,
    required this.dateKey,
    required this.mealType,
    required this.recipeId,
    required this.recipeTitle,
    this.servingsCount = 1,
    required this.caloriesPerServing,
    required this.proteinPerServing,
    required this.carbsPerServing,
    required this.fatPerServing,
    this.ingredients = const [],
  });

  int get totalCalories => caloriesPerServing * servingsCount;
  double get totalProtein => proteinPerServing * servingsCount;
  double get totalCarbs => carbsPerServing * servingsCount;
  double get totalFat => fatPerServing * servingsCount;

  /// Builds a snapshot [FoodProduct] compatible with [DiaryNotifier.addEntry]
  /// where 100 g corresponds to 1 recipe serving.
  FoodProduct toFoodProductSnapshot() {
    return FoodProduct(
      id: 'recipe_$recipeId',
      name: '🍲 $recipeTitle (porcja)',
      brand: 'Planer posiłków',
      caloriesPer100g: caloriesPerServing.toDouble(),
      proteinPer100g: proteinPerServing,
      carbsPer100g: carbsPerServing,
      fatPer100g: fatPerServing,
      servingSizeGrams: 100.0,
      servingName: 'porcja',
      isCustom: true,
    );
  }

  PlannedMealEntry copyWith({
    String? id,
    String? dateKey,
    MealType? mealType,
    String? recipeId,
    String? recipeTitle,
    int? servingsCount,
    int? caloriesPerServing,
    double? proteinPerServing,
    double? carbsPerServing,
    double? fatPerServing,
    List<RecipeIngredientItem>? ingredients,
  }) {
    return PlannedMealEntry(
      id: id ?? this.id,
      dateKey: dateKey ?? this.dateKey,
      mealType: mealType ?? this.mealType,
      recipeId: recipeId ?? this.recipeId,
      recipeTitle: recipeTitle ?? this.recipeTitle,
      servingsCount: servingsCount ?? this.servingsCount,
      caloriesPerServing: caloriesPerServing ?? this.caloriesPerServing,
      proteinPerServing: proteinPerServing ?? this.proteinPerServing,
      carbsPerServing: carbsPerServing ?? this.carbsPerServing,
      fatPerServing: fatPerServing ?? this.fatPerServing,
      ingredients: ingredients ?? this.ingredients,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'dateKey': dateKey,
      'mealType': mealType.name,
      'recipeId': recipeId,
      'recipeTitle': recipeTitle,
      'servingsCount': servingsCount,
      'caloriesPerServing': caloriesPerServing,
      'proteinPerServing': proteinPerServing,
      'carbsPerServing': carbsPerServing,
      'fatPerServing': fatPerServing,
      'ingredients': ingredients.map((i) => i.toMap()).toList(),
    };
  }

  factory PlannedMealEntry.fromJson(Map<String, dynamic> json) {
    final mealTypeName = json['mealType']?.toString();
    final mealType = MealType.values.firstWhere(
      (e) => e.name == mealTypeName,
      orElse: () => MealType.lunch,
    );

    final rawIngredients = json['ingredients'];
    final parsedIngredients = <RecipeIngredientItem>[];
    if (rawIngredients is List) {
      for (final item in rawIngredients) {
        if (item is Map) {
          parsedIngredients.add(
            RecipeIngredientItem.fromMap(Map<String, dynamic>.from(item)),
          );
        }
      }
    }

    final rawServings = (json['servingsCount'] is num)
        ? (json['servingsCount'] as num).toInt()
        : 1;

    return PlannedMealEntry(
      id: json['id']?.toString() ?? '',
      dateKey: json['dateKey']?.toString() ?? '',
      mealType: mealType,
      recipeId: json['recipeId']?.toString() ?? '',
      recipeTitle: json['recipeTitle']?.toString() ?? '',
      servingsCount: rawServings < 1 ? 1 : rawServings,
      caloriesPerServing: (json['caloriesPerServing'] is num)
          ? (json['caloriesPerServing'] as num).toInt()
          : 0,
      proteinPerServing: (json['proteinPerServing'] is num)
          ? (json['proteinPerServing'] as num).toDouble()
          : 0.0,
      carbsPerServing: (json['carbsPerServing'] is num)
          ? (json['carbsPerServing'] as num).toDouble()
          : 0.0,
      fatPerServing: (json['fatPerServing'] is num)
          ? (json['fatPerServing'] as num).toDouble()
          : 0.0,
      ingredients: List.unmodifiable(parsedIngredients),
    );
  }
}
