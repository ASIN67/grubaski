import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/models.dart';
import '../providers/diary_provider.dart';
import '../providers/user_profile_provider.dart';
import '../providers/weight_provider.dart';
import '../repositories/diary_repository.dart';
import '../utils/app_colors.dart';
import '../utils/date_formatter.dart';
import '../utils/nutrition_calculator.dart';

/// Immutable result computed by [AdaptiveCoachView.calculateRecommendation].
class AdaptiveCoachRecommendation {
  final double avgDailyIntake;
  final int daysWithData;
  final int windowDays;
  final bool hasEnoughCalorieData;
  final bool hasEnoughWeightData;
  final double calculatedTdee;
  final double weeklyPace;
  final int recommendedKcal;
  final int calorieDelta;
  final String adviceExplanation;

  const AdaptiveCoachRecommendation({
    required this.avgDailyIntake,
    required this.daysWithData,
    required this.windowDays,
    required this.hasEnoughCalorieData,
    required this.hasEnoughWeightData,
    required this.calculatedTdee,
    required this.weeklyPace,
    required this.recommendedKcal,
    required this.calorieDelta,
    required this.adviceExplanation,
  });
}

class AdaptiveCoachView extends ConsumerStatefulWidget {
  const AdaptiveCoachView({super.key});

  /// Tolerance around target weekly weight change (kg/week) within which
  /// the current calorie target is considered on-plan.
  static const double _paceToleranceKg = 0.15;

  /// Maximum single-week calorie target adjustment relative to current goal.
  static const int _maxWeeklyStepKcal = 250;

  /// Minimum number of complete past diary days required before computing
  /// empirical intake & TDEE.
  static const int _minCompleteDays = 3;

