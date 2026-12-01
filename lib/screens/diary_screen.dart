import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/models.dart';
import '../models/meal_preset.dart';
import '../providers/diary_provider.dart';
import '../providers/meal_presets_provider.dart';
import '../providers/user_profile_provider.dart';
import '../providers/water_provider.dart';
import '../services/widget_update_service.dart';
import '../utils/app_colors.dart';
import '../utils/date_formatter.dart';
import '../widgets/widgets.dart';
import 'add_portion_sheet.dart';
import 'add_product_screen.dart';
import 'ai_meal_estimation_screen.dart';
import 'barcode_scanner_screen.dart';
import 'quick_add_sheet.dart';

/// Main daily diary screen presenting the interactive date selector,
/// calorie and macro summaries, hydration tracker, and 5 distinct meal category cards.
class DiaryScreen extends ConsumerWidget {
  const DiaryScreen({super.key});

  static (int, double, double, int, bool)? _lastWidgetSyncPayload;

  void _openAiMacroFinisher(
    BuildContext context, {
    required double caloriesGoal,
    required double proteinGoal,
    required double carbsGoal,
    required double fatGoal,
    required DiaryState diaryState,
  }) {
    final remCal = (caloriesGoal - diaryState.totalCalories).round();
    final remP = (proteinGoal - diaryState.totalProtein).clamp(0.0, 300.0);
    final remC = (carbsGoal - diaryState.totalCarbs).clamp(0.0, 500.0);
    final remF = (fatGoal - diaryState.totalFat).clamp(0.0, 200.0);
    AiMacroFinisherSheet.show(
      context,
      remainingCalories: remCal > 0 ? remCal : 0,
      remainingProtein: remP,
      remainingCarbs: remC,
      remainingFat: remF,
    );
  }

