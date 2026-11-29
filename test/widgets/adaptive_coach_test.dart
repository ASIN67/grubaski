import 'package:flutter_test/flutter_test.dart';
import 'package:grubasek/models/models.dart';
import 'package:grubasek/repositories/diary_repository.dart';
import 'package:grubasek/utils/date_formatter.dart';
import 'package:grubasek/widgets/adaptive_coach_view.dart';

class _StubDiaryRepository extends Fake implements DiaryRepository {
  final Map<String, List<MealEntry>> entriesByDate;

  _StubDiaryRepository(this.entriesByDate);

  @override
  List<MealEntry> getEntriesForDateKey(String dateKey) {
    return entriesByDate[dateKey] ?? const [];
  }
}

MealEntry _kcalEntry(DateTime date, double kcal, {String id = '1'}) {
  final dateKey = DateFormatter.toDateKey(date);
  return MealEntry(
    id: id,
    dateKey: dateKey,
    mealType: MealType.lunch,
    grams: 100,
    product: FoodProduct(
      id: 'p_$id',
      name: 'Meal $id',
      caloriesPer100g: kcal,
      proteinPer100g: 30,
      carbsPer100g: 40,
      fatPer100g: 10,
    ),
  );
}

void main() {
  final now = DateTime(2026, 5, 20, 12, 0);

  const bulkProfile3100 = UserProfile(
    gender: Gender.male,
    age: 26,
    startWeightKg: 80.0,
    targetWeightKg: 86.0,
    heightCm: 180,
    activityLevel: ActivityLevel.moderate,
    goal: WeightGoal.surplus,
    weeklyPaceKg: 0.5,
    dailyCaloriesGoal: 3100,
    proteinGoalGrams: 160,
    carbsGoalGrams: 400,
    fatGoalGrams: 95,
    waterGoalMl: 2800,
  );

  group('AdaptiveCoachView.calculateRecommendation', () {
    test(
      'keeps 3100 kcal bulk on-plan and ignores incomplete today and partial days',
      () {
        final entriesByDate = <String, List<MealEntry>>{
          // Today (incomplete breakfast only) -> must be ignored
          DateFormatter.toDateKey(now): [_kcalEntry(now, 450, id: 'today')],
          // Partial forgotten day (< 50% of 3100 = 1550) -> must be ignored
          DateFormatter.toDateKey(now.subtract(const Duration(days: 3))): [
            _kcalEntry(now.subtract(const Duration(days: 3)), 900, id: 'partial'),
          ],
        };

        for (final dayOffset in [1, 2, 4, 5, 6, 7]) {
          final d = now.subtract(Duration(days: dayOffset));
          entriesByDate[DateFormatter.toDateKey(d)] = [
            _kcalEntry(d, 3100, id: 'd$dayOffset'),
          ];
        }

        final weights = [
          WeightEntry(id: 'w1', date: now, weightKg: 80.5),
          WeightEntry(
            id: 'w0',
            date: now.subtract(const Duration(days: 7)),
            weightKg: 80.0,
          ),
        ];

        final result = AdaptiveCoachView.calculateRecommendation(
          profile: bulkProfile3100,
          weightEntries: weights,
          diaryRepo: _StubDiaryRepository(entriesByDate),
          nowOverride: now,
        );

        expect(result.hasEnoughWeightData, isTrue);
        expect(result.hasEnoughCalorieData, isTrue);
        expect(result.daysWithData, equals(6));
        expect(result.avgDailyIntake, closeTo(3100.0, 0.1));
        expect(result.weeklyPace, closeTo(0.5, 0.01));
        expect(result.recommendedKcal, equals(3100));
        expect(result.calorieDelta, equals(0));
        expect(result.calculatedTdee, greaterThan(2300));
      },
    );

    test(
      'falls back to theoretical TDEE and keeps target unchanged when < 3 complete days exist',
      () {
        final entriesByDate = <String, List<MealEntry>>{
          DateFormatter.toDateKey(now): [_kcalEntry(now, 500, id: 'today')],
          DateFormatter.toDateKey(now.subtract(const Duration(days: 1))): [
            _kcalEntry(now.subtract(const Duration(days: 1)), 3100, id: 'd1'),
          ],
          DateFormatter.toDateKey(now.subtract(const Duration(days: 2))): [
            _kcalEntry(now.subtract(const Duration(days: 2)), 3100, id: 'd2'),
          ],
        };

        final weights = [
          WeightEntry(id: 'w1', date: now, weightKg: 80.6),
          WeightEntry(
            id: 'w0',
            date: now.subtract(const Duration(days: 7)),
            weightKg: 80.0,
          ),
        ];

        final result = AdaptiveCoachView.calculateRecommendation(
          profile: bulkProfile3100,
          weightEntries: weights,
          diaryRepo: _StubDiaryRepository(entriesByDate),
          nowOverride: now,
        );

        expect(result.hasEnoughWeightData, isTrue);
        expect(result.hasEnoughCalorieData, isFalse);
        expect(result.recommendedKcal, equals(3100));
        expect(result.calorieDelta, equals(0));
        expect(result.calculatedTdee, greaterThan(2400));
      },
    );

    test(
      'caps single-step downward bulk adjustment at -250 kcal when gaining faster than planned',
      () {
        final slowBulkProfile = bulkProfile3100.copyWith(weeklyPaceKg: 0.25);
        final entriesByDate = <String, List<MealEntry>>{};
        for (int i = 1; i <= 10; i++) {
          final d = now.subtract(Duration(days: i));
          entriesByDate[DateFormatter.toDateKey(d)] = [
            _kcalEntry(d, 3100, id: 'd$i'),
          ];
        }

        // Gained +0.8 kg in 10 days (+0.56 kg/week vs +0.25 kg/week planned)
        final weights = [
          WeightEntry(id: 'w1', date: now, weightKg: 80.8),
          WeightEntry(
            id: 'w0',
            date: now.subtract(const Duration(days: 10)),
            weightKg: 80.0,
          ),
        ];

        final result = AdaptiveCoachView.calculateRecommendation(
          profile: slowBulkProfile,
          weightEntries: weights,
          diaryRepo: _StubDiaryRepository(entriesByDate),
          nowOverride: now,
        );

        expect(result.calorieDelta, lessThan(0));
        expect(result.calorieDelta, greaterThanOrEqualTo(-250));
        expect(result.recommendedKcal, greaterThanOrEqualTo(2850));
      },
    );

    test(
      'keeps reduction goal unchanged when weekly loss matches planned pace',
      () {
        const cutProfile = UserProfile(
          gender: Gender.male,
          age: 28,
          startWeightKg: 85.0,
          targetWeightKg: 78.0,
          heightCm: 180,
          activityLevel: ActivityLevel.moderate,
          goal: WeightGoal.reduction,
          weeklyPaceKg: 0.5,
          dailyCaloriesGoal: 2200,
          proteinGoalGrams: 170,
          carbsGoalGrams: 220,
          fatGoalGrams: 70,
          waterGoalMl: 2900,
        );

        final entriesByDate = <String, List<MealEntry>>{};
        for (int i = 1; i <= 7; i++) {
          final d = now.subtract(Duration(days: i));
          entriesByDate[DateFormatter.toDateKey(d)] = [
            _kcalEntry(d, 2200, id: 'd$i'),
          ];
        }

        final weights = [
          WeightEntry(id: 'w1', date: now, weightKg: 84.5),
          WeightEntry(
            id: 'w0',
            date: now.subtract(const Duration(days: 7)),
            weightKg: 85.0,
          ),
        ];

        final result = AdaptiveCoachView.calculateRecommendation(
          profile: cutProfile,
          weightEntries: weights,
          diaryRepo: _StubDiaryRepository(entriesByDate),
          nowOverride: now,
        );

        expect(result.recommendedKcal, equals(2200));
        expect(result.calorieDelta, equals(0));
      },
    );
  });
}