  /// Computes adaptive TDEE, average completed-day intake, weight pace, and
  /// weekly calorie target recommendation.
  static AdaptiveCoachRecommendation calculateRecommendation({
    required UserProfile profile,
    required List<WeightEntry> weightEntries,
    required DiaryRepository diaryRepo,
    DateTime? nowOverride,
  }) {
    final now = nowOverride ?? DateTime.now();
    final today = DateUtils.dateOnly(now);

    final sortedWeights = List<WeightEntry>.from(weightEntries)
      ..sort((a, b) => b.date.compareTo(a.date));

    // Theoretical Mifflin-St Jeor TDEE serves as baseline & outlier safeguard.
    final referenceWeightKg = sortedWeights.isNotEmpty
        ? sortedWeights.first.weightKg
        : profile.startWeightKg;
    final theoreticalTdee = NutritionCalculator.calculate(
      gender: profile.gender,
      age: profile.age,
      weightKg: referenceWeightKg,
      heightCm: profile.heightCm,
      activityLevel: profile.activityLevel,
      goal: profile.goal,
      targetWeightKg: profile.targetWeightKg,
      weeklyPaceKg: profile.weeklyPaceKg,
    ).tdee.toDouble();

    // Gather weight entries from the past 14 days (newest first).
    final recentWeights = sortedWeights.where((w) {
      final diff = today.difference(DateUtils.dateOnly(w.date)).inDays;
      return diff >= 0 && diff <= 14;
    }).toList();

    // Analyze weight change (require >= 5 calendar days span to limit water-weight noise).
    double weightDelta = 0.0;
    int daysBetweenWeights = 0;
    bool hasEnoughWeightData = false;

    if (recentWeights.length >= 2) {
      final newest = recentWeights.first;
      final oldest = recentWeights.last;
      daysBetweenWeights = DateUtils.dateOnly(newest.date)
          .difference(DateUtils.dateOnly(oldest.date))
          .inDays;
      if (daysBetweenWeights >= 5) {
        hasEnoughWeightData = true;
        weightDelta = newest.weightKg - oldest.weightKg;
      }
    }

    // Only average completed past days (i = 1..windowDays, never partial "today"),
    // and skip clearly incomplete log days so half-logged days cannot tank TDEE.
    final int windowDays =
        hasEnoughWeightData ? daysBetweenWeights.clamp(7, 14) : 14;
    final double minCompleteDayKcal =
        math.max(800.0, profile.dailyCaloriesGoal * 0.5);

    double totalCalories = 0;
    int daysWithData = 0;
    for (int i = 1; i <= windowDays; i++) {
      final d = today.subtract(Duration(days: i));
      final k = DateFormatter.toDateKey(d);
      final entries = diaryRepo.getEntriesForDateKey(k);
      if (entries.isEmpty) continue;
      final sum = entries.fold<double>(0, (prev, e) => prev + e.calories);
      if (sum >= minCompleteDayKcal) {
        totalCalories += sum;
        daysWithData++;
      }
    }

    final bool hasEnoughCalorieData = daysWithData >= _minCompleteDays;
    final double avgDailyIntake = daysWithData > 0
        ? (totalCalories / daysWithData)
        : profile.dailyCaloriesGoal.toDouble();

    // Empirical TDEE calculation anchored to theoretical TDEE.
    double calculatedTdee = theoreticalTdee.clamp(1200.0, 4800.0);
    if (hasEnoughWeightData && hasEnoughCalorieData) {
      final double dailyCaloricBalance =
          (weightDelta * 7700.0) / daysBetweenWeights;
      final double rawObservedTdee = avgDailyIntake - dailyCaloricBalance;
      final double minPlausibleTdee =
          math.max(1200.0, theoreticalTdee * 0.75);
      final double maxPlausibleTdee =
          math.min(4800.0, theoreticalTdee * 1.35);
      final double clampedObservedTdee =
          rawObservedTdee.clamp(minPlausibleTdee, maxPlausibleTdee);

      // Blend with theoretical TDEE on shorter spans (< 10 days) to damp
      // glycogen/sodium scale noise; full observed weight once span >= 10 days.
      final double confidence = (daysBetweenWeights / 10.0).clamp(0.5, 1.0);
      calculatedTdee =
          theoreticalTdee * (1.0 - confidence) + clampedObservedTdee * confidence;
    }

    final double weeklyPace =
        hasEnoughWeightData ? (weightDelta / daysBetweenWeights) * 7.0 : 0.0;

    final int currentGoal = profile.dailyCaloriesGoal;
    int recommendedKcal = currentGoal;
    String adviceExplanation;

    if (!hasEnoughWeightData) {
      adviceExplanation =
          'Potrzeba min. 5 dni odstępu między pomiarami wagi (z ost. 14 dni), aby wiarygodnie wyliczyć tempo i skorygować kalorie.';
    } else if (!hasEnoughCalorieData) {
      adviceExplanation =
          'Potrzeba min. $_minCompleteDays pełnych, zakończonych dni wpisów w dzienniku (min. ${minCompleteDayKcal.round()} kcal/dzień, bez dnia dzisiejszego), aby wiarygodnie wyliczyć cel.';
    } else {
      recommendedKcal = _computeGoalTarget(
        profile: profile,
        currentGoal: currentGoal,
        calculatedTdee: calculatedTdee,
        weeklyPace: weeklyPace,
      );
      adviceExplanation = _buildAdviceText(
        profile: profile,
        currentGoal: currentGoal,
        recommendedKcal: recommendedKcal,
        weeklyPace: weeklyPace,
      );
    }

    final int calorieDelta = recommendedKcal - currentGoal;

    return AdaptiveCoachRecommendation(
      avgDailyIntake: avgDailyIntake,
      daysWithData: daysWithData,
      windowDays: windowDays,
      hasEnoughCalorieData: hasEnoughCalorieData,
      hasEnoughWeightData: hasEnoughWeightData,
      calculatedTdee: calculatedTdee,
      weeklyPace: weeklyPace,
      recommendedKcal: recommendedKcal,
      calorieDelta: calorieDelta,
      adviceExplanation: adviceExplanation,
    );
  }

  static int _computeGoalTarget({
    required UserProfile profile,
    required int currentGoal,
    required double calculatedTdee,
    required double weeklyPace,
  }) {
    int target;
    switch (profile.goal) {
      case WeightGoal.surplus:
        final targetPace = profile.weeklyPaceKg.clamp(0.1, 0.8);
        final targetSurplus = (targetPace * 1100.0).clamp(150.0, 880.0);
        final paceDiff = weeklyPace - targetPace;
        if (paceDiff.abs() <= _paceToleranceKg && weeklyPace >= 0.05) {
          return currentGoal.clamp(1200, 5000);
        }
        final rawTarget = (calculatedTdee + targetSurplus).round();
        // Keep adjustment monotonic with pace deviation and bounded per week.
        if (paceDiff > _paceToleranceKg) {
          target = math.min(currentGoal, rawTarget);
        } else {
          target = math.max(currentGoal, rawTarget);
        }
      case WeightGoal.reduction:
        final targetPace = profile.weeklyPaceKg.clamp(0.1, 1.0);
        final targetDeficit = (targetPace * 1100.0).clamp(200.0, 1000.0);
        final expectedPace = -targetPace;
        final paceDiff = weeklyPace - expectedPace;
        if (paceDiff.abs() <= _paceToleranceKg) {
          return currentGoal.clamp(1200, 5000);
        }
        final rawTarget = (calculatedTdee - targetDeficit).round();
        if (paceDiff < -_paceToleranceKg) {
          target = math.max(currentGoal, rawTarget);
        } else {
          target = math.min(currentGoal, rawTarget);
        }
      case WeightGoal.maintenance:
        if (weeklyPace.abs() <= _paceToleranceKg) {
          return currentGoal.clamp(1200, 5000);
        }
        final rawTarget = calculatedTdee.round();
        if (weeklyPace > _paceToleranceKg) {
          target = math.min(currentGoal, rawTarget);
        } else {
          target = math.max(currentGoal, rawTarget);
        }
    }

    return target
        .clamp(currentGoal - _maxWeeklyStepKcal, currentGoal + _maxWeeklyStepKcal)
        .clamp(1200, 5000);
  }

