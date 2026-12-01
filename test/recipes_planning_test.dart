import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grubasek/models/models.dart';
import 'package:grubasek/providers/diary_provider.dart';
import 'package:grubasek/providers/planning_provider.dart';
import 'package:grubasek/providers/recipe_provider.dart';
import 'package:grubasek/providers/user_profile_provider.dart';
import 'package:grubasek/repositories/diary_repository.dart';
import 'package:grubasek/repositories/user_repository.dart';
import 'package:grubasek/screens/recipe_detail_screen.dart';
import 'package:grubasek/screens/recipes_screen.dart';
import 'package:grubasek/services/hive_service.dart';
import 'package:grubasek/services/recipe_service.dart';
import 'package:grubasek/utils/date_formatter.dart';
import 'package:grubasek/utils/recipe_amount_formatter.dart';

class _FakeUserProfileNotifier extends UserProfileNotifier {
  _FakeUserProfileNotifier(UserProfile? initial) : super(UserRepository()) {
    state = initial;
  }
}

class _FakeRecipeNotifier extends RecipeNotifier {
  _FakeRecipeNotifier(List<CommunityRecipe> initial, Ref ref)
      : super(RecipeService.instance, ref) {
    state = RecipeState(isLoading: false, recipes: initial);
  }

  @override
  Future<void> loadRecipes({bool showLoading = true}) async {}
}

CommunityRecipe _makeRecipe({
  required String id,
  required String title,
  String category = 'Obiad',
  int prepTimeMinutes = 20,
  int servings = 1,
  int caloriesPerServing = 400,
  double proteinPerServing = 25.0,
  double carbsPerServing = 40.0,
  double fatPerServing = 12.0,
  List<RecipeIngredientItem> ingredients = const [
    RecipeIngredientItem(name: 'Pierś z kurczaka', amount: '150g'),
    RecipeIngredientItem(name: 'Ryż basmati', amount: '60g'),
  ],
}) {
  return CommunityRecipe(
    id: id,
    title: title,
    description: 'Opis $title',
    category: category,
    prepTimeMinutes: prepTimeMinutes,
    servings: servings,
    caloriesPerServing: caloriesPerServing,
    proteinPerServing: proteinPerServing,
    carbsPerServing: carbsPerServing,
    fatPerServing: fatPerServing,
    ingredients: ingredients,
    steps: const ['Krok 1'],
    createdAt: DateTime(2026, 12, 1),
  );
}

