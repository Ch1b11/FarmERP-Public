import 'dart:convert';

import '../../../../core/services/storage_service.dart';
import '../../../../core/utils/sort_utils.dart';
import '../models/employee_model.dart';

abstract class IEmployeesLocalDataSource {
  Future<List<EmployeeModel>> getCachedEmployees();
  Future<EmployeeModel?> getCachedEmployeeById(String id);
  Future<void> cacheEmployees(List<EmployeeModel> employees);
  Future<void> cacheEmployee(EmployeeModel employee);
  Future<void> deleteCachedEmployee(String id);
  Future<void> replaceTempId(String tempId, String serverId);
  Stream<List<EmployeeModel>> watchEmployees();
}

class EmployeesLocalDataSourceImpl implements IEmployeesLocalDataSource {
  final StorageService storageService;

  EmployeesLocalDataSourceImpl({required this.storageService});

  List<EmployeeModel> getCachedEmployeesSync() {
    final box = storageService.employeesBox;
    final items = <EmployeeModel>[];
    for (final raw in box.values) {
      try {
        final map = json.decode(raw) as Map<String, dynamic>;
        items.add(EmployeeModel.fromLocalJson(map));
      } catch (_) {}
    }
    items.sort(
      (a, b) => SortUtils.compareEntities(
        isSyncedA: a.isSynced,
        isSyncedB: b.isSynced,
        idA: a.id,
        idB: b.id,
      ),
    );
    return items;
  }

  @override
  Future<List<EmployeeModel>> getCachedEmployees() async {
    return getCachedEmployeesSync();
  }

  @override
  Future<EmployeeModel?> getCachedEmployeeById(String id) async {
    var raw = storageService.employeesBox.get(id);
    if (raw == null) {
      final intId = int.tryParse(id);
      if (intId != null) {
        raw = storageService.employeesBox.get(intId);
      }
    }
    if (raw == null) {
      final mappedServerId = storageService.getServerId(id);
      if (mappedServerId != null) {
        raw = storageService.employeesBox.get(mappedServerId);
      }
    }
    if (raw == null) {
      final mappedClientId = storageService.getClientId(id);
      if (mappedClientId != null) {
        raw = storageService.employeesBox.get(mappedClientId);
      }
    }
    if (raw != null) {
      try {
        return EmployeeModel.fromLocalJson(
          json.decode(raw) as Map<String, dynamic>,
        );
      } catch (_) {}
    }

    for (final val in storageService.employeesBox.values) {
      try {
        final map = json.decode(val) as Map<String, dynamic>;
        final model = EmployeeModel.fromLocalJson(map);
        if (model.id == id ||
            storageService.getServerId(model.id) == id ||
            storageService.getClientId(model.id) == id) {
          return model;
        }
      } catch (_) {}
    }
    return null;
  }

  @override
  Future<void> cacheEmployees(List<EmployeeModel> employees) async {
    final box = storageService.employeesBox;

    final incomingIds = employees.map((e) => e.id).toSet();
    final keysToRemove = <dynamic>[];
    for (final key in box.keys) {
      final kStr = key.toString();
      final mappedServerId = storageService.getServerId(kStr);
      final isSupersededTemp =
          mappedServerId != null && incomingIds.contains(mappedServerId);
      final isLegacyIntKey = key is int && incomingIds.contains(kStr);

      if (!incomingIds.contains(kStr) || isSupersededTemp || isLegacyIntKey) {
        final raw = box.get(key);
        if (raw != null) {
          try {
            final map = json.decode(raw);
            if (map is Map) {
              if (isSupersededTemp ||
                  isLegacyIntKey ||
                  map['isSynced'] == true) {
                keysToRemove.add(key);
              }
            }
          } catch (_) {}
        }
      }
    }
    if (keysToRemove.isNotEmpty) {
      await box.deleteAll(keysToRemove);
    }

    final itemsToPut = <String, String>{};
    for (final emp in employees) {
      final merged = _mergeWithExisting(emp);
      itemsToPut[merged.id] = json.encode(merged.toLocalJson());
    }
    await box.putAll(itemsToPut);
    await storageService.setBoxHydrated('employees');
  }

  @override
  Future<void> cacheEmployee(EmployeeModel employee) async {
    final merged = _mergeWithExisting(employee);
    final box = storageService.employeesBox;
    final jsonStr = json.encode(merged.toLocalJson());

    var effectiveKey = merged.id;
    final serverId = storageService.getServerId(merged.id);
    if (serverId != null && serverId != merged.id) {
      effectiveKey = serverId;
      await box.delete(merged.id);
    }

    await box.put(effectiveKey, jsonStr);

    final intId = int.tryParse(effectiveKey);
    if (intId != null && box.containsKey(intId)) {
      await box.delete(intId);
    }
    final clientId = storageService.getClientId(effectiveKey);
    if (clientId != null &&
        clientId != effectiveKey &&
        box.containsKey(clientId)) {
      await box.delete(clientId);
    }

    await storageService.setBoxHydrated('employees');
  }

  EmployeeModel _mergeWithExisting(EmployeeModel incoming) {
    var raw = storageService.employeesBox.get(incoming.id);
    if (raw == null) {
      final intId = int.tryParse(incoming.id);
      if (intId != null) raw = storageService.employeesBox.get(intId);
    }
    if (raw == null) {
      final serverId = storageService.getServerId(incoming.id);
      if (serverId != null) raw = storageService.employeesBox.get(serverId);
    }
    if (raw == null) {
      final clientId = storageService.getClientId(incoming.id);
      if (clientId != null) raw = storageService.employeesBox.get(clientId);
    }
    if (raw == null) return incoming;
    try {
      final map = json.decode(raw) as Map<String, dynamic>;
      final existing = EmployeeModel.fromLocalJson(map);
      return incoming.copyWith(
        dailyWage: (incoming.dailyWage != null && incoming.dailyWage! > 0)
            ? incoming.dailyWage
            : existing.dailyWage,
        nationalId: incoming.nationalId ?? existing.nationalId,
        mobileNumber: incoming.mobileNumber ?? existing.mobileNumber,
      );
    } catch (_) {
      return incoming;
    }
  }

  @override
  Future<void> deleteCachedEmployee(String id) async {
    final box = storageService.employeesBox;
    final keysToDelete = <dynamic>{id};
    final intId = int.tryParse(id);
    if (intId != null) keysToDelete.add(intId);
    final serverId = storageService.getServerId(id);
    if (serverId != null) {
      keysToDelete.add(serverId);
      final sIntId = int.tryParse(serverId);
      if (sIntId != null) keysToDelete.add(sIntId);
    }
    final clientId = storageService.getClientId(id);
    if (clientId != null) {
      keysToDelete.add(clientId);
    }
    await box.deleteAll(keysToDelete);
    await storageService.setBoxHydrated('employees');
  }

  @override
  Future<void> replaceTempId(String tempId, String serverId) async {
    final box = storageService.employeesBox;
    final raw = box.get(tempId);
    if (raw != null) {
      final map = json.decode(raw) as Map<String, dynamic>;
      map['id'] = serverId;
      map['employeeId'] = int.tryParse(serverId) ?? serverId;
      map['isSynced'] = true;
      await box.put(serverId, json.encode(map));
      await box.delete(tempId);
    }
  }

  @override
  Stream<List<EmployeeModel>> watchEmployees() {
    return storageService.employeesBox.watch().asyncMap(
      (_) async => getCachedEmployees(),
    );
  }
}
