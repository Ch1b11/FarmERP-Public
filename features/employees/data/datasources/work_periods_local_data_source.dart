import 'dart:async';
import 'dart:convert';

import 'package:hive_ce_flutter/hive_ce_flutter.dart';

import '../../../../core/services/storage_service.dart';
import '../../../../core/utils/sort_utils.dart';
import '../models/work_bonus_model.dart';
import '../models/work_period_model.dart';
import '../models/work_period_settlement_model.dart';
import '../models/work_withdrawal_model.dart';

abstract class IWorkPeriodsLocalDataSource {
  Future<WorkPeriodModel?> getActiveWorkPeriod(String employeeId);
  Future<WorkPeriodModel?> getWorkPeriodById(String id);
  Future<List<WorkPeriodModel>> getWorkPeriodHistory(String employeeId);
  Future<List<WorkPeriodModel>> getAllWorkPeriods();
  Future<void> cacheWorkPeriod(WorkPeriodModel workPeriod);
  Future<void> cacheWorkPeriods(
    List<WorkPeriodModel> workPeriods, {
    String? employeeId,
  });
  Future<void> deleteCachedWorkPeriod(String id);
  Future<void> replaceTempId(String tempId, String serverId);
  Stream<List<WorkPeriodModel>> watchWorkPeriods();
  Stream<List<WorkPeriodModel>> watchWorkPeriodHistory(String employeeId);
  Stream<WorkPeriodModel?> watchActiveWorkPeriod(String employeeId);

  Future<List<WorkWithdrawalModel>> getWithdrawals(String periodId);
  Future<WorkWithdrawalModel?> getWithdrawalById(String id);
  Future<void> cacheWithdrawals(
    String periodId,
    List<WorkWithdrawalModel> items,
  );
  Future<void> cacheWithdrawal(WorkWithdrawalModel item);
  Future<void> deleteCachedWithdrawal(String id);
  Stream<List<WorkWithdrawalModel>> watchWithdrawals(String periodId);

  Future<List<WorkBonusModel>> getBonuses(String periodId);
  Future<WorkBonusModel?> getBonusById(String id);
  Future<void> cacheBonuses(String periodId, List<WorkBonusModel> items);
  Future<void> cacheBonus(WorkBonusModel item);
  Future<void> deleteCachedBonus(String id);
  Stream<List<WorkBonusModel>> watchBonuses(String periodId);

  Future<void> cacheSettlement(WorkPeriodSettlementModel settlement);
  Future<WorkPeriodSettlementModel?> getCachedSettlement(String periodId);
}

class WorkPeriodsLocalDataSourceImpl implements IWorkPeriodsLocalDataSource {
  final StorageService storageService;

  final Map<String, Map<String, String>> _fallbackMaps = {};
  final Map<String, StreamController<void>> _auxControllers = {};

  WorkPeriodsLocalDataSourceImpl({required this.storageService});

  int? get _activeFarmIdOrNull {
    try {
      if (!storageService.isFarmContextActive) return null;
      return storageService.activeFarmId;
    } catch (_) {
      return null;
    }
  }

  String? _auxBoxName(String baseName) {
    final farmId = _activeFarmIdOrNull;
    if (farmId == null) {
      _fallbackMaps.clear();
      return null;
    }
    return StorageService.boxNameForFarm(baseName, farmId);
  }

  static Future<Box<String>?> openFarmAuxBoxIfAvailable(
    StorageService storageService,
    String baseName,
  ) async {
    try {
      return storageService.getOpenFarmAuxBox(baseName);
    } catch (_) {
      return null;
    }
  }

  void _notifyAux(String baseName) {
    final ctrl = _auxControllers[baseName];
    if (ctrl != null && !ctrl.isClosed) {
      ctrl.add(null);
    }
  }

  Stream<void> _watchAux(String baseName) {
    return _auxControllers
        .putIfAbsent(baseName, () => StreamController<void>.broadcast())
        .stream;
  }

