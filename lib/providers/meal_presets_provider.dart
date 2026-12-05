import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:uuid/uuid.dart';

import '../models/meal_entry.dart';
import '../models/meal_preset.dart';
import '../models/meal_type.dart';
import '../services/hive_service.dart';
import '../utils/date_formatter.dart';
import 'diary_provider.dart';

/// Manages user-saved custom meal presets ("Moje stałe posiłki")
/// persisted in [HiveService.settingsBox] as a JSON string.
class MealPresetsNotifier extends StateNotifier<List<SavedMealPreset>> {
  static const String storageKey = 'saved_meal_presets_v1';
  static const _uuid = Uuid();

  final Ref _ref;
  final HiveService _hiveService;

  MealPresetsNotifier(this._ref, {HiveService? hiveService})
      : _hiveService = hiveService ?? HiveService.instance,
        super(_loadInitialPresets(hiveService ?? HiveService.instance));

  static Box<dynamic>? _settingsBoxOrNull(HiveService hiveService) {
    if (!Hive.isBoxOpen(HiveService.settingsBoxName)) return null;
    try {
      return hiveService.settingsBox;
    } catch (_) {
      return null;
    }
  }

  static List<SavedMealPreset> _loadInitialPresets(HiveService hiveService) {
    final box = _settingsBoxOrNull(hiveService);
    if (box == null) return const [];

    final raw = box.get(storageKey);
    if (raw is! String || raw.trim().isEmpty) return const [];

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final presets = <SavedMealPreset>[];
      for (final item in decoded) {
        if (item is Map) {
          final preset =
              SavedMealPreset.fromJson(Map<String, dynamic>.from(item));
          if (preset.id.isNotEmpty && preset.items.isNotEmpty) {
            presets.add(preset);
          }
        }
      }
      return List.unmodifiable(presets);
    } catch (error) {
      debugPrint('Failed to load saved meal presets: $error');
      return const [];
    }
  }

  Future<void> _persist(List<SavedMealPreset> presets) async {
    final box = _settingsBoxOrNull(_hiveService);
    if (box == null) return;
    final payload = jsonEncode([for (final preset in presets) preset.toJson()]);
    await box.put(storageKey, payload);
    await box.put(
      'user_app_state_updated_at',
      DateTime.now().toUtc().toIso8601String(),
    );
  }

  /// Reloads presets from Hive storage.
  void refresh() {
    state = _loadInitialPresets(_hiveService);
  }

  /// Saves a new preset from a list of diary [entries].
  Future<SavedMealPreset?> saveFromEntries({
    required String name,
    required List<MealEntry> entries,
    MealType? preferredMealType,
  }) async {
    if (entries.isEmpty) return null;

    final trimmedName = name.trim();
    final effectiveName = trimmedName.isEmpty
        ? (preferredMealType?.displayName ?? 'Mój zestaw')
        : trimmedName;

    final preset = SavedMealPreset(
      id: _uuid.v4(),
      name: effectiveName,
      preferredMealType: preferredMealType ?? entries.first.mealType,
      items: List.unmodifiable([
        for (final entry in entries)
          SavedPresetItem(product: entry.product, grams: entry.grams),
      ]),
      createdAt: DateTime.now(),
    );

    final updated = List<SavedMealPreset>.unmodifiable([preset, ...state]);
    state = updated;
    await _persist(updated);
    return preset;
  }

  /// Deletes a saved preset by [id].
  Future<void> deletePreset(String id) async {
    final updated = List<SavedMealPreset>.unmodifiable(
      state.where((preset) => preset.id != id),
    );
    if (updated.length == state.length) return;
    state = updated;
    await _persist(updated);
  }

  /// Logs every item from preset [presetId] into [mealType] on [dateKey] (or [date],
  /// defaulting to the active diary date). Returns the number of added entries.
  Future<int> logPresetToDiary({
    required String presetId,
    required MealType mealType,
    String? dateKey,
    DateTime? date,
  }) async {
    SavedMealPreset? preset;
    for (final candidate in state) {
      if (candidate.id == presetId) {
        preset = candidate;
        break;
      }
    }
    if (preset == null || preset.items.isEmpty) return 0;

    final diaryState = _ref.read(diaryProvider);
    final targetDateKey = dateKey ??
        (date != null ? DateFormatter.toDateKey(date) : diaryState.dateKey);

    final repository = _ref.read(diaryRepositoryProvider);
    final added = await repository.addEntries(
      dateKey: targetDateKey,
      mealType: mealType,
      items: [
        for (final item in preset.items)
          (product: item.product, grams: item.grams),
      ],
    );

    if (targetDateKey == _ref.read(diaryProvider).dateKey) {
      _ref.read(diaryProvider.notifier).refresh();
    }

    return added.length;
  }
}

/// Global provider for saved custom meal presets ("Moje stałe posiłki").
final mealPresetsProvider =
    StateNotifierProvider<MealPresetsNotifier, List<SavedMealPreset>>((ref) {
  return MealPresetsNotifier(ref);
});