void main() {
  late Directory tempDir;
  late DiaryRepository diaryRepo;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    tempDir = await Directory.systemTemp.createTemp('recipes_planning_test_');
    await HiveService.instance.init(customPath: tempDir.path);
    diaryRepo = DiaryRepository(hiveService: HiveService.instance);
  });

  setUp(() async {
    await HiveService.instance.settingsBox.delete(shoppingListStorageKey);
    await HiveService.instance.settingsBox.delete(mealPlanStorageKey);
    await HiveService.instance.mealEntriesBox.clear();
  });

  tearDownAll(() async {
    try {
      await tempDir.delete(recursive: true);
    } catch (_) {}
  });

  group('Recipe Scaling & Amount Combination', () {
    test('scales metric, count, and Polish units accurately', () {
      expect(
        formatRecipeAmount('150g', recipeServings: 1, selectedServings: 2),
        '300 g',
      );
      expect(
        formatRecipeAmount('2 sztuki', recipeServings: 1, selectedServings: 2),
        '4 sztuki',
      );
      expect(
        formatRecipeAmount('1 ząbek', recipeServings: 1, selectedServings: 3),
        '3 ząbki',
      );
    });

    test('combines compatible metric and count amounts', () {
      expect(combineRecipeAmounts('150 g', '200g'), '350 g');
      expect(combineRecipeAmounts('800 g', '500 g'), '1,3 kg');
      expect(combineRecipeAmounts('2 sztuki', '1 sztuka'), '3 sztuki');
      expect(combineRecipeAmounts('do smaku', 'do smaku'), 'do smaku');
      expect(combineRecipeAmounts('150 g', '1 łyżeczka'), '150 g + 1 łyżeczka');
    });

    testWidgets('RecipeDetailScreen scales via segmented chips 1..6', (tester) async {
      await tester.binding.setSurfaceSize(const Size(600, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final recipe = _makeRecipe(
        id: 'scale_1',
        title: 'Kurczak z ryżem',
        servings: 1,
        caloriesPerServing: 450,
        ingredients: const [
          RecipeIngredientItem(name: 'Kurczak', amount: '150g'),
          RecipeIngredientItem(name: 'Jajka', amount: '2 sztuki'),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(home: RecipeDetailScreen(recipe: recipe)),
        ),
      );

      expect(find.text('450 kcal'), findsOneWidget);
      expect(find.text('Ilość: 150g'), findsOneWidget);
      expect(find.text('Ilość: 2 sztuki'), findsOneWidget);

      await tester.tap(find.widgetWithText(ChoiceChip, '3'));
      await tester.pumpAndSettle();

      expect(find.text('1350 kcal'), findsOneWidget);
      expect(find.text('Ilość: 450 g'), findsOneWidget);
      expect(find.text('Ilość: 6 sztuk'), findsOneWidget);
      expect(find.text('Dodaj składniki do listy zakupów'), findsOneWidget);
      expect(find.text('Zaplanuj na dzień...'), findsOneWidget);
    });
  });

  group('ShoppingListNotifier', () {
    test('adds from recipes, deduplicates identical ingredients, toggles, and persists', () async {
      final box = HiveService.instance.settingsBox;
      final notifier = ShoppingListNotifier(settingsBox: box);

      final recipeA = _makeRecipe(
        id: 'r_a',
        title: 'Kurczak klasyczny',
        servings: 1,
        ingredients: const [
          RecipeIngredientItem(name: 'Pierś z kurczaka', amount: '150g'),
          RecipeIngredientItem(name: 'Ryż basmati', amount: '60g'),
        ],
      );
      final recipeB = _makeRecipe(
        id: 'r_b',
        title: 'Kurczak curry',
        servings: 2,
        ingredients: const [
          RecipeIngredientItem(name: 'pierś z kurczaka', amount: '400g'),
          RecipeIngredientItem(name: 'Mleko kokosowe', amount: '200ml'),
        ],
      );

      await notifier.addFromRecipe(recipeA, servingsMultiplier: 2);
      await notifier.addFromRecipe(recipeB, servingsMultiplier: 1);
      await notifier.addManualItem('Oliwa z oliwek', '250 ml');

      expect(notifier.state.length, 4);
      final chicken = notifier.state.firstWhere(
        (i) => i.name.toLowerCase() == 'pierś z kurczaka',
      );
      expect(chicken.amount, '500 g');
      expect(chicken.recipeTitle, contains('Kurczak klasyczny'));
      expect(chicken.recipeTitle, contains('Kurczak curry'));

      await notifier.toggleItem(chicken.id);
      expect(
        notifier.state.firstWhere((i) => i.id == chicken.id).isChecked,
        isTrue,
      );

      // Reload from Hive persistence
      final reloaded = ShoppingListNotifier(settingsBox: box);
      expect(reloaded.state.length, 4);
      expect(
        reloaded.state.firstWhere((i) => i.id == chicken.id).isChecked,
        isTrue,
      );

      await reloaded.clearChecked();
      expect(reloaded.state.length, 3);

      await reloaded.removeItem(reloaded.state.first.id);
      expect(reloaded.state.length, 2);

      await reloaded.clearAll();
      expect(reloaded.state, isEmpty);
    });
  });

  group('MealPlanNotifier', () {
    test('persists planned meals and logs selected day to diary accurately', () async {
      final box = HiveService.instance.settingsBox;
      final container = ProviderContainer(
        overrides: [
          diaryRepositoryProvider.overrideWithValue(diaryRepo),
          mealPlanProvider.overrideWith(
            (ref) => MealPlanNotifier(ref, settingsBox: box),
          ),
        ],
      );
      addTearDown(container.dispose);

      final targetDate = DateTime(2026, 12, 5);
      final otherDate = DateTime(2026, 12, 6);
      final targetKey = DateFormatter.toDateKey(targetDate);

      final breakfast = _makeRecipe(
        id: 'mp_1',
        title: 'Owsianka proteinowa',
        category: 'Śniadanie',
        caloriesPerServing: 380,
        proteinPerServing: 32.0,
        carbsPerServing: 44.0,
        fatPerServing: 8.0,
      );
      final dinner = _makeRecipe(
        id: 'mp_2',
        title: 'Łosoś z batatami',
        category: 'Obiad',
        servings: 2,
        caloriesPerServing: 520,
        proteinPerServing: 38.0,
        carbsPerServing: 48.0,
        fatPerServing: 18.0,
      );

      final planNotifier = container.read(mealPlanProvider.notifier);
      final p1 = await planNotifier.addPlannedRecipe(
        targetDate,
        MealType.breakfast,
        breakfast,
        servings: 1,
      );
      await planNotifier.addPlannedRecipe(
        targetDate,
        MealType.lunch,
        dinner,
        servings: 2,
      );
      await planNotifier.addPlannedRecipe(
        otherDate,
        MealType.dinner,
        breakfast,
        servings: 1,
      );

      expect(planNotifier.entriesForDateKey(targetKey).length, 2);

      // Verify persistence in a fresh MealPlanNotifier
      final reloadedContainer = ProviderContainer(
        overrides: [
          diaryRepositoryProvider.overrideWithValue(diaryRepo),
          mealPlanProvider.overrideWith(
            (ref) => MealPlanNotifier(ref, settingsBox: box),
          ),
        ],
      );
      addTearDown(reloadedContainer.dispose);
      expect(reloadedContainer.read(mealPlanProvider).length, 3);

      // Log targetDate to diary
      final loggedCount = await container
          .read(mealPlanProvider.notifier)
          .logDayToDiary(targetDate);
      expect(loggedCount, 2);

      final diaryEntries = diaryRepo.getEntriesForDateKey(targetKey);
      expect(diaryEntries.length, 2);
      final loggedBreakfast = diaryEntries.firstWhere(
        (e) => e.mealType == MealType.breakfast,
      );
      final loggedLunch = diaryEntries.firstWhere(
        (e) => e.mealType == MealType.lunch,
      );
      expect(loggedBreakfast.calories, closeTo(380.0, 0.01));
      expect(loggedLunch.calories, closeTo(1040.0, 0.01));
      expect(loggedLunch.protein, closeTo(76.0, 0.01));

      await planNotifier.removePlannedItem(p1.id);
      expect(planNotifier.entriesForDateKey(targetKey).length, 1);

      await planNotifier.clearDay(targetKey);
      expect(planNotifier.entriesForDateKey(targetKey), isEmpty);
      expect(planNotifier.entriesForDate(otherDate).length, 1);
    });
  });

  group('Recipe Smart Filters', () {
    test('filters by prep time, high protein, and remaining daily calories', () {
      final recipes = [
        _makeRecipe(
          id: 'f1',
          title: 'Szybki shake',
          prepTimeMinutes: 5,
          caloriesPerServing: 280,
          proteinPerServing: 34.0,
        ),
        _makeRecipe(
          id: 'f2',
          title: 'Stek wołowy',
          prepTimeMinutes: 25,
          caloriesPerServing: 650,
          proteinPerServing: 48.0,
        ),
        _makeRecipe(
          id: 'f3',
          title: 'Tosty z dżemem',
          prepTimeMinutes: 10,
          caloriesPerServing: 320,
          proteinPerServing: 9.0,
        ),
      ];

      expect(
        applyRecipeSmartFilters(recipes, quickUnder15Min: true)
            .map((r) => r.id)
            .toList(),
        ['f1', 'f3'],
      );
      expect(
        applyRecipeSmartFilters(recipes, highProtein30g: true)
            .map((r) => r.id)
            .toList(),
        ['f1', 'f2'],
      );
      expect(
        applyRecipeSmartFilters(
          recipes,
          withinDailyLimit: true,
          remainingDailyCalories: 400,
        ).map((r) => r.id).toList(),
        ['f1', 'f3'],
      );
      expect(
        applyRecipeSmartFilters(
          recipes,
          quickUnder15Min: true,
          highProtein30g: true,
          withinDailyLimit: true,
          remainingDailyCalories: 400,
        ).map((r) => r.id).toList(),
        ['f1'],
      );
      // Guard when remaining <= 0 or profile missing
      expect(
        applyRecipeSmartFilters(
          recipes,
          withinDailyLimit: true,
          remainingDailyCalories: 0,
        ),
        isEmpty,
      );
      expect(
        applyRecipeSmartFilters(
          recipes,
          withinDailyLimit: true,
          remainingDailyCalories: null,
        ),
        isEmpty,
      );
    });

    testWidgets('RecipesScreen smart filter chips filter rendered recipes and open PlanningHubSheet', (tester) async {
      await tester.binding.setSurfaceSize(const Size(600, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final recipes = [
        _makeRecipe(
          id: 'w1',
          title: 'Omlet 10 minut',
          prepTimeMinutes: 10,
          caloriesPerServing: 310,
          proteinPerServing: 32.0,
        ),
        _makeRecipe(
          id: 'w2',
          title: 'Złożony gulasz',
          prepTimeMinutes: 45,
          caloriesPerServing: 700,
          proteinPerServing: 22.0,
        ),
      ];

      const profile = UserProfile(
        gender: Gender.male,
        age: 28,
        startWeightKg: 82,
        targetWeightKg: 76,
        heightCm: 180,
        activityLevel: ActivityLevel.moderate,
        goal: WeightGoal.reduction,
        dailyCaloriesGoal: 2000,
        proteinGoalGrams: 160,
        carbsGoalGrams: 200,
        fatGoalGrams: 60,
        waterGoalMl: 2500,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            diaryRepositoryProvider.overrideWithValue(diaryRepo),
            userProfileProvider
                .overrideWith((ref) => _FakeUserProfileNotifier(profile)),
            recipeProvider
                .overrideWith((ref) => _FakeRecipeNotifier(recipes, ref)),
          ],
          child: const MaterialApp(home: RecipesScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Omlet 10 minut'), findsOneWidget);
      expect(find.text('Złożony gulasz'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilterChip, 'Do 15 min'));
      await tester.pumpAndSettle();
      expect(find.text('Omlet 10 minut'), findsOneWidget);
      expect(find.text('Złożony gulasz'), findsNothing);

      await tester.tap(find.widgetWithText(FilterChip, '> 30g białka'));
      await tester.pumpAndSettle();
      expect(find.text('Omlet 10 minut'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilterChip, 'W limicie dziś'));
      await tester.pumpAndSettle();
      expect(find.text('Omlet 10 minut'), findsOneWidget);

      // Open PlanningHubSheet via planner icon
      await tester.tap(find.byIcon(Icons.calendar_month_outlined));
      await tester.pumpAndSettle();
      expect(find.text('Planowanie i Zakupy'), findsOneWidget);
      expect(find.text('Dziś'), findsOneWidget);
      expect(find.text('Dodaj dzień do Dziennika'), findsOneWidget);
    });
  });
}