  Future<Map<String, String>> _readAllAux(String baseName) async {
    final box = await openFarmAuxBoxIfAvailable(storageService, baseName);
    if (box != null) {
      final result = <String, String>{};
      for (final key in box.keys) {
        final raw = box.get(key);
        if (raw != null) {
          result[key.toString()] = raw;
        }
      }
      return result;
    }
    final auxName = _auxBoxName(baseName);
    if (auxName == null) return const {};
    return Map<String, String>.from(_fallbackMaps[auxName] ?? const {});
  }

  Future<void> _putAux(String baseName, String key, String value) async {
    final box = await openFarmAuxBoxIfAvailable(storageService, baseName);
    if (box != null) {
      await box.put(key, value);
    } else {
      final auxName = _auxBoxName(baseName);
      if (auxName == null) return;
      (_fallbackMaps[auxName] ??= {})[key] = value;
    }
    _notifyAux(baseName);
  }

  Future<void> _deleteAux(String baseName, Iterable<String> keys) async {
    final keyList = keys.toList();
    if (keyList.isEmpty) return;
    final box = await openFarmAuxBoxIfAvailable(storageService, baseName);
    if (box != null) {
      await box.deleteAll(keyList);
    } else {
      final auxName = _auxBoxName(baseName);
      if (auxName == null) return;
      final map = _fallbackMaps[auxName];
      if (map != null) {
        for (final k in keyList) {
          map.remove(k);
        }
      }
    }
    _notifyAux(baseName);
  }

