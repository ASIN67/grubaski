import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:uuid/uuid.dart';
import '../models/meal_type.dart';
import '../models/planning_models.dart';
import '../models/recipe_model.dart';
import '../services/hive_service.dart';
import '../utils/date_formatter.dart';
import '../utils/recipe_amount_formatter.dart';
import 'diary_provider.dart';

const String shoppingListStorageKey = 'shopping_list_v1';
const String mealPlanStorageKey = 'meal_plan_v1';

Box<dynamic>? _resolveSettingsBox(Box<dynamic>? injected) {
  if (injected != null) return injected;
  if (Hive.isBoxOpen(HiveService.settingsBoxName)) {
    return HiveService.instance.settingsBox;
  }
  return null;
}

/// Manages persistent grocery shopping list items stored in [HiveService.settingsBox].
class ShoppingListNotifier extends StateNotifier<List<ShoppingListItem>> {
  final Box<dynamic>? _injectedBox;
  final Uuid _uuid;

  ShoppingListNotifier({
    Box<dynamic>? settingsBox,
    Uuid? uuid,
  })  : _injectedBox = settingsBox,
        _uuid = uuid ?? const Uuid(),
        super(const []) {
    _load();
  }

  Box<dynamic>? get _box => _resolveSettingsBox(_injectedBox);

  void _load() {
    final box = _box;
    if (box == null) return;
    try {
      final raw = box.get(shoppingListStorageKey);
      if (raw is String && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          state = decoded
              .whereType<Map>()
              .map(
                (m) => ShoppingListItem.fromJson(Map<String, dynamic>.from(m)),
              )
              .toList(growable: false);
        }
      }
    } catch (e) {
      debugPrint('ShoppingListNotifier: Failed to load state ($e)');
    }
  }

  Future<void> _persist() async {
    final box = _box;
    if (box == null) return;
    try {
      final encoded = jsonEncode(state.map((item) => item.toJson()).toList());
      await box.put(shoppingListStorageKey, encoded);
      await box.put(
        'user_app_state_updated_at',
        DateTime.now().toUtc().toIso8601String(),
      );
    } catch (e) {
      debugPrint('ShoppingListNotifier: Failed to persist state ($e)');
    }
  }

  static String _normalizeName(String name) =>
      name.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

  static String? _mergeRecipeTitles(String? existing, String? added) {
    final cleanAdded = added?.trim();
    if (cleanAdded == null || cleanAdded.isEmpty) return existing;
    final cleanExisting = existing?.trim();
    if (cleanExisting == null || cleanExisting.isEmpty) return cleanAdded;

    final existingTitles =
        cleanExisting.split(',').map((t) => t.trim()).where((t) => t.isNotEmpty).toList();
    if (!existingTitles.any((t) => t.toLowerCase() == cleanAdded.toLowerCase())) {
      existingTitles.add(cleanAdded);
    }
    return existingTitles.join(', ');
  }

  List<ShoppingListItem> _upsertItems(
    List<ShoppingListItem> current,
    List<({String name, String amount, String? recipeTitle})> incoming,
  ) {
    final updated = List<ShoppingListItem>.from(current);
    final indexByKey = <String, int>{};
    for (var i = 0; i < updated.length; i++) {
      indexByKey[_normalizeName(updated[i].name)] = i;
    }

    for (final item in incoming) {
      final cleanName = item.name.trim();
      if (cleanName.isEmpty) continue;
      final cleanAmount = item.amount.trim();
      final key = _normalizeName(cleanName);
      final existingIdx = indexByKey[key];

      if (existingIdx != null) {
        final existing = updated[existingIdx];
        updated[existingIdx] = existing.copyWith(
          amount: combineRecipeAmounts(existing.amount, cleanAmount),
          isChecked: false,
          recipeTitle: _mergeRecipeTitles(existing.recipeTitle, item.recipeTitle),
        );
      } else {
        final created = ShoppingListItem(
          id: _uuid.v4(),
          name: cleanName,
          amount: cleanAmount,
          isChecked: false,
          recipeTitle: item.recipeTitle?.trim().isNotEmpty == true
              ? item.recipeTitle!.trim()
              : null,
        );
        indexByKey[key] = updated.length;
        updated.add(created);
      }
    }

    return List.unmodifiable(updated);
  }

  Future<void> addFromRecipe(
    CommunityRecipe recipe, {
    int servingsMultiplier = 1,
  }) async {
    final targetServings = servingsMultiplier < 1 ? 1 : servingsMultiplier;
    final incoming = recipe.ingredients.map((ing) {
      final scaledAmount = formatRecipeAmount(
        ing.amount,
        recipeServings: recipe.servings,
        selectedServings: targetServings,
      );
      return (
        name: ing.name,
        amount: scaledAmount,
        recipeTitle: recipe.title,
      );
    }).toList();

    state = _upsertItems(state, incoming);
    await _persist();
  }

  Future<void> addFromPlannedMeals(List<PlannedMealEntry> meals) async {
    final incoming = <({String name, String amount, String? recipeTitle})>[];
    for (final meal in meals) {
      for (final ing in meal.ingredients) {
        incoming.add((
          name: ing.name,
          amount: ing.amount,
          recipeTitle: meal.recipeTitle,
        ));
      }
    }
    if (incoming.isEmpty) return;
    state = _upsertItems(state, incoming);
    await _persist();
  }

  Future<void> addManualItem(String name, String amount) async {
    final cleanName = name.trim();
    if (cleanName.isEmpty) return;
    state = _upsertItems(state, [
      (name: cleanName, amount: amount.trim(), recipeTitle: null),
    ]);
    await _persist();
  }

  Future<void> toggleItem(String id) async {
    state = List.unmodifiable([
      for (final item in state)
        if (item.id == id)
          item.copyWith(isChecked: !item.isChecked)
        else
          item,
    ]);
    await _persist();
  }

  Future<void> removeItem(String id) async {
    state = List.unmodifiable(state.where((item) => item.id != id));
    await _persist();
  }

  Future<void> clearChecked() async {
    state = List.unmodifiable(state.where((item) => !item.isChecked));
    await _persist();
  }

  Future<void> clearAll() async {
    state = const [];
    await _persist();
  }
}

