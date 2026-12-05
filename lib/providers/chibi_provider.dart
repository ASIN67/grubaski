import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive/hive.dart';
import 'package:uuid/uuid.dart';

import '../data/chibi_catalog.dart';
import '../models/chibi_models.dart';
import '../models/models.dart';
import '../services/ai_meal_service.dart';
import '../services/hive_service.dart';
import '../utils/date_formatter.dart';
import 'diary_provider.dart';

/// Result returned by [evaluateHealthyMinimumRewards].
class CoinRewardEvaluation {
  final int totalCoins;
  final List<({String key, int amount, String reason})> awards;

  const CoinRewardEvaluation({
    required this.totalCoins,
    required this.awards,
  });
}

/// Evaluates newly earned coin rewards once per calendar date / streak milestone
/// only after healthy daily intake minimums are reached.
CoinRewardEvaluation evaluateHealthyMinimumRewards({
  required UserProfile profile,
  required double consumedKcal,
  required double consumedProtein,
  required double consumedCarbs,
  required double consumedFat,
  required int consumedWaterMl,
  required int currentStreak,
  required String dateKey,
  required Set<String> alreadyAwardedKeys,
}) {
  final awards = <({String key, int amount, String reason})>[];
  final targetKcal = profile.dailyCaloriesGoal.toDouble();

  bool isCalorieGoalMet = false;
  if (targetKcal > 0) {
    switch (profile.goal) {
      case WeightGoal.maintenance:
        isCalorieGoalMet =
            consumedKcal >= targetKcal * 0.85 && consumedKcal <= targetKcal * 1.10;
      case WeightGoal.reduction:
        // Require at least 85% of goal so early-morning partial days do not award coins.
        isCalorieGoalMet =
            consumedKcal >= targetKcal * 0.85 && consumedKcal <= targetKcal + 100.0;
      case WeightGoal.surplus:
        isCalorieGoalMet = consumedKcal >= targetKcal * 0.90;
    }
  }

  final calKey = 'cal_$dateKey';
  if (isCalorieGoalMet && !alreadyAwardedKeys.contains(calKey)) {
    awards.add((key: calKey, amount: 20, reason: 'Cel kalorii dnia ($dateKey)'));
  }

  bool isMacroGoalMet = false;
  if (profile.proteinGoalGrams > 0 &&
      profile.carbsGoalGrams > 0 &&
      profile.fatGoalGrams > 0) {
    isMacroGoalMet = consumedProtein >= profile.proteinGoalGrams * 0.90 &&
        consumedCarbs >= profile.carbsGoalGrams * 0.75 &&
        consumedCarbs <= profile.carbsGoalGrams * 1.20 &&
        consumedFat >= profile.fatGoalGrams * 0.70 &&
        consumedFat <= profile.fatGoalGrams * 1.25;
  }

  final macroKey = 'macro_$dateKey';
  if (isMacroGoalMet && !alreadyAwardedKeys.contains(macroKey)) {
    awards.add((key: macroKey, amount: 25, reason: 'Cel makro dnia ($dateKey)'));
  }

  final perfectKey = 'perfect_$dateKey';
  final calNowOrPreviouslyMet =
      isCalorieGoalMet || alreadyAwardedKeys.contains(calKey);
  final macroNowOrPreviouslyMet =
      isMacroGoalMet || alreadyAwardedKeys.contains(macroKey);
  if (calNowOrPreviouslyMet &&
      macroNowOrPreviouslyMet &&
      !alreadyAwardedKeys.contains(perfectKey)) {
    awards.add(
      (key: perfectKey, amount: 15, reason: 'Bonus: Perfekcyjny Dzień ($dateKey)'),
    );
  }

  final waterKey = 'water_$dateKey';
  if (profile.waterGoalMl > 0 &&
      consumedWaterMl >= profile.waterGoalMl &&
      !alreadyAwardedKeys.contains(waterKey)) {
    awards.add((key: waterKey, amount: 10, reason: 'Cel nawodnienia ($dateKey)'));
  }

  // Evaluate streak milestones: 3, 7, 14, 30, then every +30 days (60, 90, ...).
  const fixedMilestones = <int, int>{
    3: 30,
    7: 80,
    14: 180,
    30: 400,
  };
  for (final entry in fixedMilestones.entries) {
    final milestone = entry.key;
    final key = 'streak_$milestone';
    if (currentStreak >= milestone && !alreadyAwardedKeys.contains(key)) {
      awards.add((
        key: key,
        amount: entry.value,
        reason: 'Passa $milestone dni z rzędu',
      ));
    }
  }
  for (int m = 60; m <= currentStreak; m += 30) {
    final key = 'streak_$m';
    if (!alreadyAwardedKeys.contains(key)) {
      awards.add((
        key: key,
        amount: 400,
        reason: 'Passa $m dni z rzędu',
      ));
    }
  }

  final total = awards.fold<int>(0, (sum, item) => sum + item.amount);
  return CoinRewardEvaluation(totalCoins: total, awards: awards);
}

