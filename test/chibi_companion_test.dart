import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grubasek/data/chibi_catalog.dart';
import 'package:grubasek/models/chibi_models.dart';
import 'package:grubasek/models/models.dart';
import 'package:grubasek/providers/chibi_provider.dart';
import 'package:grubasek/screens/chibi_chat_sheet.dart';
import 'package:grubasek/screens/chibi_shop_screen.dart';
import 'package:grubasek/services/ai_meal_service.dart';
import 'package:grubasek/services/hive_service.dart';
import 'package:grubasek/widgets/floating_chibi_overlay.dart';
import 'package:hive_flutter/hive_flutter.dart';

void main() {
  late Directory tempDir;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    tempDir = await Directory.systemTemp.createTemp('chibi_test_');
    await HiveService.instance.init(customPath: tempDir.path);
  });

  setUp(() async {
    if (Hive.isBoxOpen(HiveService.settingsBoxName)) {
      await HiveService.instance.settingsBox.delete(ChibiNotifier.storageKey);
    }
  });

  tearDownAll(() async {
    try {
      await tempDir.delete(recursive: true);
    } catch (_) {}
  });

  const testProfileReduction = UserProfile(
    gender: Gender.male,
    age: 26,
    startWeightKg: 85.0,
    targetWeightKg: 78.0,
    heightCm: 180,
    activityLevel: ActivityLevel.moderate,
    goal: WeightGoal.reduction,
    dailyCaloriesGoal: 2000,
    proteinGoalGrams: 160,
    carbsGoalGrams: 200,
    fatGoalGrams: 60,
    waterGoalMl: 2500,
  );

  group('evaluateHealthyMinimumRewards', () {
    test('does not award calorie coins on reduction below 85% healthy minimum',
        () {
      final result = evaluateHealthyMinimumRewards(
        profile: testProfileReduction,
        consumedKcal: 500,
        consumedProtein: 30,
        consumedCarbs: 50,
        consumedFat: 15,
        consumedWaterMl: 500,
        currentStreak: 1,
        dateKey: '2026-12-05',
        alreadyAwardedKeys: const {},
      );

      expect(result.totalCoins, equals(0));
      expect(result.awards, isEmpty);
    });

    test('awards calories + macros + perfect bonus + water and deduplicates',
        () {
      final first = evaluateHealthyMinimumRewards(
        profile: testProfileReduction,
        consumedKcal: 1920,
        consumedProtein: 155,
        consumedCarbs: 195,
        consumedFat: 58,
        consumedWaterMl: 2500,
        currentStreak: 2,
        dateKey: '2026-12-05',
        alreadyAwardedKeys: const {},
      );

      // 20 (cal) + 25 (macro) + 15 (perfect) + 10 (water) = 70
      expect(first.totalCoins, equals(70));
      expect(
        first.awards.map((a) => a.key).toSet(),
        equals({
          'cal_2026-12-05',
          'macro_2026-12-05',
          'perfect_2026-12-05',
          'water_2026-12-05',
        }),
      );

      final second = evaluateHealthyMinimumRewards(
        profile: testProfileReduction,
        consumedKcal: 1920,
        consumedProtein: 155,
        consumedCarbs: 195,
        consumedFat: 58,
        consumedWaterMl: 2500,
        currentStreak: 2,
        dateKey: '2026-12-05',
        alreadyAwardedKeys: first.awards.map((a) => a.key).toSet(),
      );

      expect(second.totalCoins, equals(0));
      expect(second.awards, isEmpty);
    });

    test('awards streak milestones 3, 7, 14, 30 once each', () {
      final res = evaluateHealthyMinimumRewards(
        profile: testProfileReduction,
        consumedKcal: 0,
        consumedProtein: 0,
        consumedCarbs: 0,
        consumedFat: 0,
        consumedWaterMl: 0,
        currentStreak: 30,
        dateKey: '2026-12-05',
        alreadyAwardedKeys: const {'streak_3'},
      );

      // 7 (+80) + 14 (+180) + 30 (+400) = 660 (streak_3 already awarded)
      expect(res.totalCoins, equals(660));
      expect(
        res.awards.map((a) => a.key).toSet(),
        equals({'streak_7', 'streak_14', 'streak_30'}),
      );
    });
  });

  group('ChibiNotifier wallet, unlocks, accessories & snacks', () {
    test('starts with 100 coins and Maja, buys companions, wearables and snacks',
        () async {
      final notifier = ChibiNotifier();
      expect(notifier.state.coins, equals(100));
      expect(notifier.state.activeChibiId, equals('chibi_maja'));
      expect(notifier.state.unlockedChibiIds, contains('chibi_maja'));

      // Cannot buy Kacper (180) with 100 starter coins
      final failBuy = await notifier.buyChibi('chibi_kacper');
      expect(failBuy, isFalse);

      // Earn coins and buy Kacper
      await notifier.addBonusCoins(amount: 100, reason: 'Test bonus');
      expect(notifier.state.coins, equals(200));
      final okBuy = await notifier.buyChibi('chibi_kacper');
      expect(okBuy, isTrue);
      expect(notifier.state.coins, equals(20));
      expect(notifier.state.unlockedChibiIds, contains('chibi_kacper'));
      expect(notifier.state.activeChibiId, equals('chibi_kacper'));

      // Grant more coins and test wearable + snack
      await notifier.addBonusCoins(amount: 150, reason: 'Macro bonus');
      final boughtAcc = await notifier.buyOrUseAccessory('acc_dumbbells');
      expect(boughtAcc, isTrue);
      expect(notifier.state.ownedAccessoryIds, contains('acc_dumbbells'));
      expect(
        notifier.state.equippedBySlot[ChibiAccessorySlot.companionItem.name],
        equals('acc_dumbbells'),
      );

      // Toggle off wearable
      await notifier.toggleEquipAccessory('acc_dumbbells');
      expect(
        notifier.state.equippedBySlot[ChibiAccessorySlot.companionItem.name],
        isNull,
      );

      // Consumable snack appends reaction message in active Chibi chat
      final beforeCoins = notifier.state.coins;
      final snackOk = await notifier.buyOrUseAccessory('snack_shake');
      expect(snackOk, isTrue);
      expect(notifier.state.coins, equals(beforeCoins - 25));
      expect(notifier.state.lastCelebration?.isSnack, isTrue);
      expect(notifier.state.messagesForChibi('chibi_kacper'), isNotEmpty);

      // Secret code 'stulejarz' unlocks Marin without coins and maps all 6 moods
      final invalidCode = await notifier.redeemSecretCode('zly_kod');
      expect(invalidCode.valid, isFalse);

      final marinUnlock = await notifier.redeemSecretCode('  StUlEjArZ  ');
      expect(marinUnlock.valid, isTrue);
      expect(marinUnlock.alreadyUnlocked, isFalse);
      expect(marinUnlock.companion?.id, equals('chibi_marin'));
      expect(notifier.state.activeChibiId, equals('chibi_marin'));
      expect(notifier.state.unlockedChibiIds, contains('chibi_marin'));

      final marin = findChibiById('chibi_marin');
      expect(marin.assetForMood(ChibiMood.happy), contains('marin_happy.png'));
      expect(marin.assetForMood(ChibiMood.shocked), contains('marin_shocked.png'));
      expect(marin.assetForMood(ChibiMood.shy), contains('marin_shy.png'));
      expect(marin.assetForMood(ChibiMood.wink), contains('marin_wink.png'));
      expect(marin.assetForMood(ChibiMood.wave), contains('marin_wave.png'));
      expect(marin.assetForMood(ChibiMood.walk), contains('marin_walk.png'));
    });
  });

  group('AiMealService.buildChibiSystemPrompt', () {
    test('includes unique persona style, nutrition context and off-topic rule',
        () {
      final roksana = findChibiById('chibi_roksana');
      final prompt = AiMealService.buildChibiSystemPrompt(
        chibi: roksana,
        dailyNutritionContext: 'Pozostało 450 kcal, 30g białka.',
      );

      expect(prompt, contains('Roksana'));
      expect(prompt, contains('tsundere'));
      expect(prompt, contains('Pozostało 450 kcal, 30g białka.'));
      expect(prompt, contains('OBOWIĄZKOWA ODMOWA POZA TEMATEM'));
      expect(prompt, contains(roksana.offTopicRefusalSample));
    });
  });

  group('Chibi UI widget tests', () {
    testWidgets('ChibiShopScreen renders characters, pets and accessories tabs',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(500, 950));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            chibiProvider.overrideWith(
              (_) => ChibiNotifier(persistToStorage: false),
            ),
          ],
          child: const MaterialApp(home: ChibiShopScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Sklep Pomocników Chibi'), findsOneWidget);
      expect(find.textContaining('Postacie (5)'), findsOneWidget);
      expect(find.textContaining('Zwierzaki (3)'), findsOneWidget);
      expect(find.textContaining('Dodatki (10)'), findsOneWidget);
      expect(find.text('Maja'), findsWidgets);
      expect(find.text('Kacper'), findsOneWidget);
      expect(find.text('Marin'), findsNothing);

      // Visible Code button unlocks secret Marin and switches active card
      await tester.tap(find.byKey(const Key('secret_code_button')));
      await tester.pumpAndSettle();
      expect(find.text('Sekretny kod'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'stulejarz');
      await tester.tap(find.text('Odblokuj'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Postacie (6)'), findsOneWidget);
      expect(find.text('Marin'), findsWidgets);

      // Scroll Postacie ListView down to reveal unlocked Marin card & Sekret badge
      await tester.scrollUntilVisible(
        find.text('Sekret'),
        200,
        scrollable: find.descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        ).first,
      );
      expect(find.text('Sekret'), findsOneWidget);
    });

    testWidgets('ChibiChatSheet renders header, quick prompts and message box',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(500, 900));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            chibiProvider.overrideWith(
              (_) => ChibiNotifier(persistToStorage: false),
            ),
          ],
          child: const MaterialApp(
            home: Scaffold(body: ChibiChatSheet()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Maja'), findsOneWidget);
      expect(find.text('Co zjeść za brakujące makro?'), findsOneWidget);
      expect(find.text('Sklep'), findsOneWidget);
      expect(find.byType(TextField), findsOneWidget);
    });

    testWidgets(
        'FloatingChibiOverlay animates, drags smoothly and opens chat on tap',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(500, 900));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            chibiProvider.overrideWith(
              (_) => ChibiNotifier(persistToStorage: false),
            ),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: FloatingChibiOverlay(
                enableContinuousAnimations: true,
                child: Center(child: Text('Ekran główny')),
              ),
            ),
          ),
        ),
      );

      await tester.pump(const Duration(milliseconds: 500));
      final chibiFinder = find.byKey(const Key('floating_chibi_widget'));
      expect(chibiFinder, findsOneWidget);

      // Drag across screen toward left edge
      await tester.drag(chibiFinder, const Offset(-300, -120));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
      expect(chibiFinder, findsOneWidget);

      // Tap opens ChibiChatSheet
      await tester.tap(chibiFinder);
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('Co zjeść za brakujące makro?'), findsOneWidget);
    });
  });
}