  static String _buildAdviceText({
    required UserProfile profile,
    required int currentGoal,
    required int recommendedKcal,
    required double weeklyPace,
  }) {
    final paceFormatted =
        '${weeklyPace > 0 ? '+' : ''}${weeklyPace.toStringAsFixed(2)}';
    switch (profile.goal) {
      case WeightGoal.surplus:
        final targetPace = profile.weeklyPaceKg.clamp(0.1, 0.8);
        if (recommendedKcal == currentGoal) {
          return 'Optymalne tempo budowy masy ($paceFormatted kg/tydz., plan: +${targetPace.toStringAsFixed(2)} kg/tydz.)! Obecny cel kaloryczny działa zgodnie z planem.';
        }
        if (recommendedKcal < currentGoal) {
          return 'Waga rośnie szybciej niż planowane +${targetPace.toStringAsFixed(2)} kg/tydz. ($paceFormatted kg/tydz.). Lekko korygujemy nadwyżkę, by budować czystą masę mięśniową.';
        }
        return 'Waga rośnie wolniej niż planowane +${targetPace.toStringAsFixed(2)} kg/tydz. ($paceFormatted kg/tydz.). Zwiększamy kalorie, aby wspierać przyrost masy.';
      case WeightGoal.reduction:
        final expectedPace = -profile.weeklyPaceKg.clamp(0.1, 1.0);
        if (recommendedKcal == currentGoal) {
          return 'Świetne tempo redukcji ($paceFormatted kg/tydz., plan: ${expectedPace.toStringAsFixed(2)} kg/tydz.)! Twój metabolizm pracuje stabilnie.';
        }
        if (recommendedKcal > currentGoal) {
          return 'Chudniesz szybciej niż planowane ${expectedPace.toStringAsFixed(2)} kg/tydz. ($paceFormatted kg/tydz.). Zwiększamy kalorie, aby chronić mięśnie i energię.';
        }
        return 'Tempo redukcji ($paceFormatted kg/tydz.) jest wolniejsze od planu (${expectedPace.toStringAsFixed(2)} kg/tydz.). Sugerujemy lekkie obniżenie kalorii.';
      case WeightGoal.maintenance:
        if (recommendedKcal == currentGoal) {
          return 'Utrzymanie wagi ($paceFormatted kg/tydz.): Twój obecny cel idealnie równoważy wydatek energetyczny.';
        }
        if (recommendedKcal < currentGoal) {
          return 'Waga lekko rośnie ($paceFormatted kg/tydz.). Obniżamy cel w stronę wyliczonego TDEE, aby ją ustabilizować.';
        }
        return 'Waga lekko spada ($paceFormatted kg/tydz.). Zwiększamy cel w stronę wyliczonego TDEE, aby ją ustabilizować.';
    }
  }

  @override
  ConsumerState<AdaptiveCoachView> createState() => _AdaptiveCoachViewState();
}

class _AdaptiveCoachViewState extends ConsumerState<AdaptiveCoachView> {
  bool _isApplying = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final profile = ref.watch(userProfileProvider);
    final weightEntries = ref.watch(weightProvider);
    final diaryRepo = ref.watch(diaryRepositoryProvider);

    if (profile == null) {
      return const Center(child: Text('Skonfiguruj najpierw swój profil.'));
    }

    final recommendation = AdaptiveCoachView.calculateRecommendation(
      profile: profile,
      weightEntries: weightEntries,
      diaryRepo: diaryRepo,
    );

