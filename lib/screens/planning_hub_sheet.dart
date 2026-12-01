import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/default_recipes.dart';
import '../models/meal_type.dart';
import '../models/recipe_model.dart';
import '../providers/planning_provider.dart';
import '../providers/recipe_provider.dart';
import '../providers/user_profile_provider.dart';
import '../utils/app_colors.dart';
import '../utils/date_formatter.dart';
import '../utils/recipe_amount_formatter.dart';

MealType suggestMealTypeForRecipe(CommunityRecipe recipe) {
  final lower = recipe.category.toLowerCase();
  if (lower.contains('obiad')) return MealType.lunch;
  if (lower.contains('kolacj')) return MealType.dinner;
  if (lower.contains('przekąsk') || lower.contains('deser')) {
    return MealType.snacks;
  }
  return MealType.breakfast;
}

List<DateTime> _buildNextSevenDays() {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  return List.generate(7, (i) => DateTime(today.year, today.month, today.day + i));
}

String _shortDayLabel(DateTime date, int index) {
  if (index == 0) return 'Dziś';
  if (index == 1) return 'Jutro';
  const weekdays = ['Pon', 'Wt', 'Śr', 'Czw', 'Pt', 'Sob', 'Nd'];
  return weekdays[date.weekday - 1];
}

/// Two-tab planning sheet: **Lista zakupów** and **Planer posiłków**.
class PlanningHubSheet extends ConsumerStatefulWidget {
  final int initialTab;

  const PlanningHubSheet({super.key, this.initialTab = 0});

