import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grubasek/models/meal_preset.dart';
import 'package:grubasek/models/models.dart';
import 'package:grubasek/providers/diary_provider.dart';
import 'package:grubasek/providers/meal_presets_provider.dart';
import 'package:grubasek/repositories/diary_repository.dart';
import 'package:grubasek/screens/add_product_screen.dart';
import 'package:grubasek/screens/diary_screen.dart';
import 'package:grubasek/services/hive_service.dart';
import 'package:grubasek/utils/app_theme.dart';
import 'package:grubasek/utils/date_formatter.dart';
import 'package:grubasek/widgets/meal_expansion_card.dart';
import 'package:hive_flutter/hive_flutter.dart';

void main() {
  late Directory hiveDirectory;
  late DiaryRepository repository;

  const oats = FoodProduct(
    id: 'oats',
    name: 'Płatki owsiane',
    caloriesPer100g: 370,
    proteinPer100g: 13,
    carbsPer100g: 60,
    fatPer100g: 7,
    fiberPer100g: 10,
  );

  const milk = FoodProduct(
    id: 'milk',
    name: 'Mleko 2%',
    caloriesPer100g: 50,
    proteinPer100g: 3.3,
    carbsPer100g: 4.8,
    fatPer100g: 2.0,
  );

  const chicken = FoodProduct(
    id: 'chicken',
    name: 'Pierś z kurczaka',
    caloriesPer100g: 110,
    proteinPer100g: 23,
    carbsPer100g: 0,
    fatPer100g: 1.5,
  );

  const banana = FoodProduct(
    id: 'banana',
    name: 'Banan',
    caloriesPer100g: 90,
    proteinPer100g: 1,
    carbsPer100g: 23,
    fatPer100g: 0,
  );

  const quickItem = FoodProduct(
    id: 'quick_123',
    name: 'Szybki koktajl',
    caloriesPer100g: 250,
    proteinPer100g: 20,
    carbsPer100g: 20,
    fatPer100g: 5,
    isQuickAdd: true,
  );

  setUpAll(() async {
    hiveDirectory = await Directory.systemTemp.createTemp('grubasek_speed_');
    Hive.init(hiveDirectory.path);
    if (!Hive.isAdapterRegistered(0)) {
      Hive.registerAdapter(UserProfileAdapter());
    }
    if (!Hive.isAdapterRegistered(1)) {
      Hive.registerAdapter(FoodProductAdapter());
    }
    if (!Hive.isAdapterRegistered(2)) {
      Hive.registerAdapter(MealTypeAdapter());
    }
    if (!Hive.isAdapterRegistered(3)) {
      Hive.registerAdapter(MealEntryAdapter());
    }
    if (!Hive.isAdapterRegistered(4)) {
      Hive.registerAdapter(DailyWaterLogAdapter());
    }
    if (!Hive.isAdapterRegistered(7)) {
      Hive.registerAdapter(RecipeIngredientAdapter());
    }
    await Hive.openBox<UserProfile>(HiveService.userProfileBoxName);
    await Hive.openBox<FoodProduct>(HiveService.foodProductsBoxName);
    await Hive.openBox<MealEntry>(HiveService.mealEntriesBoxName);
    await Hive.openBox<DailyWaterLog>(HiveService.waterLogsBoxName);
    await Hive.openBox<dynamic>(HiveService.settingsBoxName);
    repository = DiaryRepository();
  });

  setUp(() async {
    await HiveService.instance.mealEntriesBox.clear();
    await HiveService.instance.foodProductsBox.clear();
    await HiveService.instance.settingsBox.clear();
    await HiveService.instance.foodProductsBox.putAll({
      oats.id: oats,
      milk.id: milk,
      chicken.id: chicken,
      banana.id: banana,
    });
  });

  tearDownAll(() async {
    await Hive.close();
    await hiveDirectory.delete(recursive: true);
  });

  Widget wrapWithApp(ProviderContainer container, Widget child) {
    return UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: AppTheme.darkTheme,
        locale: const Locale('pl', 'PL'),
        supportedLocales: const [Locale('pl', 'PL')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: child,
      ),
    );
  }

  group('DiaryRepository & DiaryNotifier fast workflows', () {
    test('copyMeal and copyDay duplicate entries cleanly and guard same target',
        () async {
      final container = ProviderContainer(
        overrides: [diaryRepositoryProvider.overrideWithValue(repository)],
      );
      addTearDown(container.dispose);

      final diary = container.read(diaryProvider.notifier);
      final today = container.read(diaryProvider).selectedDate;
      final yesterday = DateUtils.addDaysToDate(today, -1);
      final todayKey = DateFormatter.toDateKey(today);
      final yesterdayKey = DateFormatter.toDateKey(yesterday);

      await repository.addEntry(
        dateKey: yesterdayKey,
        mealType: MealType.breakfast,
        product: oats,
        grams: 100,
      );
      await repository.addEntry(
        dateKey: yesterdayKey,
        mealType: MealType.lunch,
        product: chicken,
        grams: 200,
      );

      final sameMealCount = await repository.copyMeal(
        sourceDateKey: yesterdayKey,
        sourceMeal: MealType.breakfast,
        targetDateKey: yesterdayKey,
        targetMeal: MealType.breakfast,
      );
      expect(sameMealCount, 0);

      final copiedMealCount = await diary.copyMealByKeys(
        sourceDateKey: yesterdayKey,
        sourceMeal: MealType.breakfast,
        targetDateKey: todayKey,
        targetMeal: MealType.breakfast,
      );
      expect(copiedMealCount, 1);
      expect(container.read(diaryProvider).entries, hasLength(1));
      expect(container.read(diaryProvider).totalCalories, 370);

      final sameDayCount = await diary.copyDay(
        sourceDateKey: yesterdayKey,
        targetDateKey: yesterdayKey,
      );
      expect(sameDayCount, 0);

      final copiedDayCount = await diary.copyDay(
        sourceDateKey: yesterdayKey,
        targetDateKey: todayKey,
      );
      expect(copiedDayCount, 2);
      expect(container.read(diaryProvider).entries, hasLength(3));
      expect(container.read(diaryProvider).totalCalories, 370 + 370 + 220);
    });

    test('moveOrDuplicateEntry moves or duplicates entries accurately',
        () async {
      final container = ProviderContainer(
        overrides: [diaryRepositoryProvider.overrideWithValue(repository)],
      );
      addTearDown(container.dispose);

      final diary = container.read(diaryProvider.notifier);
      final todayKey = container.read(diaryProvider).dateKey;
      final tomorrowKey = DateFormatter.toDateKey(
        DateUtils.addDaysToDate(container.read(diaryProvider).selectedDate, 1),
      );

      final original = await diary.addEntry(
        mealType: MealType.breakfast,
        product: oats,
        grams: 50,
      );

      final duplicated = await diary.moveOrDuplicateEntry(
        entryId: original.id,
        targetDateKey: todayKey,
        targetMeal: MealType.breakfast,
        removeOriginal: false,
      );
      expect(duplicated, isNotNull);
      expect(duplicated!.id, isNot(original.id));
      expect(
        container.read(diaryProvider).entriesByMeal[MealType.breakfast],
        hasLength(2),
      );

      final moved = await diary.moveOrDuplicateEntry(
        entryId: duplicated.id,
        targetDateKey: tomorrowKey,
        targetMeal: MealType.dinner,
        removeOriginal: true,
      );
      expect(moved, isNotNull);
      expect(moved!.dateKey, tomorrowKey);
      expect(moved.mealType, MealType.dinner);
      expect(
        container.read(diaryProvider).entriesByMeal[MealType.breakfast],
        hasLength(1),
      );
      expect(
        repository.getEntriesForMeal(tomorrowKey, MealType.dinner),
        hasLength(1),
      );
    });

    test(
        'getMostFrequentProductsForMeal ranks by meal type and respects lookback & limit',
        () async {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final twoDaysAgoKey =
          DateFormatter.toDateKey(today.subtract(const Duration(days: 2)));
      final fiveDaysAgoKey =
          DateFormatter.toDateKey(today.subtract(const Duration(days: 5)));
      final fortyDaysAgoKey =
          DateFormatter.toDateKey(today.subtract(const Duration(days: 40)));

      // Breakfast: oats x3, milk x2, banana x1 (40 days ago -> outside 30d window), quickItem x4 (excluded)
      for (var i = 0; i < 3; i++) {
        await repository.addEntry(
          dateKey: twoDaysAgoKey,
          mealType: MealType.breakfast,
          product: oats,
          grams: 60,
        );
      }
      for (var i = 0; i < 2; i++) {
        await repository.addEntry(
          dateKey: fiveDaysAgoKey,
          mealType: MealType.breakfast,
          product: milk,
          grams: 200,
        );
      }
      await repository.addEntry(
        dateKey: fortyDaysAgoKey,
        mealType: MealType.breakfast,
        product: banana,
        grams: 100,
      );
      for (var i = 0; i < 4; i++) {
        await repository.addEntry(
          dateKey: twoDaysAgoKey,
          mealType: MealType.breakfast,
          product: quickItem,
          grams: 100,
        );
      }
      // Lunch: chicken x5
      for (var i = 0; i < 5; i++) {
        await repository.addEntry(
          dateKey: twoDaysAgoKey,
          mealType: MealType.lunch,
          product: chicken,
          grams: 150,
        );
      }

      final breakfastTop = repository.getMostFrequentProductsForMeal(
        MealType.breakfast,
        lookbackDays: 30,
        limit: 8,
      );
      expect(breakfastTop.map((p) => p.id).toList(), ['oats', 'milk']);

      final breakfastLimitOne = repository.getMostFrequentProductsForMeal(
        MealType.breakfast,
        lookbackDays: 30,
        limit: 1,
      );
      expect(breakfastLimitOne.map((p) => p.id).toList(), ['oats']);

      final lunchTop =
          repository.getMostFrequentProductsForMeal(MealType.lunch);
      expect(lunchTop.map((p) => p.id).toList(), ['chicken']);
    });
  });

  group('SavedMealPreset & MealPresetsNotifier', () {
    test('serializes FoodProduct recipe ingredients and persists in Hive',
        () async {
      final porridgeRecipe = FoodProduct(
        id: 'recipe_porridge',
        name: 'Owsianka białkowa',
        caloriesPer100g: 235,
        proteinPer100g: 9.8,
        carbsPer100g: 34.8,
        fatPer100g: 5.5,
        recipeIngredients: const [
          RecipeIngredient(product: oats, grams: 50),
          RecipeIngredient(product: milk, grams: 100),
        ],
      );

      final preset = SavedMealPreset(
        id: 'preset_1',
        name: 'Zestaw testowy',
        preferredMealType: MealType.breakfast,
        items: [
          SavedPresetItem(product: porridgeRecipe, grams: 100),
        ],
        createdAt: DateTime(2026, 12, 1, 8, 30),
      );

      final decoded = SavedMealPreset.fromJson(preset.toJson());
      expect(decoded.id, 'preset_1');
      expect(decoded.name, 'Zestaw testowy');
      expect(decoded.preferredMealType, MealType.breakfast);
      expect(decoded.items, hasLength(1));
      expect(decoded.items.single.product.recipeIngredients, hasLength(2));
      expect(decoded.totalCalories, 235);

      final container1 = ProviderContainer();
      addTearDown(container1.dispose);

      final todayKey = container1.read(diaryProvider).dateKey;
      final saved =
          await container1.read(mealPresetsProvider.notifier).saveFromEntries(
        name: 'Moje śniadanie',
        preferredMealType: MealType.breakfast,
        entries: [
          MealEntry(
            id: 'e1',
            dateKey: todayKey,
            mealType: MealType.breakfast,
            grams: 50,
            product: oats,
          ),
          MealEntry(
            id: 'e2',
            dateKey: todayKey,
            mealType: MealType.breakfast,
            grams: 200,
            product: milk,
          ),
        ],
      );

      expect(saved, isNotNull);
      expect(
        HiveService.instance.settingsBox.get(MealPresetsNotifier.storageKey),
        isA<String>(),
      );

      // Re-open in a fresh container to verify Hive persistence.
      final container2 = ProviderContainer();
      addTearDown(container2.dispose);
      final reloaded = container2.read(mealPresetsProvider);
      expect(reloaded, hasLength(1));
      expect(reloaded.single.name, 'Moje śniadanie');
      expect(reloaded.single.items, hasLength(2));

      final loggedCount =
          await container2.read(mealPresetsProvider.notifier).logPresetToDiary(
                presetId: reloaded.single.id,
                mealType: MealType.secondBreakfast,
                dateKey: todayKey,
              );
      expect(loggedCount, 2);
      expect(
        container2
            .read(diaryProvider)
            .entriesByMeal[MealType.secondBreakfast],
        hasLength(2),
      );

      await container2
          .read(mealPresetsProvider.notifier)
          .deletePreset(reloaded.single.id);
      expect(container2.read(mealPresetsProvider), isEmpty);
    });
  });

  group('UI integration for fast diary workflows', () {
    testWidgets(
        'MealExpansionCard exposes header and entry row popup actions',
        (tester) async {
      MealCardAction? triggeredAction;
      MealEntry? movedEntry;
      MealEntry? duplicatedEntry;

      const entry = MealEntry(
        id: 'e_card_1',
        dateKey: '2026-12-01',
        mealType: MealType.breakfast,
        grams: 100,
        product: oats,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(
            body: MealExpansionCard(
              mealType: MealType.breakfast,
              entries: const [entry],
              isInitiallyExpanded: true,
              onAddProduct: () {},
              onDeleteEntry: (_) {},
              onAction: (action) => triggeredAction = action,
              onMoveEntry: (e) => movedEntry = e,
              onDuplicateEntry: (e) => duplicatedEntry = e,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Opcje posiłku „Śniadanie”'));
      await tester.pumpAndSettle();
      expect(find.text('Kopiuj z wczoraj'), findsOneWidget);
      await tester.tap(find.text('Zapisz jako mój zestaw'));
      await tester.pumpAndSettle();
      expect(triggeredAction, MealCardAction.saveAsPreset);

      await tester.tap(find.byTooltip('Opcje wpisu „Płatki owsiane”'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Przenieś do...'));
      await tester.pumpAndSettle();
      expect(movedEntry?.id, entry.id);

      await tester.tap(find.byTooltip('Opcje wpisu „Płatki owsiane”'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Duplikuj tutaj'));
      await tester.pumpAndSettle();
      expect(duplicatedEntry?.id, entry.id);
    });

    testWidgets(
        'DiaryScreen repeats yesterday and logs preset from Moje stałe posiłki sheet',
        (tester) async {
      tester.view.physicalSize = const Size(390, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final container = ProviderContainer();
      addTearDown(container.dispose);

      final today = container.read(diaryProvider).selectedDate;
      final yesterday = DateUtils.addDaysToDate(today, -1);
      final yesterdayKey = DateFormatter.toDateKey(yesterday);
      await tester.runAsync(() async {
        await repository.addEntry(
          dateKey: yesterdayKey,
          mealType: MealType.breakfast,
          product: oats,
          grams: 100,
        );
        await container.read(mealPresetsProvider.notifier).saveFromEntries(
          name: 'Turbo owsianka',
          preferredMealType: MealType.breakfast,
          entries: [
            MealEntry(
              id: 'preset_e1',
              dateKey: yesterdayKey,
              mealType: MealType.breakfast,
              grams: 50,
              product: oats,
            ),
            MealEntry(
              id: 'preset_e2',
              dateKey: yesterdayKey,
              mealType: MealType.breakfast,
              grams: 200,
              product: milk,
            ),
          ],
        );
        await HiveService.instance.mealEntriesBox.flush();
        await HiveService.instance.settingsBox.flush();
      });

      await tester.pumpWidget(wrapWithApp(container, const DiaryScreen()));
      await tester.pumpAndSettle();

      // Verify "Powtórz wczorajszy dzień" opens confirmation dialog, and repeat yesterday via notifier
      await tester.tap(find.byTooltip('Szybkie akcje'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Powtórz wczorajszy dzień'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(FilledButton, 'Kopiuj'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Anuluj'));
      await tester.pumpAndSettle();

      await tester.runAsync(() async {
        await container.read(diaryProvider.notifier).copyYesterdayToCurrentDay();
        await HiveService.instance.mealEntriesBox.flush();
      });
      await tester.pumpAndSettle();

      expect(
        container.read(diaryProvider).entriesByMeal[MealType.breakfast],
        hasLength(1),
      );

      // Open "Moje stałe posiłki" sheet from AppBar menu and log preset
      await tester.tap(find.byTooltip('Szybkie akcje'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Moje stałe posiłki'));
      await tester.pumpAndSettle();

      expect(find.text('Turbo owsianka'), findsOneWidget);
      await tester.runAsync(() async {
        await tester.tap(find.widgetWithText(FilledButton, 'Dodaj'));
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await HiveService.instance.mealEntriesBox.flush();
      });
      await tester.pumpAndSettle();

      expect(
        container.read(diaryProvider).entriesByMeal[MealType.breakfast],
        hasLength(3),
      );
    });

    testWidgets(
        'AddProductScreen shows Najczęstsze o tej porze for selected meal and Moje stałe posiłki',
        (tester) async {
      tester.view.physicalSize = const Size(390, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final container = ProviderContainer();
      addTearDown(container.dispose);

      final todayKey = container.read(diaryProvider).dateKey;
      await tester.runAsync(() async {
        await repository.addEntry(
          dateKey: todayKey,
          mealType: MealType.breakfast,
          product: oats,
          grams: 80,
        );
        await repository.addEntry(
          dateKey: todayKey,
          mealType: MealType.lunch,
          product: chicken,
          grams: 150,
        );
      });
      container.read(diaryProvider.notifier).refresh();

      await tester.pumpWidget(
        wrapWithApp(
          container,
          const AddProductScreen(initialMealType: MealType.breakfast),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Najczęstsze o tej porze'), findsOneWidget);
      expect(find.text('Moje stałe posiłki'), findsOneWidget);

      // Switch to Lunch -> frequent section updates to Lunch
      final lunchChip = find.widgetWithText(ChoiceChip, 'Obiad');
      await tester.ensureVisible(lunchChip);
      await tester.pumpAndSettle();
      await tester.tap(lunchChip);
      await tester.pumpAndSettle();
      expect(find.text('Najczęstsze o tej porze'), findsOneWidget);

      // Typing a query hides the empty-query frequent section (use 1 char to avoid remote network debounce)
      await tester.enterText(
        find.widgetWithText(TextField, 'Szukaj produktu'),
        'B',
      );
      await tester.pumpAndSettle();
      expect(find.text('Najczęstsze o tej porze'), findsNothing);
    });
  });
}