/// Manages persistent multi-day meal prep plans stored in [HiveService.settingsBox].
class MealPlanNotifier extends StateNotifier<List<PlannedMealEntry>> {
  final Ref _ref;
  final Box<dynamic>? _injectedBox;
  final Uuid _uuid;

  MealPlanNotifier(
    this._ref, {
    Box<dynamic>? settingsBox,
    Uuid? uuid,
  })  : _injectedBox = settingsBox,
        _uuid = uuid ?? const Uuid(),
        super(const []) {
    _load();
  }

  Box<dynamic>? get _box => _resolveSettingsBox(_injectedBox);

  void _load() {
    final box = _box;
    if (box == null) return;
    try {
      final raw = box.get(mealPlanStorageKey);
      if (raw is String && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          state = decoded
              .whereType<Map>()
              .map(
                (m) => PlannedMealEntry.fromJson(Map<String, dynamic>.from(m)),
              )
              .toList(growable: false);
        }
      }
    } catch (e) {
      debugPrint('MealPlanNotifier: Failed to load state ($e)');
    }
  }

  Future<void> _persist() async {
    final box = _box;
    if (box == null) return;
    try {
      final encoded = jsonEncode(state.map((entry) => entry.toJson()).toList());
      await box.put(mealPlanStorageKey, encoded);
      await box.put(
        'user_app_state_updated_at',
        DateTime.now().toUtc().toIso8601String(),
      );
    } catch (e) {
      debugPrint('MealPlanNotifier: Failed to persist state ($e)');
    }
  }

  List<PlannedMealEntry> entriesForDate(DateTime date) =>
      entriesForDateKey(DateFormatter.toDateKey(date));

  List<PlannedMealEntry> entriesForDateKey(String dateKey) {
    final filtered = state.where((entry) => entry.dateKey == dateKey).toList();
    filtered.sort((a, b) => a.mealType.index.compareTo(b.mealType.index));
    return List.unmodifiable(filtered);
  }

  Future<PlannedMealEntry> addPlannedRecipe(
    DateTime date,
    MealType mealType,
    CommunityRecipe recipe, {
    int servings = 1,
  }) async {
    final safeServings = servings < 1 ? 1 : servings;
    final dateKey = DateFormatter.toDateKey(date);

    final scaledIngredients = recipe.ingredients
        .map(
          (ing) => RecipeIngredientItem(
            name: ing.name,
            amount: formatRecipeAmount(
              ing.amount,
              recipeServings: recipe.servings,
              selectedServings: safeServings,
            ),
            calories: ing.calories,
            protein: ing.protein,
            carbs: ing.carbs,
            fat: ing.fat,
          ),
        )
        .toList(growable: false);

    final entry = PlannedMealEntry(
      id: _uuid.v4(),
      dateKey: dateKey,
      mealType: mealType,
      recipeId: recipe.id,
      recipeTitle: recipe.title,
      servingsCount: safeServings,
      caloriesPerServing: recipe.caloriesPerServing,
      proteinPerServing: recipe.proteinPerServing,
      carbsPerServing: recipe.carbsPerServing,
      fatPerServing: recipe.fatPerServing,
      ingredients: scaledIngredients,
    );

    state = List.unmodifiable([...state, entry]);
    await _persist();
    return entry;
  }

  Future<void> removePlannedItem(String id) async {
    state = List.unmodifiable(state.where((entry) => entry.id != id));
    await _persist();
  }

  Future<void> clearDay(String dateKey) async {
    state = List.unmodifiable(state.where((entry) => entry.dateKey != dateKey));
    await _persist();
  }

  /// Logs every planned meal for [targetDate] to [DiaryNotifier] as a snapshot
  /// [FoodProduct] entry. Returns the number of entries logged.
  Future<int> logDayToDiary(DateTime targetDate) async {
    final entries = entriesForDate(targetDate);
    if (entries.isEmpty) return 0;

    final diaryNotifier = _ref.read(diaryProvider.notifier);
    for (final planned in entries) {
      await diaryNotifier.addEntry(
        mealType: planned.mealType,
        product: planned.toFoodProductSnapshot(),
        grams: 100.0 * planned.servingsCount,
        date: targetDate,
      );
    }
    return entries.length;
  }
}