    final avgDailyIntake = recommendation.avgDailyIntake;
    final daysWithData = recommendation.daysWithData;
    final hasEnoughCalorieData = recommendation.hasEnoughCalorieData;
    final hasEnoughWeightData = recommendation.hasEnoughWeightData;
    final calculatedTdee = recommendation.calculatedTdee;
    final weeklyPace = recommendation.weeklyPace;
    final recommendedKcal = recommendation.recommendedKcal;
    final calorieDelta = recommendation.calorieDelta;
    final adviceExplanation = recommendation.adviceExplanation;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 80),
      children: [
        // Hero Coach Card
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF064E3B), Color(0xFF047857)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF047857).withOpacity(0.3),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.15),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.psychology_rounded,
                      color: Colors.white,
                      size: 28,
                    ),
                  ),
                  const SizedBox(width: 14),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Adaptacyjny Coach Kalorii',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Algorytm Dynamicznego TDEE',
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      profile.goal.displayName.split(' ')[0],
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Text(
                'Twój rzeczywisty metabolizm (TDEE):',
                style: TextStyle(
                  color: Colors.white.withOpacity(0.85),
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 4),
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 6,
                children: [
                  Text(
                    '${calculatedTdee.round()}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 32,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const Text(
                    'kcal / dzień',
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Key stats tiles
        Row(
          children: [
            Expanded(
              child: _buildMetricTile(
                title: 'Średnie spożycie',
                value: hasEnoughCalorieData || daysWithData > 0
                    ? '${avgDailyIntake.round()} kcal'
                    : 'Brak danych',
                subtitle: hasEnoughCalorieData
                    ? 'z $daysWithData pełnych dni'
                    : 'wymagane min. ${AdaptiveCoachView._minCompleteDays} pełne dni',
                color: AppColors.primaryGreen,
                theme: theme,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _buildMetricTile(
                title: 'Tempo wagi',
                value: hasEnoughWeightData
                    ? '${weeklyPace > 0 ? '+' : ''}${weeklyPace.toStringAsFixed(2)} kg'
                    : 'Brak danych',
                subtitle: 'na tydzień',
                color: weeklyPace <= 0 ? AppColors.proteinBlue : AppColors.carbsAmber,
                theme: theme,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Recommendation Card
        Card(
          elevation: 0,
          color: colorScheme.surfaceContainerHighest.withOpacity(0.35),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: colorScheme.outlineVariant.withOpacity(0.6)),
          ),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.tips_and_updates_rounded, color: AppColors.carbsAmber, size: 22),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Zalecenie na kolejny tydzień',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  adviceExplanation,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    height: 1.4,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: colorScheme.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: colorScheme.outlineVariant.withOpacity(0.5)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Sugerowany dzienny cel:',
                              style: TextStyle(fontSize: 12, color: Colors.grey),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '$recommendedKcal kcal',
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w900,
                                color: colorScheme.primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: (calorieDelta >= 0 ? Colors.green : Colors.orange).withOpacity(0.15),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          calorieDelta == 0
                              ? 'Bez zmian'
                              : '${calorieDelta > 0 ? '+' : ''}$calorieDelta kcal',
                          style: TextStyle(
                            color: calorieDelta >= 0 ? Colors.green : Colors.orange,
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),

                // Apply Button
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primaryGreen,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    minimumSize: const Size(double.infinity, 50),
                  ),
                  icon: _isApplying
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.check_circle_rounded),
                  label: Text(
                    _isApplying
                        ? 'Zapisywanie...'
                        : 'Zastosuj zalecany cel ($recommendedKcal kcal)',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                  onPressed: _isApplying || calorieDelta == 0
                      ? null
                      : () async {
                          setState(() => _isApplying = true);
                          final messenger = ScaffoldMessenger.of(context);
                          try {
                            await ref
                                .read(userProfileProvider.notifier)
                                .applyRecommendedCalorieTarget(recommendedKcal);
                            if (mounted) {
                              messenger.showSnackBar(
                                SnackBar(
                                  backgroundColor: AppColors.primaryGreenDark,
                                  content: Text(
                                    'Zaktualizowano dzienny cel kalorii do $recommendedKcal kcal!',
                                  ),
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                            }
                          } catch (e) {
                            if (mounted) {
                              messenger.showSnackBar(
                                SnackBar(
                                  backgroundColor: Colors.redAccent,
                                  content: Text('Błąd zapisu profilu: $e'),
                                ),
                              );
                            }
                          } finally {
                            if (mounted) {
                              setState(() => _isApplying = false);
                            }
                          }
                        },
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),

        // How it works card
        Card(
          elevation: 0,
          color: colorScheme.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: colorScheme.outlineVariant.withOpacity(0.4)),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.info_outline_rounded, size: 18, color: Colors.grey),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Jak działa Adaptacyjny Coach?',
                        style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Zamiast zgadywać z kalkulatorów internetowych, algorytm mierzy Twój prawdziwy metabolizm. Jeśli chudniesz szybciej lub wolniej niż planowane tempo, Coach automatycznie koryguje zapotrzebowanie.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMetricTile({
    required String title,
    required String value,
    required String subtitle,
    required Color color,
    required ThemeData theme,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withOpacity(0.3),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.colorScheme.outlineVariant.withOpacity(0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 12,
              color: theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            style: const TextStyle(
              fontSize: 11,
              color: Colors.grey,
            ),
          ),
        ],
      ),
    );
  }
}