  bool _matchesPeriodId(String itemPeriodId, String targetPeriodId) {
    if (itemPeriodId == targetPeriodId) return true;
    try {
      final serverA = storageService.getServerId(itemPeriodId);
      final clientA = storageService.getClientId(itemPeriodId);
      final serverB = storageService.getServerId(targetPeriodId);
      final clientB = storageService.getClientId(targetPeriodId);
      return serverA == targetPeriodId ||
          clientA == targetPeriodId ||
          itemPeriodId == serverB ||
          itemPeriodId == clientB;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<WorkPeriodModel?> getActiveWorkPeriod(String employeeId) async {
    final box = storageService.workPeriodsBox;
    WorkPeriodModel? active;

    for (final raw in box.values) {
      try {
        final map = json.decode(raw) as Map<String, dynamic>;
        final model = WorkPeriodModel.fromLocalJson(map);
        final matchesEmployee =
            model.employeeId == employeeId ||
            storageService.getServerId(model.employeeId) == employeeId ||
            storageService.getClientId(model.employeeId) == employeeId;
        if (matchesEmployee && model.departureDate == null) {
          if (active == null || model.arrivalDate.isAfter(active.arrivalDate)) {
            active = model;
          }
        }
      } catch (_) {}
    }
    return active;
  }

  @override
  Future<List<WorkPeriodModel>> getAllWorkPeriods() async {
    final box = storageService.workPeriodsBox;
    final list = <WorkPeriodModel>[];
    for (final raw in box.values) {
      try {
        final map = json.decode(raw) as Map<String, dynamic>;
        list.add(WorkPeriodModel.fromLocalJson(map));
      } catch (_) {}
    }
    list.sort(
      (a, b) => SortUtils.compareEntities(
        isSyncedA: a.isSynced,
        isSyncedB: b.isSynced,
        idA: a.id,
        idB: b.id,
        dateA: a.arrivalDate,
        dateB: b.arrivalDate,
      ),
    );
    return list;
  }

  @override
  Future<List<WorkPeriodModel>> getWorkPeriodHistory(String employeeId) async {
    final box = storageService.workPeriodsBox;
    final history = <WorkPeriodModel>[];
    for (final raw in box.values) {
      try {
        final map = json.decode(raw) as Map<String, dynamic>;
        final model = WorkPeriodModel.fromLocalJson(map);
        final matchesEmployee =
            model.employeeId == employeeId ||
            storageService.getServerId(model.employeeId) == employeeId ||
            storageService.getClientId(model.employeeId) == employeeId;
        if (matchesEmployee && model.departureDate != null) {
          if (!model.isSynced) {
            final serverId = storageService.getServerId(model.id);
            if (serverId != null && box.containsKey(serverId)) {
              continue;
            }
          }

          final isDuplicate = history.any((h) {
            if (h.id == model.id) return true;
            final hServerId = storageService.getServerId(h.id);
            final mServerId = storageService.getServerId(model.id);
            if (hServerId != null &&
                (hServerId == model.id || hServerId == mServerId)) {
              return true;
            }
            if (mServerId != null &&
                (mServerId == h.id || mServerId == hServerId)) {
              return true;
            }
            if (h.arrivalDate.isAtSameMomentAs(model.arrivalDate) &&
                h.departureDate != null &&
                model.departureDate != null &&
                h.departureDate!.isAtSameMomentAs(model.departureDate!)) {
              return true;
            }
            return false;
          });
          if (isDuplicate) {
            continue;
          }
          var effectiveModel = model;
          var dailyWage = model.dailyWage;
          if (dailyWage == 0.0) {
            final empRaw = storageService.employeesBox.get(employeeId);
            if (empRaw != null) {
              try {
                final empJson = json.decode(empRaw) as Map<String, dynamic>;
                final rawWage = empJson['dailyWage'] ?? empJson['DailyWage'];
                if (rawWage is num) {
                  dailyWage = rawWage.toDouble();
                } else if (rawWage != null) {
                  dailyWage = double.tryParse(rawWage.toString()) ?? 0.0;
                }
              } catch (_) {}
            }
          }

          var workedDays = model.totalWorkedDays ?? 0.0;
          if (workedDays == 0.0 && model.departureDate != null) {
            final arrivalOnly = DateTime(
              model.arrivalDate.year,
              model.arrivalDate.month,
              model.arrivalDate.day,
            );
            final departureOnly = DateTime(
              model.departureDate!.year,
              model.departureDate!.month,
              model.departureDate!.day,
            );
            final daysDiff = departureOnly.isBefore(arrivalOnly)
                ? 0
                : departureOnly.difference(arrivalOnly).inDays;
            final adjustment = model.arrivalTimeType == 'Morning' ? 1.0 : 0.5;
            workedDays = daysDiff + adjustment;
          }

          var totalSalary = model.totalSalary ?? 0.0;
          if (totalSalary == 0.0) {
            totalSalary = workedDays * dailyWage;
          }
          var finalSalary = model.finalSalary ?? 0.0;
          if (finalSalary == 0.0 &&
              (totalSalary > 0 ||
                  model.totalWithdrawals > 0 ||
                  model.totalBonuses > 0)) {
            finalSalary =
                totalSalary - model.totalWithdrawals + model.totalBonuses;
          }

          if (model.totalWorkedDays != workedDays ||
              model.dailyWage != dailyWage ||
              model.totalSalary != totalSalary ||
              model.finalSalary != finalSalary) {
            effectiveModel = WorkPeriodModel.fromEntity(
              model.copyWith(
                dailyWage: dailyWage,
                totalWorkedDays: workedDays,
                totalSalary: totalSalary,
                finalSalary: finalSalary,
              ),
            );
            await box.put(model.id, json.encode(effectiveModel.toLocalJson()));
          }

          history.add(effectiveModel);
        }
      } catch (_) {}
    }
    history.sort(
      (a, b) => SortUtils.compareEntities(
        isSyncedA: a.isSynced,
        isSyncedB: b.isSynced,
        idA: a.id,
        idB: b.id,
        dateA: a.arrivalDate,
        dateB: b.arrivalDate,
      ),
    );
    return history;
  }

  @override
  Future<WorkPeriodModel?> getWorkPeriodById(String id) async {
    final raw = storageService.workPeriodsBox.get(id);
    if (raw == null) return null;
    try {
      final map = json.decode(raw) as Map<String, dynamic>;
      return WorkPeriodModel.fromLocalJson(map);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> cacheWorkPeriod(WorkPeriodModel workPeriod) async {
    await storageService.workPeriodsBox.put(
      workPeriod.id,
      json.encode(workPeriod.toLocalJson()),
    );
    try {
      await storageService.setBoxHydrated('workPeriods');
    } catch (_) {}
  }

  @override
  Future<void> cacheWorkPeriods(
    List<WorkPeriodModel> workPeriods, {
    String? employeeId,
  }) async {
    final box = storageService.workPeriodsBox;

    final keysToRemove = <String>{};
    for (final wp in workPeriods) {
      final clientTempId = storageService.getClientId(wp.id);
      if (clientTempId != null && clientTempId != wp.id) {
        keysToRemove.add(clientTempId);
      }
    }

    final incomingIds = workPeriods.map((wp) => wp.id).toSet();

    if (employeeId != null) {
      for (final key in box.keys) {
        final kStr = key.toString();
        if (!incomingIds.contains(kStr)) {
          final raw = box.get(key);
          if (raw != null) {
            try {
              final map = json.decode(raw) as Map<String, dynamic>;
              final empId = map['employeeId']?.toString();
              final isForEmp =
                  empId == employeeId ||
                  storageService.getServerId(empId ?? '') == employeeId ||
                  storageService.getClientId(empId ?? '') == employeeId;
              if (isForEmp && map['isSynced'] == true) {
                keysToRemove.add(kStr);
              }
            } catch (_) {}
          }
        }
      }
    }

    if (keysToRemove.isNotEmpty) {
      await box.deleteAll(keysToRemove.toList());
    }

    final mapToPut = <String, String>{};
    for (final wp in workPeriods) {
      final existingRaw = box.get(wp.id);
      if (existingRaw != null) {
        try {
          final existingMap = json.decode(existingRaw) as Map<String, dynamic>;
          final existingModel = WorkPeriodModel.fromLocalJson(existingMap);
          if (!existingModel.isSynced) {
            mapToPut[wp.id] = existingRaw;
            continue;
          }
        } catch (_) {}
      }
      mapToPut[wp.id] = json.encode(wp.toLocalJson());
    }
    await box.putAll(mapToPut);
    try {
      await storageService.setBoxHydrated('workPeriods');
    } catch (_) {}
  }

  @override
  Future<void> deleteCachedWorkPeriod(String id) async {
    await storageService.workPeriodsBox.delete(id);
  }

  @override
  Future<void> replaceTempId(String tempId, String serverId) async {
    final box = storageService.workPeriodsBox;
    final raw = box.get(tempId);
    if (raw != null) {
      final map = json.decode(raw) as Map<String, dynamic>;
      map['id'] = serverId;
      map['workPeriodId'] = int.tryParse(serverId) ?? serverId;
      map['isSynced'] = true;
      await box.put(serverId, json.encode(map));
      await box.delete(tempId);
    }
  }

  @override
  Stream<List<WorkPeriodModel>> watchWorkPeriods() {
    return storageService.workPeriodsBox.watch().asyncMap(
      (_) async => getAllWorkPeriods(),
    );
  }

  @override
  Stream<List<WorkPeriodModel>> watchWorkPeriodHistory(String employeeId) {
    return storageService.workPeriodsBox.watch().asyncMap(
      (_) async => getWorkPeriodHistory(employeeId),
    );
  }

  @override
  Stream<WorkPeriodModel?> watchActiveWorkPeriod(String employeeId) {
    return storageService.workPeriodsBox.watch().asyncMap(
      (_) async => getActiveWorkPeriod(employeeId),
    );
  }

  static const String _withdrawalsBoxBase = 'work_withdrawals';
  static const String _bonusesBoxBase = 'work_bonuses';
  static const String _settlementsBoxBase = 'work_settlements';

  @override
  Future<List<WorkWithdrawalModel>> getWithdrawals(String periodId) async {
    final entries = await _readAllAux(_withdrawalsBoxBase);
    final items = <WorkWithdrawalModel>[];
    for (final raw in entries.values) {
      try {
        final model = WorkWithdrawalModel.fromLocalJson(
          json.decode(raw) as Map<String, dynamic>,
        );
        if (_matchesPeriodId(model.workPeriodId, periodId)) {
          items.add(model);
        }
      } catch (_) {}
    }
    items.sort((a, b) {
      if (!a.isSynced && b.isSynced) return -1;
      if (a.isSynced && !b.isSynced) return 1;
      final dateCmp = b.date.compareTo(a.date);
      if (dateCmp != 0) return dateCmp;
      return b.id.compareTo(a.id);
    });
    return items;
  }

  @override
  Future<WorkWithdrawalModel?> getWithdrawalById(String id) async {
    final entries = await _readAllAux(_withdrawalsBoxBase);
    final raw = entries[id];
    if (raw != null) {
      try {
        return WorkWithdrawalModel.fromLocalJson(
          json.decode(raw) as Map<String, dynamic>,
        );
      } catch (_) {}
    }
    for (final val in entries.values) {
      try {
        final m = WorkWithdrawalModel.fromLocalJson(
          json.decode(val) as Map<String, dynamic>,
        );
        if (m.id == id || storageService.getServerId(m.id) == id) {
          return m;
        }
      } catch (_) {}
    }
    return null;
  }

  @override
  Future<void> cacheWithdrawals(
    String periodId,
    List<WorkWithdrawalModel> items,
  ) async {
    final entries = await _readAllAux(_withdrawalsBoxBase);
    final keysToRemove = <String>[];
    final incomingIds = items.map((e) => e.id).toSet();

    for (final item in items) {
      try {
        final clientTemp = storageService.getClientId(item.id);
        if (clientTemp != null && clientTemp != item.id) {
          keysToRemove.add(clientTemp);
        }
      } catch (_) {}
    }

    for (final entry in entries.entries) {
      try {
        final existing = WorkWithdrawalModel.fromLocalJson(
          json.decode(entry.value) as Map<String, dynamic>,
        );
        if (_matchesPeriodId(existing.workPeriodId, periodId) &&
            !incomingIds.contains(existing.id) &&
            existing.isSynced) {
          keysToRemove.add(entry.key);
        }
      } catch (_) {}
    }
    if (keysToRemove.isNotEmpty) {
      await _deleteAux(_withdrawalsBoxBase, keysToRemove);
    }

    for (final item in items) {
      final existingRaw = entries[item.id];
      if (existingRaw != null) {
        try {
          final existing = WorkWithdrawalModel.fromLocalJson(
            json.decode(existingRaw) as Map<String, dynamic>,
          );
          if (!existing.isSynced) {
            continue;
          }
        } catch (_) {}
      }
      await _putAux(
        _withdrawalsBoxBase,
        item.id,
        json.encode(item.toLocalJson()),
      );
    }
  }

  @override
  Future<void> cacheWithdrawal(WorkWithdrawalModel item) async {
    await _putAux(
      _withdrawalsBoxBase,
      item.id,
      json.encode(item.toLocalJson()),
    );
  }

  @override
  Future<void> deleteCachedWithdrawal(String id) async {
    await _deleteAux(_withdrawalsBoxBase, [id]);
  }

  @override
  Stream<List<WorkWithdrawalModel>> watchWithdrawals(String periodId) async* {
    yield await getWithdrawals(periodId);
    yield* _watchAux(_withdrawalsBoxBase)
        .asyncMap((_) => getWithdrawals(periodId));
  }

  @override
  Future<List<WorkBonusModel>> getBonuses(String periodId) async {
    final entries = await _readAllAux(_bonusesBoxBase);
    final items = <WorkBonusModel>[];
    for (final raw in entries.values) {
      try {
        final model = WorkBonusModel.fromLocalJson(
          json.decode(raw) as Map<String, dynamic>,
        );
        if (_matchesPeriodId(model.workPeriodId, periodId)) {
          items.add(model);
        }
      } catch (_) {}
    }
    items.sort((a, b) {
      if (!a.isSynced && b.isSynced) return -1;
      if (a.isSynced && !b.isSynced) return 1;
      final dateCmp = b.date.compareTo(a.date);
      if (dateCmp != 0) return dateCmp;
      return b.id.compareTo(a.id);
    });
    return items;
  }

  @override
  Future<WorkBonusModel?> getBonusById(String id) async {
    final entries = await _readAllAux(_bonusesBoxBase);
    final raw = entries[id];
    if (raw != null) {
      try {
        return WorkBonusModel.fromLocalJson(
          json.decode(raw) as Map<String, dynamic>,
        );
      } catch (_) {}
    }
    for (final val in entries.values) {
      try {
        final m = WorkBonusModel.fromLocalJson(
          json.decode(val) as Map<String, dynamic>,
        );
        if (m.id == id || storageService.getServerId(m.id) == id) {
          return m;
        }
      } catch (_) {}
    }
    return null;
  }

  @override
  Future<void> cacheBonuses(String periodId, List<WorkBonusModel> items) async {
    final entries = await _readAllAux(_bonusesBoxBase);
    final keysToRemove = <String>[];
    final incomingIds = items.map((e) => e.id).toSet();

    for (final item in items) {
      try {
        final clientTemp = storageService.getClientId(item.id);
        if (clientTemp != null && clientTemp != item.id) {
          keysToRemove.add(clientTemp);
        }
      } catch (_) {}
    }

    for (final entry in entries.entries) {
      try {
        final existing = WorkBonusModel.fromLocalJson(
          json.decode(entry.value) as Map<String, dynamic>,
        );
        if (_matchesPeriodId(existing.workPeriodId, periodId) &&
            !incomingIds.contains(existing.id) &&
            existing.isSynced) {
          keysToRemove.add(entry.key);
        }
      } catch (_) {}
    }
    if (keysToRemove.isNotEmpty) {
      await _deleteAux(_bonusesBoxBase, keysToRemove);
    }

    for (final item in items) {
      final existingRaw = entries[item.id];
      if (existingRaw != null) {
        try {
          final existing = WorkBonusModel.fromLocalJson(
            json.decode(existingRaw) as Map<String, dynamic>,
          );
          if (!existing.isSynced) {
            continue;
          }
        } catch (_) {}
      }
      await _putAux(_bonusesBoxBase, item.id, json.encode(item.toLocalJson()));
    }
  }

  @override
  Future<void> cacheBonus(WorkBonusModel item) async {
    await _putAux(_bonusesBoxBase, item.id, json.encode(item.toLocalJson()));
  }

  @override
  Future<void> deleteCachedBonus(String id) async {
    await _deleteAux(_bonusesBoxBase, [id]);
  }

  @override
  Stream<List<WorkBonusModel>> watchBonuses(String periodId) async* {
    yield await getBonuses(periodId);
    yield* _watchAux(_bonusesBoxBase).asyncMap((_) => getBonuses(periodId));
  }

  @override
  Future<void> cacheSettlement(WorkPeriodSettlementModel settlement) async {
    await _putAux(
      _settlementsBoxBase,
      settlement.workPeriodId.toString(),
      json.encode(settlement.toJson()),
    );
  }

  @override
  Future<WorkPeriodSettlementModel?> getCachedSettlement(
    String periodId,
  ) async {
    final entries = await _readAllAux(_settlementsBoxBase);
    final raw = entries[periodId];
    if (raw == null) return null;
    try {
      return WorkPeriodSettlementModel.fromJson(
        json.decode(raw) as Map<String, dynamic>,
      );
    } catch (_) {
      return null;
    }
  }
}
