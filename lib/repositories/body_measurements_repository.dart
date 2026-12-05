import 'package:hive/hive.dart';

import '../models/body_measurements_entry.dart';
import '../services/hive_service.dart';
import '../utils/date_formatter.dart';

class BodyMeasurementsRepository {
  final HiveService _hiveService;
  static const String deletedBodyMeasurementIdsKey =
      'deleted_body_measurement_ids';

  BodyMeasurementsRepository({HiveService? hiveService})
      : _hiveService = hiveService ?? HiveService.instance;

  Box<BodyMeasurementsEntry> get _box =>
      _hiveService.bodyMeasurementsEntriesBox;

  Box<dynamic>? get _settingsBoxOrNull {
    if (!Hive.isBoxOpen(HiveService.settingsBoxName)) return null;
    try {
      return _hiveService.settingsBox;
    } catch (_) {
      return null;
    }
  }

  Future<void> _recordDeletedKey(String dateKey) async {
    final settingsBox = _settingsBoxOrNull;
    if (settingsBox == null || dateKey.isEmpty) return;

    final raw = settingsBox.get(deletedBodyMeasurementIdsKey);
    final updated = <String>{
      if (raw is List) ...raw.map((e) => e.toString()),
      dateKey,
    };
    await settingsBox.put(deletedBodyMeasurementIdsKey, updated.toList());
  }

  Future<void> _clearDeletedKey(String dateKey) async {
    final settingsBox = _settingsBoxOrNull;
    if (settingsBox == null || dateKey.isEmpty) return;

    final raw = settingsBox.get(deletedBodyMeasurementIdsKey);
    if (raw is! List) return;

    final updated = raw.map((e) => e.toString()).toSet();
    if (!updated.remove(dateKey)) return;

    if (updated.isEmpty) {
      await settingsBox.delete(deletedBodyMeasurementIdsKey);
    } else {
      await settingsBox.put(deletedBodyMeasurementIdsKey, updated.toList());
    }
  }

  List<BodyMeasurementsEntry> getEntries() {
    return _box.values.toList()..sort((a, b) => b.date.compareTo(a.date));
  }

  /// Updates only the circumferences supplied for the selected calendar date.
  Future<void> save(BodyMeasurementsEntry entry) async {
    final key = DateFormatter.toDateKey(entry.date);
    final existing = _box.get(key);

    await _box.put(
      key,
      BodyMeasurementsEntry(
        date: DateFormatter.fromDateKey(key),
        waistCm: entry.waistCm ?? existing?.waistCm,
        chestCm: entry.chestCm ?? existing?.chestCm,
        armCm: entry.armCm ?? existing?.armCm,
        hipsCm: entry.hipsCm ?? existing?.hipsCm,
        thighCm: entry.thighCm ?? existing?.thighCm,
      ),
    );
    await _clearDeletedKey(key);
  }

  Future<void> delete(DateTime date) async {
    final key = DateFormatter.toDateKey(date);
    await _box.delete(key);
    await _recordDeletedKey(key);
  }
}