/// StateNotifier managing Chibi coins, companions, accessories, overlay settings, and AI chat history.
class ChibiNotifier extends StateNotifier<ChibiWalletState> {
  static const String storageKey = 'chibi_companion_state_v1';
  static const String secretMarinCode = 'stulejarz';
  static const Uuid _uuid = Uuid();

  final bool persistToStorage;

  ChibiNotifier({this.persistToStorage = true})
      : super(persistToStorage ? _loadInitialState() : const ChibiWalletState());

  static ChibiWalletState _loadInitialState() {
    if (!Hive.isBoxOpen(HiveService.settingsBoxName)) {
      return const ChibiWalletState();
    }
    try {
      final raw = HiveService.instance.settingsBox.get(storageKey);
      if (raw is String && raw.trim().isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          return ChibiWalletState.fromJson(decoded);
        }
        if (decoded is Map) {
          return ChibiWalletState.fromJson(Map<String, dynamic>.from(decoded));
        }
      } else if (raw is Map) {
        return ChibiWalletState.fromJson(Map<String, dynamic>.from(raw));
      }
    } catch (_) {}
    return const ChibiWalletState();
  }

  Future<void> _persist(ChibiWalletState nextState) async {
    state = nextState;
    if (!persistToStorage || !Hive.isBoxOpen(HiveService.settingsBoxName)) {
      return;
    }
    try {
      await HiveService.instance.settingsBox.put(
        storageKey,
        jsonEncode(nextState.toJson()),
      );
      await HiveService.instance.settingsBox.put(
        'user_app_state_updated_at',
        DateTime.now().toUtc().toIso8601String(),
      );
    } catch (_) {}
  }

  /// Grants newly unlocked daily calorie, macro, water, and streak rewards for today.
  Future<CoinRewardEvaluation> evaluateAndGrantTodayRewards({
    required UserProfile? profile,
    required DiaryState diary,
    required DailyWaterLog water,
    required StreakInfo streak,
    DateTime? nowOverride,
  }) async {
    if (profile == null) {
      return const CoinRewardEvaluation(totalCoins: 0, awards: []);
    }

    final todayKey = DateFormatter.toDateKey(nowOverride ?? DateTime.now());
    if (diary.dateKey != todayKey) {
      return const CoinRewardEvaluation(totalCoins: 0, awards: []);
    }

    final waterAmount = water.dateKey == todayKey ? water.amountMl : 0;

    final evaluation = evaluateHealthyMinimumRewards(
      profile: profile,
      consumedKcal: diary.totalCalories,
      consumedProtein: diary.totalProtein,
      consumedCarbs: diary.totalCarbs,
      consumedFat: diary.totalFat,
      consumedWaterMl: waterAmount,
      currentStreak: streak.currentStreak,
      dateKey: todayKey,
      alreadyAwardedKeys: state.awardedRewardKeys,
    );

    if (evaluation.awards.isEmpty) {
      return evaluation;
    }

    final now = nowOverride ?? DateTime.now();
    final updatedKeys = Set<String>.from(state.awardedRewardKeys)
      ..addAll(evaluation.awards.map((a) => a.key));

    final newTransactions = evaluation.awards
        .map(
          (a) => CoinTransaction(
            id: _uuid.v4(),
            amount: a.amount,
            reason: a.reason,
            dateKey: todayKey,
            timestamp: now,
          ),
        )
        .toList()
        .reversed;

    final updatedHistory = [
      ...newTransactions,
      ...state.history,
    ].take(ChibiWalletState.maxHistoryEntries).toList();

    final summaryText = evaluation.awards.length == 1
        ? '+${evaluation.totalCoins} monet: ${evaluation.awards.first.reason}!'
        : '+${evaluation.totalCoins} monet za dzisiejsze cele!';

    await _persist(
      state.copyWith(
        coins: state.coins + evaluation.totalCoins,
        awardedRewardKeys: updatedKeys,
        history: updatedHistory,
        lastCelebration: ChibiCelebrationEvent(
          id: _uuid.v4(),
          message: summaryText,
          coinsDelta: evaluation.totalCoins,
          emoji: '🪙',
        ),
      ),
    );

    return evaluation;
  }

  /// Grants coins manually (primarily for tests or future bonus events).
  Future<void> addBonusCoins({
    required int amount,
    required String reason,
    String? dateKey,
  }) async {
    if (amount <= 0) return;
    final now = DateTime.now();
    final tx = CoinTransaction(
      id: _uuid.v4(),
      amount: amount,
      reason: reason,
      dateKey: dateKey ?? DateFormatter.toDateKey(now),
      timestamp: now,
    );
    await _persist(
      state.copyWith(
        coins: state.coins + amount,
        history: [tx, ...state.history]
            .take(ChibiWalletState.maxHistoryEntries)
            .toList(),
        lastCelebration: ChibiCelebrationEvent(
          id: _uuid.v4(),
          message: '+$amount monet: $reason',
          coinsDelta: amount,
          emoji: '🪙',
        ),
      ),
    );
  }

  /// Purchases and equips an unlockable Chibi companion. Returns false if unaffordable.
  Future<bool> buyChibi(String chibiId) async {
    final chibi = findChibiById(chibiId);
    if (chibi.id != chibiId) return false;

    if (state.unlockedChibiIds.contains(chibiId)) {
      await selectChibi(chibiId);
      return true;
    }

    if (state.coins < chibi.priceCoins) {
      return false;
    }

    final now = DateTime.now();
    final unlocked = Set<String>.from(state.unlockedChibiIds)..add(chibiId);
    final tx = CoinTransaction(
      id: _uuid.v4(),
      amount: -chibi.priceCoins,
      reason: 'Odblokowano: ${chibi.name}',
      dateKey: DateFormatter.toDateKey(now),
      timestamp: now,
    );

    await _persist(
      state.copyWith(
        coins: state.coins - chibi.priceCoins,
        unlockedChibiIds: unlocked,
        activeChibiId: chibiId,
        history: [tx, ...state.history]
            .take(ChibiWalletState.maxHistoryEntries)
            .toList(),
        lastCelebration: ChibiCelebrationEvent(
          id: _uuid.v4(),
          message: 'Dołączył(a): ${chibi.name}!',
          coinsDelta: -chibi.priceCoins,
          emoji: '🎉',
        ),
      ),
    );
    return true;
  }

  /// Redeems a secret unlock code (case-insensitive) and activates the hidden Chibi.
  Future<({bool valid, bool alreadyUnlocked, ChibiCompanion? companion})>
      redeemSecretCode(String rawCode) async {
    final normalized = rawCode.trim().toLowerCase();
    if (normalized != secretMarinCode) {
      return (valid: false, alreadyUnlocked: false, companion: null);
    }

    const secretId = 'chibi_marin';
    final marin = findChibiById(secretId);
    final alreadyUnlocked = state.unlockedChibiIds.contains(secretId);
    final unlocked = Set<String>.from(state.unlockedChibiIds)..add(secretId);

    final updatedHistory = alreadyUnlocked
        ? state.history
        : [
            CoinTransaction(
              id: _uuid.v4(),
              amount: 0,
              reason: 'Odblokowano sekretnym kodem: ${marin.name} 💖',
              dateKey: DateFormatter.toDateKey(DateTime.now()),
              timestamp: DateTime.now(),
            ),
            ...state.history,
          ].take(ChibiWalletState.maxHistoryEntries).toList();

    await _persist(
      state.copyWith(
        unlockedChibiIds: unlocked,
        activeChibiId: secretId,
        history: updatedHistory,
        lastCelebration: ChibiCelebrationEvent(
          id: _uuid.v4(),
          message: alreadyUnlocked
              ? 'Marin: Już tu jestem, mój grzeczny chłopczyku 😉'
              : 'Odblokowano sekret: Marin Kitagawa 💖',
          coinsDelta: 0,
          emoji: '💖',
        ),
      ),
    );

    return (valid: true, alreadyUnlocked: alreadyUnlocked, companion: marin);
  }

  /// Switches the active Chibi to an already unlocked companion.
  Future<void> selectChibi(String chibiId) async {
    if (!state.unlockedChibiIds.contains(chibiId)) return;
    if (state.activeChibiId == chibiId) return;
    final chibi = findChibiById(chibiId);
    await _persist(
      state.copyWith(
        activeChibiId: chibiId,
        lastCelebration: ChibiCelebrationEvent(
          id: _uuid.v4(),
          message: '${chibi.name}: Cześć! Działamy razem!',
          coinsDelta: 0,
          emoji: '💫',
        ),
      ),
    );
  }

  /// Buys a wearable accessory (and equips it) or treats the active Chibi with a snack.
  Future<bool> buyOrUseAccessory(String accessoryId) async {
    final accessory = findAccessoryById(accessoryId);
    if (accessory == null) return false;

    if (!accessory.isConsumableSnack &&
        state.ownedAccessoryIds.contains(accessoryId)) {
      await toggleEquipAccessory(accessoryId);
      return true;
    }

    if (state.coins < accessory.priceCoins) {
      return false;
    }

    final now = DateTime.now();
    final activeChibi = findChibiById(state.activeChibiId);
    final tx = CoinTransaction(
      id: _uuid.v4(),
      amount: -accessory.priceCoins,
      reason: accessory.isConsumableSnack
          ? 'Smakołyk dla ${activeChibi.name}: ${accessory.name}'
          : 'Dodatek: ${accessory.name}',
      dateKey: DateFormatter.toDateKey(now),
      timestamp: now,
    );

    final updatedHistory = [tx, ...state.history]
        .take(ChibiWalletState.maxHistoryEntries)
        .toList();

    if (accessory.isConsumableSnack) {
      final reactions = activeChibi.snackReactions;
      final reactionText = reactions.isNotEmpty
          ? reactions[math.Random().nextInt(reactions.length)]
          : 'Mniam! Dziękuję za ${accessory.name}!';

      final updatedChats = Map<String, List<ChibiChatMessage>>.from(
        state.chatHistoryByChibi,
      );
      final currentThread = List<ChibiChatMessage>.from(
        updatedChats[activeChibi.id] ?? const [],
      );
      currentThread.add(
        ChibiChatMessage(
          id: _uuid.v4(),
          isUser: false,
          text: '${accessory.emoji} $reactionText',
          timestamp: now,
          chibiId: activeChibi.id,
        ),
      );
      if (currentThread.length > ChibiWalletState.maxChatMessagesPerChibi) {
        currentThread.removeRange(
          0,
          currentThread.length - ChibiWalletState.maxChatMessagesPerChibi,
        );
      }
      updatedChats[activeChibi.id] = currentThread;

      await _persist(
        state.copyWith(
          coins: state.coins - accessory.priceCoins,
          history: updatedHistory,
          chatHistoryByChibi: updatedChats,
          lastCelebration: ChibiCelebrationEvent(
            id: _uuid.v4(),
            message: reactionText,
            coinsDelta: -accessory.priceCoins,
            emoji: accessory.emoji,
            isSnack: true,
          ),
        ),
      );
      return true;
    }

    final owned = Set<String>.from(state.ownedAccessoryIds)..add(accessoryId);
    final equipped = Map<String, String>.from(state.equippedBySlot);
    if (accessory.slot != null) {
      equipped[accessory.slot!.name] = accessoryId;
    }

    await _persist(
      state.copyWith(
        coins: state.coins - accessory.priceCoins,
        ownedAccessoryIds: owned,
        equippedBySlot: equipped,
        history: updatedHistory,
        lastCelebration: ChibiCelebrationEvent(
          id: _uuid.v4(),
          message: 'Założono: ${accessory.name} ${accessory.emoji}',
          coinsDelta: -accessory.priceCoins,
          emoji: accessory.emoji,
        ),
      ),
    );
    return true;
  }

  /// Toggles an already owned wearable accessory in its equipment slot.
  Future<void> toggleEquipAccessory(String accessoryId) async {
    final accessory = findAccessoryById(accessoryId);
    if (accessory == null ||
        accessory.isConsumableSnack ||
        accessory.slot == null ||
        !state.ownedAccessoryIds.contains(accessoryId)) {
      return;
    }

    final slotKey = accessory.slot!.name;
    final equipped = Map<String, String>.from(state.equippedBySlot);
    final isCurrentlyEquipped = equipped[slotKey] == accessoryId;
    if (isCurrentlyEquipped) {
      equipped.remove(slotKey);
    } else {
      equipped[slotKey] = accessoryId;
    }

    await _persist(
      state.copyWith(
        equippedBySlot: equipped,
        lastCelebration: isCurrentlyEquipped
            ? null
            : ChibiCelebrationEvent(
                id: _uuid.v4(),
                message: 'Założono: ${accessory.name} ${accessory.emoji}',
                coinsDelta: 0,
                emoji: accessory.emoji,
              ),
      ),
    );
  }

  /// Builds a concise Polish nutrition & streak summary passed as context to Gemini.
  static String buildDailyNutritionContext({
    required UserProfile? profile,
    required DiaryState diary,
    required DailyWaterLog water,
    required StreakInfo streak,
  }) {
    if (profile == null) {
      return 'Data: ${diary.dateKey}. Brak skonfigurowanego profilu celów. '
          'Zjedzono dziś: ${diary.totalCalories.round()} kcal '
          '(B: ${diary.totalProtein.toStringAsFixed(0)}g, '
          'W: ${diary.totalCarbs.toStringAsFixed(0)}g, '
          'T: ${diary.totalFat.toStringAsFixed(0)}g).';
    }

    final remainingKcal = profile.dailyCaloriesGoal - diary.totalCalories.round();
    final remainingP = profile.proteinGoalGrams - diary.totalProtein;
    final remainingC = profile.carbsGoalGrams - diary.totalCarbs;
    final remainingF = profile.fatGoalGrams - diary.totalFat;

    return 'Data dziennika: ${diary.dateKey}. '
        'Cel sylwetkowy: ${profile.goal.displayName} '
        '(waga startowa ${profile.startWeightKg.toStringAsFixed(1)} kg, cel ${profile.targetWeightKg.toStringAsFixed(1)} kg). '
        'Limit dzienny: ${profile.dailyCaloriesGoal} kcal, B ${profile.proteinGoalGrams}g, W ${profile.carbsGoalGrams}g, T ${profile.fatGoalGrams}g. '
        'Zjedzono: ${diary.totalCalories.round()} kcal, '
        'B ${diary.totalProtein.toStringAsFixed(0)}g, '
        'W ${diary.totalCarbs.toStringAsFixed(0)}g, '
        'T ${diary.totalFat.toStringAsFixed(0)}g. '
        'Pozostało do celu: $remainingKcal kcal, '
        'B ${remainingP.toStringAsFixed(0)}g, '
        'W ${remainingC.toStringAsFixed(0)}g, '
        'T ${remainingF.toStringAsFixed(0)}g. '
        'Woda: ${water.amountMl}/${profile.waterGoalMl} ml. '
        'Aktualna passa: ${streak.currentStreak} dni (rekord: ${streak.bestStreak} dni).';
  }

  /// Sends a user message to the active Chibi companion and persists the conversation.
  Future<void> sendMessage({
    required String text,
    required AiMealService aiService,
    required UserProfile? profile,
    required DiaryState diary,
    required DailyWaterLog water,
    required StreakInfo streak,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;

    final chibi = findChibiById(state.activeChibiId);
    final priorHistory = List<ChibiChatMessage>.from(
      state.chatHistoryByChibi[chibi.id] ?? const [],
    );

    final userMsg = ChibiChatMessage(
      id: _uuid.v4(),
      isUser: true,
      text: trimmed,
      timestamp: DateTime.now(),
      chibiId: chibi.id,
    );

    final afterUserThread = [...priorHistory, userMsg];
    if (afterUserThread.length > ChibiWalletState.maxChatMessagesPerChibi) {
      afterUserThread.removeRange(
        0,
        afterUserThread.length - ChibiWalletState.maxChatMessagesPerChibi,
      );
    }

    final afterUserMap = Map<String, List<ChibiChatMessage>>.from(
      state.chatHistoryByChibi,
    )..[chibi.id] = afterUserThread;

    await _persist(state.copyWith(chatHistoryByChibi: afterUserMap));

    final dailyContext = buildDailyNutritionContext(
      profile: profile,
      diary: diary,
      water: water,
      streak: streak,
    );

    final replyText = await aiService.chatWithChibi(
      chibi: chibi,
      userMessage: trimmed,
      history: priorHistory,
      dailyNutritionContext: dailyContext,
    );

    final botMsg = ChibiChatMessage(
      id: _uuid.v4(),
      isUser: false,
      text: replyText,
      timestamp: DateTime.now(),
      chibiId: chibi.id,
    );

    final finalThread = [
      ...(state.chatHistoryByChibi[chibi.id] ?? afterUserThread),
      botMsg,
    ];
    if (finalThread.length > ChibiWalletState.maxChatMessagesPerChibi) {
      finalThread.removeRange(
        0,
        finalThread.length - ChibiWalletState.maxChatMessagesPerChibi,
      );
    }

    final finalMap = Map<String, List<ChibiChatMessage>>.from(
      state.chatHistoryByChibi,
    )..[chibi.id] = finalThread;

    await _persist(state.copyWith(chatHistoryByChibi: finalMap));
  }

  /// Clears stored chat history for the currently selected Chibi companion.
  Future<void> clearActiveChat() async {
    final updated = Map<String, List<ChibiChatMessage>>.from(
      state.chatHistoryByChibi,
    )..remove(state.activeChibiId);
    await _persist(state.copyWith(chatHistoryByChibi: updated));
  }

  Future<void> setFloatingVisible(bool visible) async {
    await _persist(state.copyWith(isFloatingVisible: visible));
  }

  Future<void> setCollapsed(bool collapsed) async {
    await _persist(state.copyWith(isCollapsed: collapsed));
  }

  Future<void> updateDockPosition({
    required bool dockOnRight,
    required double verticalPositionFraction,
  }) async {
    await _persist(
      state.copyWith(
        dockOnRight: dockOnRight,
        verticalPositionFraction: verticalPositionFraction,
      ),
    );
  }

  void clearLastCelebration() {
    if (state.lastCelebration == null) return;
    state = state.copyWith(clearCelebration: true);
  }
}

/// Global Riverpod provider for the Chibi wallet, unlocks, and AI chat state.
final chibiProvider = StateNotifierProvider<ChibiNotifier, ChibiWalletState>(
  (ref) => ChibiNotifier(),
);

/// Tracks whether a Gemini AI Chibi chat response is currently in flight.
final chibiChatLoadingProvider = StateProvider<bool>((ref) => false);

/// Convenience selector returning the active [ChibiCompanion].
final activeChibiProvider = Provider<ChibiCompanion>((ref) {
  final activeId = ref.watch(chibiProvider.select((s) => s.activeChibiId));
  return findChibiById(activeId);
});