  void _navigateToAddProduct(
    BuildContext context, {
    required MealType mealType,
    required DateTime date,
  }) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AddProductScreen(
          initialMealType: mealType,
          date: date,
          returnEntryOnAdd: true,
        ),
      ),
    );
  }

  void _navigateToScanner(BuildContext context, DateTime date) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => BarcodeScannerScreen(
          date: date,
        ),
      ),
    );
  }

  void _editMealEntry(
    BuildContext context,
    MealEntry entry,
    DateTime selectedDate,
  ) {
    if (entry.product.isQuickAdd) {
      QuickAddSheet.show(
        context,
        date: selectedDate,
        initialMealType: entry.mealType,
        existingEntry: entry,
      );
      return;
    }
    AddPortionSheet.show(
      context,
      product: entry.product,
      initialMealType: entry.mealType,
      initialGrams: entry.grams,
      entryId: entry.id,
    );
  }

  Future<void> _handleMealAction(
    BuildContext context,
    WidgetRef ref, {
    required MealCardAction action,
    required DateTime date,
    required MealType mealType,
  }) async {
    switch (action) {
      case MealCardAction.aiEstimate:
        await AiMealEstimationScreen.open(
          context,
          initialDate: date,
          initialMealType: mealType,
        );
      case MealCardAction.quickAdd:
        await QuickAddSheet.show(
          context,
          date: date,
          initialMealType: mealType,
        );
      case MealCardAction.copyFromYesterday:
        await _copyMeal(
          context,
          ref,
          sourceDate: DateUtils.addDaysToDate(date, -1),
          sourceMealType: mealType,
          targetDate: date,
          targetMealType: mealType,
          emptyMessage: 'Wczoraj nie zapisano produktów w tym posiłku.',
        );
      case MealCardAction.copyToMeal:
        final destination = await showDialog<(DateTime, MealType)>(
          context: context,
          builder: (context) => _CopyMealDialog(
            sourceDate: date,
            sourceMealType: mealType,
          ),
        );
        if (destination == null || !context.mounted) return;
        final (targetDate, targetMealType) = destination;
        await _copyMeal(
          context,
          ref,
          sourceDate: date,
          sourceMealType: mealType,
          targetDate: targetDate,
          targetMealType: targetMealType,
          emptyMessage: 'Ten posiłek jest pusty.',
        );
      case MealCardAction.saveAsPreset:
        final entries = ref.read(diaryProvider).entriesByMeal[mealType] ?? [];
        await _saveMealAsPreset(
          context,
          ref,
          mealType: mealType,
          entries: entries,
        );
    }
  }

  Future<void> _saveMealAsPreset(
    BuildContext context,
    WidgetRef ref, {
    required MealType mealType,
    required List<MealEntry> entries,
  }) async {
    if (entries.isEmpty) return;

    final presetName = await showDialog<String>(
      context: context,
      builder: (_) => _SavePresetDialog(
        initialName: '${mealType.displayName} (${entries.length} poz.)',
      ),
    );

    if (presetName == null || !context.mounted) return;
    final created = await ref.read(mealPresetsProvider.notifier).saveFromEntries(
          name: presetName,
          entries: entries,
          preferredMealType: mealType,
        );
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          created != null
              ? 'Zapisano zestaw „${created.name}”.'
              : 'Nie udało się zapisać zestawu.',
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _moveEntry(
    BuildContext context,
    WidgetRef ref, {
    required MealEntry entry,
    required DateTime sourceDate,
  }) async {
    final destination = await showDialog<(DateTime, MealType)>(
      context: context,
      builder: (context) => _CopyMealDialog(
        sourceDate: sourceDate,
        sourceMealType: entry.mealType,
        title: 'Przenieś wpis',
        confirmLabel: 'Przenieś',
        defaultToNextMeal: true,
      ),
    );
    if (destination == null || !context.mounted) return;
    final (targetDate, targetMealType) = destination;

    final moved = await ref.read(diaryProvider.notifier).moveOrDuplicateEntry(
          entryId: entry.id,
          targetDateKey: DateFormatter.toDateKey(targetDate),
          targetMeal: targetMealType,
          removeOriginal: true,
        );
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          moved != null
              ? 'Przeniesiono „${entry.product.name}” do ${targetMealType.displayName} (${_dateLabel(targetDate)}).'
              : 'Nie udało się przenieść wpisu.',
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _duplicateEntryHere(
    BuildContext context,
    WidgetRef ref, {
    required MealEntry entry,
    required DateTime targetDate,
  }) async {
    final duplicate =
        await ref.read(diaryProvider.notifier).moveOrDuplicateEntry(
              entryId: entry.id,
              targetDateKey: DateFormatter.toDateKey(targetDate),
              targetMeal: entry.mealType,
              removeOriginal: false,
            );
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          duplicate != null
              ? 'Zduplikowano „${entry.product.name}”.'
              : 'Nie udało się zduplikować wpisu.',
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _copyMeal(
    BuildContext context,
    WidgetRef ref, {
    required DateTime sourceDate,
    required MealType sourceMealType,
    required DateTime targetDate,
    required MealType targetMealType,
    required String emptyMessage,
  }) async {
    String message;
    try {
      final copies = await ref.read(diaryProvider.notifier).copyMeal(
            sourceDate: sourceDate,
            sourceMealType: sourceMealType,
            targetDate: targetDate,
            targetMealType: targetMealType,
          );
      message = copies.isEmpty
          ? emptyMessage
          : 'Skopiowano wpisy do posiłku „${targetMealType.displayName}” '
              '(${_dateLabel(targetDate)}).';
    } catch (_) {
      message = 'Nie udało się skopiować posiłku.';
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  Future<void> _copyYesterdayToToday(BuildContext context, WidgetRef ref) async {
    final targetDate = ref.read(diaryProvider).selectedDate;
    final sourceDate = DateUtils.addDaysToDate(targetDate, -1);
    final isTargetToday = DateUtils.isSameDay(targetDate, DateTime.now());
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(isTargetToday
            ? 'Skopiować cały wczorajszy dzień?'
            : 'Skopiować dzień poprzedni?'),
        content: Text(
          isTargetToday
              ? 'Wszystkie posiłki z wczoraj zostaną dodane do dzisiejszego dnia.'
              : 'Wszystkie posiłki z ${_dateLabel(sourceDate)} zostaną dodane do ${_dateLabel(targetDate)}.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Anuluj'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.primaryGreen),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Kopiuj'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      final copies =
          await ref.read(diaryProvider.notifier).copyYesterdayToCurrentDay();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppColors.primaryGreenDark,
            content: Text(
              copies.isEmpty
                  ? 'Dzień poprzedni (${_dateLabel(sourceDate)}) nie zawierał żadnych posiłków.'
                  : 'Skopiowano ${copies.length} pozycji z ${_dateLabel(sourceDate)}!',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final diaryState = ref.watch(diaryProvider);
    final userProfile = ref.watch(userProfileProvider);
    final waterLog = ref.watch(waterProvider);
    final isToday =
        DateUtils.isSameDay(diaryState.selectedDate, DateTime.now());

    // Profile Targets (fallbacks if user profile is being initialized)
    final double caloriesGoal =
        userProfile?.dailyCaloriesGoal.toDouble() ?? 2000.0;
    final double proteinGoal =
        userProfile?.proteinGoalGrams.toDouble() ?? 150.0;
    final double carbsGoal = userProfile?.carbsGoalGrams.toDouble() ?? 250.0;
    final double fatGoal = userProfile?.fatGoalGrams.toDouble() ?? 65.0;
    final int waterGoal = userProfile?.waterGoalMl ?? 2500;

    // Keep Android Home Screen Widget in sync with today's totals
    if (isToday) {
      final remCal = (caloriesGoal - diaryState.totalCalories).round();
      final payload = (
        remCal,
        diaryState.totalProtein,
        diaryState.totalCarbs,
        waterLog.amountMl,
        remCal < 0,
      );
      if (_lastWidgetSyncPayload != payload) {
        _lastWidgetSyncPayload = payload;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          WidgetUpdateService.instance.updateWidgetData(
            remainingCalories: payload.$1,
            proteinConsumed: payload.$2,
            carbsConsumed: payload.$3,
            waterConsumedMl: payload.$4,
            isOverCalories: payload.$5,
          );
        });
      }
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Dziennik',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 20),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.auto_awesome_rounded, color: Color(0xFFEC4899)),
            tooltip: 'Oszacuj Makro AI',
            onPressed: () => AiMealEstimationScreen.open(
              context,
              initialDate: diaryState.selectedDate,
            ),
          ),
          IconButton(
            icon: const Icon(Icons.emoji_events_outlined),
            tooltip: 'Passa i Osiągnięcia',
            onPressed: () => AchievementsSheet.show(context),
          ),
          IconButton(
            icon: const Icon(Icons.qr_code_scanner_rounded),
            tooltip: 'Szybkie skanowanie',
            onPressed: () =>
                _navigateToScanner(context, diaryState.selectedDate),
          ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Odśwież',
            onPressed: () {
              ref.read(diaryProvider.notifier).refresh();
              ref.read(waterProvider.notifier).refresh();
            },
          ),
          PopupMenuButton<String>(
            tooltip: 'Szybkie akcje',
            icon: const Icon(Icons.more_vert_rounded),
            onSelected: (value) {
              switch (value) {
                case 'repeat_yesterday':
                  _copyYesterdayToToday(context, ref);
                case 'presets':
                  SavedMealPresetsSheet.show(
                    context,
                    targetDate: diaryState.selectedDate,
                  );
              }
            },
            itemBuilder: (context) => const [
              PopupMenuItem(
                value: 'repeat_yesterday',
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.replay_rounded, size: 18),
                    SizedBox(width: 8),
                    Flexible(child: Text('Powtórz wczorajszy dzień')),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'presets',
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.bookmarks_outlined, size: 18),
                    SizedBox(width: 8),
                    Flexible(child: Text('Moje stałe posiłki')),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.read(diaryProvider.notifier).refresh();
          ref.read(waterProvider.notifier).refresh();
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            // 0. Streak & Habit Banner
            const StreakBannerWidget(),

            const SizedBox(height: 12),

            // 1. Horizontal Date Picker Bar
            DailyDatePickerBar(
              selectedDate: diaryState.selectedDate,
              onDateSelected: (date) {
                ref.read(diaryProvider.notifier).setSelectedDate(date);
              },
            ),

            const SizedBox(height: 16),

            // 2. Calorie and Macro Summary Dashboard Card
            CalorieSummaryCard(
              caloriesConsumed: diaryState.totalCalories,
              caloriesGoal: caloriesGoal,
              proteinConsumed: diaryState.totalProtein,
              proteinGoal: proteinGoal,
              carbsConsumed: diaryState.totalCarbs,
              carbsGoal: carbsGoal,
              fatConsumed: diaryState.totalFat,
              fatGoal: fatGoal,
              onAskAiPressed: () => _openAiMacroFinisher(
                context,
                caloriesGoal: caloriesGoal,
                proteinGoal: proteinGoal,
                carbsGoal: carbsGoal,
                fatGoal: fatGoal,
                diaryState: diaryState,
              ),
            ),

            const SizedBox(height: 16),

            // 3. Hydration Tracker Card
            WaterTrackerCard(
              consumedMl: waterLog.amountMl,
              goalMl: waterGoal,
              onWaterDelta: (delta) {
                if (delta > 0) {
                  ref.read(waterProvider.notifier).addWater(delta);
                } else if (delta < 0) {
                  ref.read(waterProvider.notifier).removeWater(delta.abs());
                }
              },
            ),

            const SizedBox(height: 16),

            // Section Header: Posiłki with Action Shortcuts
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4.0, vertical: 4.0),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Posiłki',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        letterSpacing: -0.3,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Tooltip(
                    message: 'Powtórz wczorajszy dzień',
                    child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => _copyYesterdayToToday(context, ref),
                      child: const Padding(
                        padding:
                            EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.replay_rounded, size: 15),
                            SizedBox(width: 3),
                            Text(
                              'Wczoraj',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Tooltip(
                    message: 'Moje stałe posiłki',
                    child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => SavedMealPresetsSheet.show(
                        context,
                        targetDate: diaryState.selectedDate,
                      ),
                      child: const Padding(
                        padding:
                            EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.bookmarks_outlined, size: 15),
                            SizedBox(width: 3),
                            Text(
                              'Zestawy',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Tooltip(
                    message:
                        'AI: Zaproponuj posiłek na brakujące kalorie i makroskładniki',
                    child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => _openAiMacroFinisher(
                        context,
                        caloriesGoal: caloriesGoal,
                        proteinGoal: proteinGoal,
                        carbsGoal: carbsGoal,
                        fatGoal: fatGoal,
                        diaryState: diaryState,
                      ),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEC4899).withOpacity(0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.auto_awesome_rounded,
                              size: 13,
                              color: Color(0xFFEC4899),
                            ),
                            SizedBox(width: 3),
                            Text(
                              'Makro AI',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFFEC4899),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 8),

            // 4. Five Standard Meal Expansion Cards
            ...MealType.values.map((mealType) {
              final entries = diaryState.entriesByMeal[mealType] ?? [];
              return Padding(
                padding: const EdgeInsets.only(bottom: 12.0),
                child: MealExpansionCard(
                  key: ValueKey('${diaryState.dateKey}_${mealType.name}'),
                  mealType: mealType,
                  entries: entries,
                  isInitiallyExpanded: true,
                  onAddProduct: () => _navigateToAddProduct(
                    context,
                    mealType: mealType,
                    date: diaryState.selectedDate,
                  ),
                  onDeleteEntry: (entry) {
                    ref.read(diaryProvider.notifier).removeEntry(entry.id);
                  },
                  onUndoDelete: (entry) {
                    ref.read(diaryProvider.notifier).undoRemoveEntry();
                  },
                  onTapEntry: (entry) => _editMealEntry(
                    context,
                    entry,
                    diaryState.selectedDate,
                  ),
                  onMoveEntry: (entry) => _moveEntry(
                    context,
                    ref,
                    entry: entry,
                    sourceDate: diaryState.selectedDate,
                  ),
                  onDuplicateEntry: (entry) => _duplicateEntryHere(
                    context,
                    ref,
                    entry: entry,
                    targetDate: diaryState.selectedDate,
                  ),
                  canCopyFromYesterday: isToday,
                  onAction: (action) => _handleMealAction(
                    context,
                    ref,
                    action: action,
                    date: diaryState.selectedDate,
                    mealType: mealType,
                  ),
                ),
              );
            }),
          ],
        ),
      ),
    );
  }
}

String _dateLabel(DateTime date) {
  return '${DateFormatter.formatChartDate(date)}.${date.year}';
}

class _CopyMealDialog extends StatefulWidget {
  final DateTime sourceDate;
  final MealType sourceMealType;
  final String title;
  final String confirmLabel;
  final bool defaultToNextMeal;

  const _CopyMealDialog({
    required this.sourceDate,
    required this.sourceMealType,
    this.title = 'Skopiuj posiłek',
    this.confirmLabel = 'Skopiuj',
    this.defaultToNextMeal = false,
  });

  @override
  State<_CopyMealDialog> createState() => _CopyMealDialogState();
}

class _CopyMealDialogState extends State<_CopyMealDialog> {
  late DateTime _date;
  late MealType _mealType;

  @override
  void initState() {
    super.initState();
    if (widget.defaultToNextMeal) {
      _date = widget.sourceDate;
      final nextIndex =
          (widget.sourceMealType.index + 1) % MealType.values.length;
      _mealType = MealType.values[nextIndex];
    } else {
      _date = DateUtils.addDaysToDate(widget.sourceDate, 1);
      _mealType = widget.sourceMealType;
    }
  }

  Future<void> _selectDate() async {
    final now = DateTime.now();
    final firstDate = DateTime(now.year - 3);
    final lastDate = DateTime(now.year + 2);
    final selected = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: _date.isBefore(firstDate) ? _date : firstDate,
      lastDate: _date.isAfter(lastDate) ? _date : lastDate,
      helpText: 'Wybierz dzień docelowy',
    );
    if (mounted && selected != null) {
      setState(() => _date = selected);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasNewDestination = !DateUtils.isSameDay(widget.sourceDate, _date) ||
        widget.sourceMealType != _mealType;

    return AlertDialog(
      scrollable: true,
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          OutlinedButton.icon(
            icon: const Icon(Icons.calendar_month_outlined),
            label: Text(_dateLabel(_date)),
            onPressed: _selectDate,
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<MealType>(
            value: _mealType,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Posiłek docelowy'),
            items: [
              for (final type in MealType.values)
                DropdownMenuItem(value: type, child: Text(type.displayName)),
            ],
            onChanged: (type) {
              if (type != null) setState(() => _mealType = type);
            },
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Anuluj'),
        ),
        FilledButton(
          onPressed: hasNewDestination
              ? () => Navigator.pop(context, (_date, _mealType))
              : null,
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}

class _SavePresetDialog extends StatefulWidget {
  final String initialName;

  const _SavePresetDialog({required this.initialName});

  @override
  State<_SavePresetDialog> createState() => _SavePresetDialogState();
}

class _SavePresetDialogState extends State<_SavePresetDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: const Text('Zapisz jako mój zestaw'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        decoration: const InputDecoration(
          labelText: 'Nazwa zestawu',
          hintText: 'np. Moja stała owsianka',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Anuluj'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _controller.text),
          child: const Text('Zapisz'),
        ),
      ],
    );
  }
}

/// Quick bottom sheet listing saved custom meal presets ("Moje stałe posiłki")
/// for one-tap logging into any meal slot on [targetDate].
class SavedMealPresetsSheet extends ConsumerStatefulWidget {
  final DateTime targetDate;
  final MealType initialMealType;

  const SavedMealPresetsSheet({
    super.key,
    required this.targetDate,
    this.initialMealType = MealType.breakfast,
  });

  static Future<int?> show(
    BuildContext context, {
    required DateTime targetDate,
    MealType initialMealType = MealType.breakfast,
  }) {
    return showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => SavedMealPresetsSheet(
        targetDate: targetDate,
        initialMealType: initialMealType,
      ),
    );
  }

  @override
  ConsumerState<SavedMealPresetsSheet> createState() =>
      _SavedMealPresetsSheetState();
}

class _SavedMealPresetsSheetState extends ConsumerState<SavedMealPresetsSheet> {
  late MealType _selectedMealType;

  @override
  void initState() {
    super.initState();
    _selectedMealType = widget.initialMealType;
  }

  Future<void> _logPreset(SavedMealPreset preset) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final navigator = Navigator.of(context);
    final targetKey = DateFormatter.toDateKey(widget.targetDate);
    final count = await ref.read(mealPresetsProvider.notifier).logPresetToDiary(
          presetId: preset.id,
          mealType: _selectedMealType,
          dateKey: targetKey,
        );
    if (!mounted) return;
    navigator.pop(count);
    messenger?.showSnackBar(
      SnackBar(
        content: Text(
          count > 0
              ? 'Dodano zestaw „${preset.name}” ($count poz.) do ${_selectedMealType.displayName}.'
              : 'Zestaw jest pusty.',
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final presets = ref.watch(mealPresetsProvider);
    final theme = Theme.of(context);

    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.78,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.bookmarks_outlined),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Moje stałe posiłki',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded),
                  tooltip: 'Zamknij',
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final meal in MealType.values) ...[
                    ChoiceChip(
                      avatar: Icon(meal.icon, size: 16),
                      label: Text(meal.displayName),
                      selected: meal == _selectedMealType,
                      onSelected: (_) =>
                          setState(() => _selectedMealType = meal),
                    ),
                    if (meal != MealType.values.last) const SizedBox(width: 6),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (presets.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 12),
                child: Text(
                  'Nie masz jeszcze zapisanych zestawów.\n'
                  'Otwórz menu posiłku (⋮ → Zapisz jako mój zestaw), aby zapisać ulubioną kompozycję.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: AppColors.textSecondary(context),
                  ),
                ),
              )
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: presets.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final preset = presets[index];
                    final itemNames =
                        preset.items.map((i) => i.product.name).join(', ');
                    return Card(
                      margin: EdgeInsets.zero,
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    preset.name,
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${preset.items.length} poz. • ${preset.totalCalories.round()} kcal '
                                    '(B ${preset.totalProtein.round()} • W ${preset.totalCarbs.round()} • T ${preset.totalFat.round()})',
                                    style: theme.textTheme.labelMedium?.copyWith(
                                      color: AppColors.caloriesOn(context),
                                    ),
                                  ),
                                  if (itemNames.isNotEmpty) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      itemNames,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.bodySmall?.copyWith(
                                        color: AppColors.textSecondary(context),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            FilledButton.tonal(
                              onPressed: () => _logPreset(preset),
                              child: const Text('Dodaj'),
                            ),
                            IconButton(
                              icon: const Icon(Icons.delete_outline_rounded),
                              tooltip: 'Usuń zestaw „${preset.name}”',
                              onPressed: () => ref
                                  .read(mealPresetsProvider.notifier)
                                  .deletePreset(preset.id),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}
