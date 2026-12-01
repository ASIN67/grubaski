import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grubasek/models/models.dart';
import 'package:grubasek/providers/diary_provider.dart';
import 'package:grubasek/repositories/diary_repository.dart';
import 'package:grubasek/screens/add_portion_sheet.dart';
import 'package:grubasek/services/hive_service.dart';
import 'package:grubasek/utils/date_formatter.dart';
import 'package:grubasek/utils/portion_presets.dart';
import 'package:hive/hive.dart';

void main() {
  late Directory tempDir;
  late DiaryRepository diaryRepo;

  const grander = FoodProduct(
    id: 'kfc_grander',
    name: 'Grander',
    brand: 'KFC',
    caloriesPer100g: 233.3333,
    proteinPer100g: 12,
    carbsPer100g: 20,
    fatPer100g: 11,
    servingSizeGrams: 240,
    servingName: '1 kanapka / 1 Grander (240g)',
  );

  const orangeJuice = FoodProduct(
    id: 'sok_pom',
    name: 'Sok pomarańczowy 100%',
    caloriesPer100g: 45,
    proteinPer100g: 0.7,
    carbsPer100g: 10,
    fatPer100g: 0.2,
  );

  const colaCan = FoodProduct(
    id: 'cola_zero',
    name: 'Coca-Cola Zero',
    caloriesPer100g: 0.2,
    proteinPer100g: 0,
    carbsPer100g: 0,
    fatPer100g: 0,
    servingSizeGrams: 330,
    servingName: '1 puszka (330ml)',
  );

  const peanutButter = FoodProduct(
    id: 'maslo_orzechowe',
    name: 'Masło orzechowe 100%',
    caloriesPer100g: 600,
    proteinPer100g: 25,
    carbsPer100g: 15,
    fatPer100g: 50,
  );

  const milkChocolate = FoodProduct(
    id: 'czekolada_mleczna',
    name: 'Czekolada mleczna',
    caloriesPer100g: 540,
    proteinPer100g: 7,
    carbsPer100g: 58,
    fatPer100g: 31,
  );

  const quickRecipe = FoodProduct(
    id: 'recipe_shakshuka',
    name: 'Szakszuka z jajkami',
    caloriesPer100g: 320,
    proteinPer100g: 18,
    carbsPer100g: 14,
    fatPer100g: 21,
  );

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    tempDir = await Directory.systemTemp.createTemp('add_portion_sheet_test_');
    await HiveService.instance.init(customPath: tempDir.path);
    diaryRepo = DiaryRepository(hiveService: HiveService.instance);
  });

  setUp(() async {
    await HiveService.instance.mealEntriesBox.clear();
  });

  tearDownAll(() async {
    await Hive.close();
    try {
      await tempDir.delete(recursive: true);
    } catch (_) {}
  });

  Widget buildHarness({
    required ProviderContainer container,
    required FoodProduct product,
    double? initialGrams,
    String? entryId,
  }) {
    return UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        home: Scaffold(
          body: AddPortionSheet(
            product: product,
            initialMealType: MealType.lunch,
            initialGrams: initialGrams,
            entryId: entryId,
          ),
        ),
      ),
    );
  }

  group('buildPortionPresetsForProduct & selection resolution', () {
    test('formats product serving cleanly and adds solid presets', () {
      final presets = buildPortionPresetsForProduct(grander);

      expect(presets.first.id, 'product_serving');
      expect(presets.first.label, 'Kanapka / Grander (240 g)');
      expect(presets.first.gramsPerUnit, 240);
      expect(presets.map((p) => p.label), containsAll([
        'Garść (30 g)',
        'Mała porcja (50 g)',
        'Standardowa porcja (100 g)',
        'Gramy (g)',
      ]));
    });

    test('detects beverages, offers drink presets, and deduplicates close sizes', () {
      final juicePresets = buildPortionPresetsForProduct(orangeJuice);
      expect(isBeverageOrLiquidProduct(orangeJuice), isTrue);
      expect(
        juicePresets.map((p) => p.label),
        containsAll([
          'Szklanka (250 ml)',
          'Kubek (300 ml)',
          'Puszka / mała butelka (330 ml)',
          'Butelka (500 ml)',
          'Mililitry (ml)',
        ]),
      );

      final colaPresets = buildPortionPresetsForProduct(colaCan);
      expect(colaPresets.first.label, 'Puszka (330 ml)');
      expect(
        colaPresets.where((p) => (p.gramsPerUnit - 330).abs() <= 1.5),
        hasLength(1),
      );

      expect(isBeverageOrLiquidProduct(milkChocolate), isFalse);
    });

    test('detects kitchen products and excludes drink presets', () {
      final presets = buildPortionPresetsForProduct(peanutButter);
      expect(isKitchenMeasureProduct(peanutButter), isTrue);
      expect(isBeverageOrLiquidProduct(peanutButter), isFalse);
      expect(
        presets.map((p) => p.label),
        [
          'Łyżeczka (5 g)',
          'Gramy (g)',
          'Łyżka (15 g)',
          'Miarka / Garść (30 g)',
        ],
      );
    });

    test('resolves initialGrams cleanly for multiples and exact fallback', () {
      final granderPresets = buildPortionPresetsForProduct(grander);
      final granderEdit = resolveInitialPortionSelection(
        grander,
        granderPresets,
        initialGrams: 480,
      );
      expect(granderEdit.preset.id, 'product_serving');
      expect(granderEdit.quantity, 2.0);

      final juicePresets = buildPortionPresetsForProduct(orangeJuice);
      final bottleEdit = resolveInitialPortionSelection(
        orangeJuice,
        juicePresets,
        initialGrams: 500,
      );
      expect(bottleEdit.preset.id, 'bottle_500');
      expect(bottleEdit.quantity, 1.0);

      final threeGlassesEdit = resolveInitialPortionSelection(
        orangeJuice,
        juicePresets,
        initialGrams: 750,
      );
      expect(threeGlassesEdit.preset.id, 'glass_250');
      expect(threeGlassesEdit.quantity, 3.0);

      final exactMlFallback = resolveInitialPortionSelection(
        orangeJuice,
        juicePresets,
        initialGrams: 137,
      );
      expect(exactMlFallback.preset.id, 'ml');
      expect(exactMlFallback.quantity, 137.0);
    });

    test('uses single portion preset for usesPortions products', () {
      final presets = buildPortionPresetsForProduct(quickRecipe);
      expect(presets, hasLength(1));
      expect(presets.single.gramsPerUnit, 100.0);

      final resolved = resolveInitialPortionSelection(
        quickRecipe,
        presets,
        initialGrams: 150,
      );
      expect(resolved.quantity, 1.5);
    });
  });

  group('AddPortionSheet widget behavior', () {
    testWidgets('logs multiple product servings via quick multiplier and stepper',
        (tester) async {
      tester.view.physicalSize = const Size(420, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        buildHarness(container: container, product: grander),
      );
      await tester.pumpAndSettle();

      expect(find.text('Rodzaj porcji'), findsOneWidget);
      expect(find.text('Kanapka / Grander (240 g)'), findsOneWidget);
      expect(find.text('Łącznie: 240 g • 560 kcal'), findsOneWidget);

      await tester.tap(find.text('2×'));
      await tester.pumpAndSettle();
      expect(find.text('Łącznie: 480 g • 1120 kcal'), findsOneWidget);

      await tester.tap(find.byTooltip('Zwiększ liczbę porcji'));
      await tester.pumpAndSettle();
      expect(find.text('Łącznie: 600 g • 1400 kcal'), findsOneWidget);

      await tester.tap(find.byTooltip('Zmniejsz liczbę porcji'));
      await tester.pumpAndSettle();
      expect(find.text('Łącznie: 480 g • 1120 kcal'), findsOneWidget);

      final saveBtn = find.text('Dodaj do dziennika');
      await tester.ensureVisible(saveBtn);
      await tester.runAsync(() async {
        await tester.tap(saveBtn);
        await HiveService.instance.mealEntriesBox.flush();
      });
      await tester.pumpAndSettle();

      final entries = container.read(diaryProvider).entries;
      expect(entries, hasLength(1));
      expect(entries.single.grams, closeTo(480, 0.01));
      expect(entries.single.calories, closeTo(1120, 0.1));
    });

    testWidgets('supports beverage presets and switches cleanly to ml',
        (tester) async {
      tester.view.physicalSize = const Size(420, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        buildHarness(container: container, product: orangeJuice),
      );
      await tester.pumpAndSettle();

      expect(find.text('Szklanka (250 ml)'), findsOneWidget);
      expect(find.text('Kubek (300 ml)'), findsOneWidget);
      expect(find.text('Butelka (500 ml)'), findsOneWidget);
      expect(find.text('Mililitry (ml)'), findsOneWidget);

      await tester.tap(find.text('2×'));
      await tester.pumpAndSettle();
      expect(find.text('Łącznie: 500 ml • 225 kcal'), findsOneWidget);

      await tester.ensureVisible(find.text('Mililitry (ml)'));
      await tester.tap(find.text('Mililitry (ml)'));
      await tester.pumpAndSettle();

      final input = find.byType(TextField);
      expect(tester.widget<TextField>(input).controller!.text, '500');
      expect(find.text('50 ml'), findsOneWidget);
      expect(find.text('250 ml'), findsOneWidget);

      await tester.tap(find.text('150 ml'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(input).controller!.text, '150');

      final saveBtn = find.text('Dodaj do dziennika');
      await tester.ensureVisible(saveBtn);
      await tester.runAsync(() async {
        await tester.tap(saveBtn);
        await HiveService.instance.mealEntriesBox.flush();
      });
      await tester.pumpAndSettle();

      expect(container.read(diaryProvider).entries.single.grams, 150);
    });

    testWidgets('preselects clean multiple on edit and clamps stepper above zero',
        (tester) async {
      tester.view.physicalSize = const Size(420, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final existing = await tester.runAsync(
        () => diaryRepo.addEntry(
          dateKey: DateFormatter.toDateKey(DateTime.now()),
          mealType: MealType.lunch,
          product: grander,
          grams: 480,
        ),
      );

      final container = ProviderContainer(
        overrides: [diaryRepositoryProvider.overrideWithValue(diaryRepo)],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        buildHarness(
          container: container,
          product: grander,
          initialGrams: 480,
          entryId: existing!.id,
        ),
      );
      await tester.pumpAndSettle();

      final input = find.byType(TextField);
      expect(tester.widget<TextField>(input).controller!.text, '2');
      expect(find.text('Łącznie: 480 g • 1120 kcal'), findsOneWidget);

      await tester.tap(find.text('0.5×'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Zmniejsz liczbę porcji'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Zmniejsz liczbę porcji'));
      await tester.pumpAndSettle();

      expect(tester.widget<TextField>(input).controller!.text, '0,25');
      expect(find.text('Łącznie: 60 g • 140 kcal'), findsOneWidget);

      final saveBtn = find.text('Zapisz zmiany');
      await tester.ensureVisible(saveBtn);
      await tester.runAsync(() async {
        await tester.tap(saveBtn);
        await HiveService.instance.mealEntriesBox.flush();
      });
      await tester.pumpAndSettle();

      final updated = diaryRepo.getEntriesForDate(DateTime.now()).single;
      expect(updated.id, existing.id);
      expect(updated.grams, closeTo(60, 0.01));
    });

    testWidgets('preserves 100*portions contract for usesPortions products',
        (tester) async {
      tester.view.physicalSize = const Size(420, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        buildHarness(container: container, product: quickRecipe),
      );
      await tester.pumpAndSettle();

      expect(find.text('Rodzaj porcji'), findsNothing);
      await tester.tap(find.text('2 porcje'));
      await tester.pumpAndSettle();
      expect(find.text('Łącznie: 2 porcji • 640 kcal'), findsOneWidget);

      final saveBtn = find.text('Dodaj do dziennika');
      await tester.ensureVisible(saveBtn);
      await tester.runAsync(() async {
        await tester.tap(saveBtn);
        await HiveService.instance.mealEntriesBox.flush();
      });
      await tester.pumpAndSettle();

      final entry = container.read(diaryProvider).entries.single;
      expect(entry.grams, 200);
      expect(entry.calories, 640);
    });
  });
}