/// Applies smart discovery filters on top of the loaded recipes list.
List<CommunityRecipe> applyRecipeSmartFilters(
  List<CommunityRecipe> recipes, {
  bool quickUnder15Min = false,
  bool highProtein30g = false,
  bool withinDailyLimit = false,
  double? remainingDailyCalories,
}) {
  return recipes.where((recipe) {
    if (quickUnder15Min && recipe.prepTimeMinutes > 15) {
      return false;
    }
    if (highProtein30g && recipe.proteinPerServing < 30.0) {
      return false;
    }
    if (withinDailyLimit) {
      if (remainingDailyCalories == null || remainingDailyCalories <= 0) {
        return false;
      }
      if (recipe.caloriesPerServing > remainingDailyCalories) {
        return false;
      }
    }
    return true;
  }).toList(growable: false);
}

final shoppingListProvider =
    StateNotifierProvider<ShoppingListNotifier, List<ShoppingListItem>>((ref) {
  return ShoppingListNotifier();
});

final uncheckedShoppingCountProvider = Provider<int>((ref) {
  final items = ref.watch(shoppingListProvider);
  return items.where((item) => !item.isChecked).length;
});

final mealPlanProvider =
    StateNotifierProvider<MealPlanNotifier, List<PlannedMealEntry>>((ref) {
  return MealPlanNotifier(ref);
});