  static Future<void> show(BuildContext context, {int initialTab = 0}) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.88,
        child: PlanningHubSheet(initialTab: initialTab),
      ),
    );
  }

  /// Opens a modal sheet to schedule [recipe] for one of the next 7 days.
  static Future<void> showPlanRecipeModal(
    BuildContext context,
    WidgetRef ref,
    CommunityRecipe recipe, {
    int initialServings = 1,
  }) async {
    final days = _buildNextSevenDays();
    var selectedDate = days.first;
    var selectedMeal = suggestMealTypeForRecipe(recipe);
    var servings = initialServings.clamp(1, 6);

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final theme = Theme.of(ctx);
            final totalKcal = recipe.caloriesPerServing * servings;

            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 44,
                        height: 5,
                        decoration: BoxDecoration(
                          color: theme.colorScheme.onSurfaceVariant.withOpacity(0.3),
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Zaplanuj przepis',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${recipe.title} • $totalKcal kcal ($servings ${formatServingsLabel(servings)})',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Wybierz dzień:',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 72,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: days.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 8),
                        itemBuilder: (_, idx) {
                          final day = days[idx];
                          final isSelected =
                              DateFormatter.toDateKey(day) ==
                              DateFormatter.toDateKey(selectedDate);
                          return ChoiceChip(
                            label: Text(
                              '${_shortDayLabel(day, idx)} ${DateFormatter.formatChartDate(day)}',
                              style: TextStyle(
                                fontWeight: isSelected
                                    ? FontWeight.bold
                                    : FontWeight.w500,
                              ),
                            ),
                            selected: isSelected,
                            selectedColor: AppColors.primaryGreen.withOpacity(0.2),
                            onSelected: (_) => setModalState(() => selectedDate = day),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Wybierz posiłek:',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: MealType.values.map((meal) {
                        final isSelected = meal == selectedMeal;
                        return ChoiceChip(
                          label: Text(meal.displayName),
                          selected: isSelected,
                          selectedColor: AppColors.primaryGreen.withOpacity(0.2),
                          onSelected: (_) => setModalState(() => selectedMeal = meal),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Liczba porcji:',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(Icons.remove_circle_outline),
                              onPressed: servings > 1
                                  ? () => setModalState(() => servings--)
                                  : null,
                            ),
                            Text(
                              '$servings',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.add_circle_outline),
                              onPressed: servings < 6
                                  ? () => setModalState(() => servings++)
                                  : null,
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primaryGreen,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      icon: const Icon(Icons.event_available_rounded),
                      label: const Text(
                        'Zapisz w planerze',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      onPressed: () async {
                        await ref.read(mealPlanProvider.notifier).addPlannedRecipe(
                              selectedDate,
                              selectedMeal,
                              recipe,
                              servings: servings,
                            );
                        if (!ctx.mounted) return;
                        Navigator.pop(ctx);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            backgroundColor: AppColors.primaryGreenDark,
                            behavior: SnackBarBehavior.floating,
                            content: Text(
                              'Zaplanowano „${recipe.title}” na ${DateFormatter.formatPolishDisplayDate(selectedDate)} (${selectedMeal.displayName}).',
                            ),
                            action: SnackBarAction(
                              label: 'Planer',
                              textColor: Colors.white,
                              onPressed: () => PlanningHubSheet.show(
                                context,
                                initialTab: 1,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  ConsumerState<PlanningHubSheet> createState() => _PlanningHubSheetState();
}

class _PlanningHubSheetState extends ConsumerState<PlanningHubSheet>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.initialTab.clamp(0, 1),
    );
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final uncheckedCount = ref.watch(uncheckedShoppingCountProvider);
    final plannedCount = ref.watch(mealPlanProvider).length;

    return Column(
      children: [
        const SizedBox(height: 10),
        Container(
          width: 44,
          height: 5,
          decoration: BoxDecoration(
            color: theme.colorScheme.onSurfaceVariant.withOpacity(0.3),
            borderRadius: BorderRadius.circular(10),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 12, 4),
          child: Row(
            children: [
              const Icon(
                Icons.event_note_rounded,
                color: AppColors.primaryGreenDark,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Planowanie i Zakupy',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close_rounded),
                tooltip: 'Zamknij',
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
        ),
        TabBar(
          controller: _tabController,
          indicatorColor: AppColors.primaryGreen,
          labelColor: AppColors.primaryGreenDark,
          tabs: [
            Tab(
              icon: Badge(
                isLabelVisible: uncheckedCount > 0,
                label: Text('$uncheckedCount'),
                child: const Icon(Icons.shopping_bag_outlined),
              ),
              text: 'Lista zakupów',
            ),
            Tab(
              icon: Badge(
                isLabelVisible: plannedCount > 0,
                label: Text('$plannedCount'),
                child: const Icon(Icons.calendar_month_outlined),
              ),
              text: 'Planer posiłków',
            ),
          ],
        ),
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: const [
              _ShoppingListTab(),
              _MealPlanTab(),
            ],
          ),
        ),
      ],
    );
  }
}

class _ShoppingListTab extends ConsumerWidget {
  const _ShoppingListTab();

  Future<void> _showAddManualItemDialog(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final nameController = TextEditingController();
    final amountController = TextEditingController();

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Dodaj produkt do listy'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Produkt',
                hintText: 'np. Pierś z kurczaka',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: amountController,
              decoration: const InputDecoration(
                labelText: 'Ilość',
                hintText: 'np. 500g lub 2 sztuki',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Anuluj'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.primaryGreen),
            onPressed: () async {
              final name = nameController.text.trim();
              if (name.isEmpty) return;
              await ref.read(shoppingListProvider.notifier).addManualItem(
                    name,
                    amountController.text.trim().isEmpty
                        ? '1 sztuka'
                        : amountController.text.trim(),
                  );
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Dodaj'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(shoppingListProvider);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final checkedCount = items.where((i) => i.isChecked).length;
    final uncheckedCount = items.length - checkedCount;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Row(
            children: [
              FilledButton.tonalIcon(
                icon: const Icon(Icons.add_shopping_cart_rounded, size: 18),
                label: const Text('Dodaj produkt'),
                onPressed: () => _showAddManualItemDialog(context, ref),
              ),
              const Spacer(),
              if (checkedCount > 0)
                TextButton(
                  onPressed: () =>
                      ref.read(shoppingListProvider.notifier).clearChecked(),
                  child: Text('Usuń kupione ($checkedCount)'),
                ),
              if (items.isNotEmpty)
                IconButton(
                  icon: const Icon(Icons.delete_sweep_outlined),
                  tooltip: 'Wyczyść całą listę',
                  onPressed: () =>
                      ref.read(shoppingListProvider.notifier).clearAll(),
                ),
            ],
          ),
        ),
        if (items.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Do kupienia: $uncheckedCount • Kupione: $checkedCount',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        Expanded(
          child: items.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.shopping_bag_outlined,
                          size: 56,
                          color: colorScheme.onSurfaceVariant.withOpacity(0.5),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Lista zakupów jest pusta',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Dodaj składniki bezpośrednio z przepisu lub wpisz własny produkt.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (_, idx) {
                    final item = items[idx];
                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                      leading: Checkbox(
                        value: item.isChecked,
                        activeColor: AppColors.primaryGreen,
                        onChanged: (_) => ref
                            .read(shoppingListProvider.notifier)
                            .toggleItem(item.id),
                      ),
                      title: Text(
                        item.name,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          decoration:
                              item.isChecked ? TextDecoration.lineThrough : null,
                          color: item.isChecked
                              ? colorScheme.onSurfaceVariant
                              : null,
                        ),
                      ),
                      subtitle: Text(
                        [
                          if (item.amount.isNotEmpty) item.amount,
                          if (item.recipeTitle != null &&
                              item.recipeTitle!.isNotEmpty)
                            item.recipeTitle!,
                        ].join(' • '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                      trailing: IconButton(
                        icon: const Icon(Icons.close_rounded, size: 20),
                        tooltip: 'Usuń produkt',
                        onPressed: () => ref
                            .read(shoppingListProvider.notifier)
                            .removeItem(item.id),
                      ),
                      onTap: () => ref
                          .read(shoppingListProvider.notifier)
                          .toggleItem(item.id),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _MealPlanTab extends ConsumerStatefulWidget {
  const _MealPlanTab();

  @override
  ConsumerState<_MealPlanTab> createState() => _MealPlanTabState();
}

class _MealPlanTabState extends ConsumerState<_MealPlanTab> {
  late final List<DateTime> _days;
  late DateTime _selectedDate;

  @override
  void initState() {
    super.initState();
    _days = _buildNextSevenDays();
    _selectedDate = _days.first;
  }

  Future<void> _showQuickPickRecipeDialog() async {
    final loadedRecipes = ref.read(recipeProvider).recipes;
    final availableRecipes =
        loadedRecipes.isNotEmpty ? loadedRecipes : defaultRecipes;
    if (availableRecipes.isEmpty) return;

    var chosenRecipe = availableRecipes.first;
    var chosenMeal = suggestMealTypeForRecipe(chosenRecipe);
    var chosenServings = 1;

    await showDialog<void>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              title: Text(
                'Zaplanuj na: ${DateFormatter.formatPolishDisplayDate(_selectedDate)}',
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DropdownButtonFormField<CommunityRecipe>(
                      value: chosenRecipe,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Przepis',
                        border: OutlineInputBorder(),
                      ),
                      items: availableRecipes
                          .take(30)
                          .map(
                            (r) => DropdownMenuItem(
                              value: r,
                              child: Text(
                                '${r.title} (${r.caloriesPerServing} kcal)',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (val) {
                        if (val == null) return;
                        setDialogState(() {
                          chosenRecipe = val;
                          chosenMeal = suggestMealTypeForRecipe(val);
                        });
                      },
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<MealType>(
                      value: chosenMeal,
                      decoration: const InputDecoration(
                        labelText: 'Posiłek',
                        border: OutlineInputBorder(),
                      ),
                      items: MealType.values
                          .map(
                            (m) => DropdownMenuItem(
                              value: m,
                              child: Text(m.displayName),
                            ),
                          )
                          .toList(),
                      onChanged: (val) {
                        if (val != null) setDialogState(() => chosenMeal = val);
                      },
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Porcje:',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(Icons.remove_circle_outline),
                              onPressed: chosenServings > 1
                                  ? () => setDialogState(() => chosenServings--)
                                  : null,
                            ),
                            Text(
                              '$chosenServings',
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                            IconButton(
                              icon: const Icon(Icons.add_circle_outline),
                              onPressed: chosenServings < 6
                                  ? () => setDialogState(() => chosenServings++)
                                  : null,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Anuluj'),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primaryGreen,
                  ),
                  onPressed: () async {
                    await ref.read(mealPlanProvider.notifier).addPlannedRecipe(
                          _selectedDate,
                          chosenMeal,
                          chosenRecipe,
                          servings: chosenServings,
                        );
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                  child: const Text('Zaplanuj'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final allPlanned = ref.watch(mealPlanProvider);
    final profile = ref.watch(userProfileProvider);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final selectedKey = DateFormatter.toDateKey(_selectedDate);
    final dayEntries = allPlanned
        .where((e) => e.dateKey == selectedKey)
        .toList()
      ..sort((a, b) => a.mealType.index.compareTo(b.mealType.index));

    final totalKcal = dayEntries.fold<int>(0, (sum, e) => sum + e.totalCalories);
    final totalProtein =
        dayEntries.fold<double>(0, (sum, e) => sum + e.totalProtein);
    final totalCarbs =
        dayEntries.fold<double>(0, (sum, e) => sum + e.totalCarbs);
    final totalFat = dayEntries.fold<double>(0, (sum, e) => sum + e.totalFat);

    return Column(
      children: [
        const SizedBox(height: 12),
        SizedBox(
          height: 82,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            scrollDirection: Axis.horizontal,
            itemCount: _days.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (_, idx) {
              final day = _days[idx];
              final key = DateFormatter.toDateKey(day);
              final isSelected = key == selectedKey;
              final count = allPlanned.where((e) => e.dateKey == key).length;

              return InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => setState(() => _selectedDate = day),
                child: Container(
                  width: 72,
                  padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? AppColors.primaryGreen.withOpacity(0.18)
                        : colorScheme.surfaceContainerHighest.withOpacity(0.35),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: isSelected
                          ? AppColors.primaryGreen
                          : colorScheme.outlineVariant.withOpacity(0.5),
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        _shortDayLabel(day, idx),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight:
                              isSelected ? FontWeight.bold : FontWeight.w600,
                          color: isSelected ? AppColors.primaryGreenDark : null,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        DateFormatter.formatChartDate(day),
                        maxLines: 1,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 11,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                      if (count > 0) ...[
                        const SizedBox(height: 3),
                        Container(
                          width: 6,
                          height: 6,
                          decoration: const BoxDecoration(
                            color: AppColors.primaryGreen,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerHighest.withOpacity(0.35),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: colorScheme.outlineVariant.withOpacity(0.4),
              ),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _MacroStat(label: 'Kalorie', value: '$totalKcal kcal', color: AppColors.primaryGreenDark),
                    _MacroStat(label: 'Białko', value: '${totalProtein.toStringAsFixed(0)}g', color: AppColors.proteinBlue),
                    _MacroStat(label: 'Węgle', value: '${totalCarbs.toStringAsFixed(0)}g', color: AppColors.carbsAmber),
                    _MacroStat(label: 'Tłuszcze', value: '${totalFat.toStringAsFixed(0)}g', color: AppColors.fatRose),
                  ],
                ),
                if (profile != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    'Cel dzienny: ${profile.dailyCaloriesGoal} kcal',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Row(
            children: [
              OutlinedButton.icon(
                icon: const Icon(Icons.event_available_rounded, size: 18),
                label: const Text('Zaplanuj przepis'),
                onPressed: _showQuickPickRecipeDialog,
              ),
              const Spacer(),
              if (dayEntries.isNotEmpty) ...[
                TextButton.icon(
                  icon: const Icon(Icons.add_shopping_cart_rounded, size: 18),
                  label: const Text('Zakupy'),
                  onPressed: () async {
                    final messenger = ScaffoldMessenger.of(context);
                    await ref
                        .read(shoppingListProvider.notifier)
                        .addFromPlannedMeals(dayEntries);
                    if (mounted) {
                      messenger.showSnackBar(
                        const SnackBar(
                          backgroundColor: AppColors.primaryGreenDark,
                          behavior: SnackBarBehavior.floating,
                          content: Text('Dodano składniki dnia do listy zakupów.'),
                        ),
                      );
                    }
                  },
                ),
                IconButton(
                  icon: const Icon(Icons.delete_outline_rounded),
                  tooltip: 'Wyczyść dzień',
                  onPressed: () =>
                      ref.read(mealPlanProvider.notifier).clearDay(selectedKey),
                ),
              ],
            ],
          ),
        ),
        Expanded(
          child: dayEntries.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.calendar_today_outlined,
                          size: 48,
                          color: colorScheme.onSurfaceVariant.withOpacity(0.5),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'Brak zaplanowanych posiłków',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Zaplanuj posiłki na wybrane dni i dodaj je jednym kliknięciem do Dziennika.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                  itemCount: dayEntries.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (_, idx) {
                    final entry = dayEntries[idx];
                    return Card(
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: BorderSide(
                          color: colorScheme.outlineVariant.withOpacity(0.5),
                        ),
                      ),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor:
                              AppColors.primaryGreen.withOpacity(0.15),
                          foregroundColor: AppColors.primaryGreenDark,
                          child: Icon(entry.mealType.icon, size: 20),
                        ),
                        title: Text(
                          entry.recipeTitle,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          '${entry.mealType.displayName} • ${entry.servingsCount} ${formatServingsLabel(entry.servingsCount)} • ${entry.totalCalories} kcal',
                        ),
                        trailing: IconButton(
                          icon: const Icon(Icons.close_rounded, size: 20),
                          tooltip: 'Usuń z planu',
                          onPressed: () => ref
                              .read(mealPlanProvider.notifier)
                              .removePlannedItem(entry.id),
                        ),
                      ),
                    );
                  },
                ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primaryGreen,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: const Icon(Icons.playlist_add_check_rounded),
              label: const Text(
                'Dodaj dzień do Dziennika',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
              ),
              onPressed: dayEntries.isEmpty
                  ? null
                  : () async {
                      final messenger = ScaffoldMessenger.of(context);
                      final count = await ref
                          .read(mealPlanProvider.notifier)
                          .logDayToDiary(_selectedDate);
                      if (mounted) {
                        messenger.showSnackBar(
                          SnackBar(
                            backgroundColor: AppColors.primaryGreenDark,
                            behavior: SnackBarBehavior.floating,
                            content: Text(
                              'Dodano $count posiłków (${DateFormatter.formatPolishDisplayDate(_selectedDate)}) do Dziennika!',
                            ),
                          ),
                        );
                      }
                    },
            ),
          ),
        ),
      ],
    );
  }
}

class _MacroStat extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _MacroStat({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 14,
            color: color,
          ),
        ),
        Text(
          label,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 11),
        ),
      ],
    );
  }
}
