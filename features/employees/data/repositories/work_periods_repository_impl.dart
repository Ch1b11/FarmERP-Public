import 'dart:convert';

import 'package:dartz/dartz.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/di/injection_container.dart';
import '../../../../core/errors/failures.dart';
import '../../../../core/network/network_info.dart';
import '../../../../core/services/storage_service.dart';
import '../../../../core/sync/pending_mutation.dart';
import '../../../../core/sync/sync_service.dart';
import '../../../../core/utils/date_formatter.dart';
import '../../../finance/data/models/finance_account_model.dart';
import '../../../finance/data/models/ledger_transaction_model.dart';
import '../../domain/entities/work_bonus.dart';
import '../../domain/entities/work_period.dart';
import '../../domain/entities/work_period_settlement.dart';
import '../../domain/entities/work_withdrawal.dart';
import '../../domain/repositories/i_work_periods_repository.dart';
import '../datasources/work_periods_local_data_source.dart';
import '../datasources/work_periods_remote_data_source.dart';
import '../models/work_bonus_model.dart';
import '../models/work_period_model.dart';
import '../models/work_withdrawal_model.dart';

class WorkPeriodsRepositoryImpl implements IWorkPeriodsRepository {
  final IWorkPeriodsRemoteDataSource remoteDataSource;
  final IWorkPeriodsLocalDataSource localDataSource;
  final INetworkInfo networkInfo;
  final StorageService storageService;
  final SyncService? syncService;
  final Uuid uuid;

  WorkPeriodsRepositoryImpl({
    required this.remoteDataSource,
    required this.localDataSource,
    required this.networkInfo,
    required this.storageService,
    this.syncService,
    this.uuid = const Uuid(),
  });

  double _getEmployeeDailyWage(String employeeId) {
    try {
      final raw = storageService.employeesBox.get(employeeId);
      if (raw != null) {
        final decoded = json.decode(raw) as Map<String, dynamic>;
        final wage = decoded['dailyWage'] ?? decoded['DailyWage'];
        if (wage is num) return wage.toDouble();
        if (wage != null) return double.tryParse(wage.toString()) ?? 0.0;
      }
    } catch (_) {}
    return 0.0;
  }

  double _calculateWorkedDays(
    DateTime arrivalDate,
    String arrivalTimeType,
    DateTime departureDate,
  ) {
    final arrivalOnly = DateTime(
      arrivalDate.year,
      arrivalDate.month,
      arrivalDate.day,
    );
    final departureOnly = DateTime(
      departureDate.year,
      departureDate.month,
      departureDate.day,
    );
    if (departureOnly.isBefore(arrivalOnly)) return 0.0;
    final daysDiff = departureOnly.difference(arrivalOnly).inDays;
    final adjustment = arrivalTimeType == 'Morning' ? 1.0 : 0.5;
    return daysDiff + adjustment;
  }

  Future<void> _cleanUpSyncedTempWorkPeriods(String employeeId) async {
    try {
      final allLocal = await localDataSource.getAllWorkPeriods();
      for (final c in allLocal) {
        final isForEmp =
            c.employeeId == employeeId ||
            storageService.getServerId(c.employeeId) == employeeId ||
            storageService.getClientId(c.employeeId) == employeeId;
        if (isForEmp && int.tryParse(c.id) == null) {
          final serverId = storageService.getServerId(c.id);
          if (serverId != null) {
            await localDataSource.deleteCachedWorkPeriod(c.id);
          }
        }
      }
    } catch (_) {}
  }

  @override
  Future<Either<Failure, WorkPeriod?>> getActiveWorkPeriod(
    String employeeId,
  ) async {
    if (int.tryParse(employeeId) == null) {
      final cached = await localDataSource.getActiveWorkPeriod(employeeId);
      return Right(cached);
    }

    final isOnline = await networkInfo.isConnected;

    if (isOnline) {
      try {
        await _cleanUpSyncedTempWorkPeriods(employeeId);
        final remote = await remoteDataSource.getActiveWorkPeriod(employeeId);
        if (remote != null) {
          final clientId = storageService.getClientId(remote.id) ?? remote.id;

          final cachedById =
              await localDataSource.getWorkPeriodById(remote.id) ??
              await localDataSource.getWorkPeriodById(clientId);
          if (cachedById != null &&
              cachedById.departureDate != null &&
              !cachedById.isSynced) {
            return const Right(null);
          }

          final allLocal = await localDataSource.getAllWorkPeriods();
          final isCompletedLocally = allLocal.any(
            (p) =>
                p.employeeId == employeeId &&
                (p.id == remote.id || p.id == clientId) &&
                p.departureDate != null &&
                !p.isSynced,
          );
          if (isCompletedLocally) {
            return const Right(null);
          }

          final cached = await localDataSource.getActiveWorkPeriod(employeeId);
          if (cached != null && cached.departureDate != null) {
            return const Right(null);
          }

          final hasPendingFinancials =
              cached != null &&
              (!cached.isSynced ||
                  cached.totalBonuses > remote.totalBonuses ||
                  cached.totalWithdrawals > remote.totalWithdrawals);

          final effectiveBonuses =
              (hasPendingFinancials &&
                  cached.totalBonuses > remote.totalBonuses)
              ? cached.totalBonuses
              : remote.totalBonuses;
          final effectiveWithdrawals =
              (hasPendingFinancials &&
                  cached.totalWithdrawals > remote.totalWithdrawals)
              ? cached.totalWithdrawals
              : remote.totalWithdrawals;
          final effectiveTotalSalary =
              remote.totalSalary ??
              ((remote.totalWorkedDays ?? cached?.totalWorkedDays ?? 0.0) *
                  remote.dailyWage);
          final effectiveFinalSalary =
              remote.finalSalary ??
              (effectiveTotalSalary - effectiveWithdrawals + effectiveBonuses);

          final merged = WorkPeriodModel.fromEntity(
            remote.copyWith(
              totalBonuses: effectiveBonuses,
              totalWithdrawals: effectiveWithdrawals,
              totalSalary: effectiveTotalSalary,
              finalSalary: effectiveFinalSalary,
              isSynced:
                  (hasPendingFinancials &&
                      (effectiveBonuses > remote.totalBonuses ||
                          effectiveWithdrawals > remote.totalWithdrawals))
                  ? false
                  : true,
            ),
          );
          await localDataSource.cacheWorkPeriod(merged);
          return Right(merged);
        } else {
          final cached = await localDataSource.getActiveWorkPeriod(employeeId);
          if (cached != null &&
              !cached.isSynced &&
              cached.departureDate == null) {
            return Right(cached);
          }
          return const Right(null);
        }
      } catch (_) {
        final cached = await localDataSource.getActiveWorkPeriod(employeeId);
        return Right(cached);
      }
    } else {
      final cached = await localDataSource.getActiveWorkPeriod(employeeId);
      return Right(cached);
    }
  }

  @override
  Future<Either<Failure, WorkPeriod?>> getCachedActiveWorkPeriod(
    String employeeId,
  ) async {
    try {
      final cached = await localDataSource.getActiveWorkPeriod(employeeId);
      return Right(cached);
    } catch (e) {
      return Left(CacheFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, WorkPeriod>> startWorkPeriod({
    required String employeeId,
    required DateTime arrivalDate,
    required String arrivalTimeType,
  }) async {
    final tempId = uuid.v4();
    final initialWage = _getEmployeeDailyWage(employeeId);
    final optimistic = WorkPeriodModel(
      id: tempId,
      employeeId: employeeId,
      arrivalDate: arrivalDate,
      arrivalTimeType: arrivalTimeType,
      departureDate: null,
      dailyWage: initialWage,
      isSynced: false,
    );

    final resolvedEmployeeId =
        storageService.getServerId(employeeId) ?? employeeId;
    final payload = optimistic.toJson();
    payload['employeeId'] =
        int.tryParse(resolvedEmployeeId) ?? resolvedEmployeeId;

    await _queueMutation(
      method: HttpMethod.post,
      endpoint:
          '/api/v1/workforce/employees/$resolvedEmployeeId/work-periods/start',
      payload: payload,
      tempId: tempId,
    );
    await localDataSource.cacheWorkPeriod(optimistic);
    return Right(optimistic);
  }

  int _getDefaultFinancialAccountId() {
    try {
      final box = storageService.financeAccountsBox;
      int? defaultId;
      int? firstValidId;

      for (final raw in box.values) {
        try {
          final decoded = json.decode(raw) as Map<String, dynamic>;
          final rawId = decoded['id'] ?? decoded['Id'];
          final id = rawId is int
              ? rawId
              : int.tryParse(rawId?.toString() ?? '');
          final isDefault =
              decoded['isDefault'] as bool? ??
              decoded['IsDefault'] as bool? ??
              false;
          final active =
              decoded['active'] as bool? ?? decoded['Active'] as bool? ?? true;

          if (id != null && id > 0 && active) {
            firstValidId ??= id;
            if (isDefault) {
              defaultId = id;
              break;
            }
          }
        } catch (_) {}
      }

      return defaultId ?? firstValidId ?? 1;
    } catch (_) {
      return 1;
    }
  }

  @override
  Future<Either<Failure, WorkPeriod>> addWithdrawal({
    required String periodId,
    required double amount,
    required DateTime date,
    String? notes,
  }) async {
    final clientId = storageService.getClientId(periodId) ?? periodId;
    final serverId = storageService.getServerId(periodId) ?? periodId;

    final cached =
        await localDataSource.getWorkPeriodById(periodId) ??
        await localDataSource.getWorkPeriodById(clientId) ??
        await localDataSource.getWorkPeriodById(serverId);

    WorkPeriodModel? updated;
    if (cached != null) {
      final newWithdrawals = cached.totalWithdrawals + amount;
      final newTotalSalary =
          cached.totalSalary ??
          (cached.totalWorkedDays ?? 0.0) * cached.dailyWage;
      final newFinalSalary =
          newTotalSalary - newWithdrawals + cached.totalBonuses;
      updated = WorkPeriodModel.fromEntity(
        cached.copyWith(
          totalWithdrawals: newWithdrawals,
          finalSalary: newFinalSalary,
          isSynced: false,
        ),
      );
    }

    final resolvedPeriodId = storageService.getServerId(periodId) ?? periodId;
    final accountIntId = _getDefaultFinancialAccountId();
    final accIdStr = accountIntId.toString();

    FinanceAccountModel? account;
    final rawAcc = storageService.financeAccountsBox.get(accIdStr);
    if (rawAcc != null) {
      try {
        final decoded = json.decode(rawAcc);
        final hasExplicitBalance = (decoded is Map) &&
            (decoded.containsKey('currentBalance') ||
                decoded.containsKey('CurrentBalance') ||
                decoded.containsKey('balance') ||
                decoded.containsKey('Balance'));
        if (hasExplicitBalance) {
          account = FinanceAccountModel.fromLocalJson(
            Map<String, dynamic>.from(decoded),
          );
        }
      } catch (_) {}
    }
    if (account != null && account.balance < amount) {
      return const Left(
        ValidationFailure(
          'Insufficient funds in the selected financial account.',
        ),
      );
    }
    if (account != null) {
      final updatedAcc = account.copyWith(
        balance: account.balance - amount,
        isSynced: false,
      );
      await storageService.financeAccountsBox.put(
        accIdStr,
        json.encode(updatedAcc.toLocalJson()),
      );
    }
    final optimisticTx = LedgerTransactionModel(
      id: -DateTime.now().millisecondsSinceEpoch,
      accountId: accountIntId,
      type: 'Expense',
      amount: amount,
      date: date,
      description: notes ?? 'Employee Withdrawal - Period #$periodId',
      category: 'Employee Withdrawal',
      source: account?.name ?? 'Account #$accountIntId',
      notes: notes,
      isSynced: false,
    );
    try {
      await storageService.financeLedgerBox.put(
        optimisticTx.id.toString(),
        json.encode(optimisticTx.toLocalJson()),
      );
    } catch (_) {}

    final tempWithdrawalId = uuid.v4();
    final optimisticWithdrawal = WorkWithdrawalModel(
      id: tempWithdrawalId,
      workPeriodId: periodId,
      date: date,
      amount: amount,
      notes: notes,
      financialAccountId: accountIntId,
      financialAccountName: account?.name,
      isSynced: false,
    );
    await localDataSource.cacheWithdrawal(optimisticWithdrawal);

    final mutationPayload = {
      'date': DateFormatter.toApiUtcIso8601String(date),
      'amount': amount,
      'financialAccountId': accountIntId,
      if (notes != null && notes.isNotEmpty) 'notes': notes,
    };
    await _queueMutation(
      method: HttpMethod.post,
      endpoint: '/api/v1/workforce/work-periods/$resolvedPeriodId/withdrawals',
      payload: mutationPayload,
      tempId: tempWithdrawalId,
      parentId: periodId,
    );
    if (updated != null) {
      await localDataSource.cacheWorkPeriod(updated);
      syncService?.processQueue();
      return Right(updated);
    }
    syncService?.processQueue();
    return const Left(CacheFailure('Work period not found in local cache'));
  }

  @override
  Future<Either<Failure, WorkPeriod>> addBonus({
    required String periodId,
    required double amount,
    required DateTime date,
    String? notes,
  }) async {
    final clientId = storageService.getClientId(periodId) ?? periodId;
    final serverId = storageService.getServerId(periodId) ?? periodId;

    final cached =
        await localDataSource.getWorkPeriodById(periodId) ??
        await localDataSource.getWorkPeriodById(clientId) ??
        await localDataSource.getWorkPeriodById(serverId);

    WorkPeriodModel? updated;
    if (cached != null) {
      final newBonuses = cached.totalBonuses + amount;
      final newTotalSalary =
          cached.totalSalary ??
          (cached.totalWorkedDays ?? 0.0) * cached.dailyWage;
      final newFinalSalary =
          newTotalSalary - cached.totalWithdrawals + newBonuses;
      updated = WorkPeriodModel.fromEntity(
        cached.copyWith(
          totalBonuses: newBonuses,
          finalSalary: newFinalSalary,
          isSynced: false,
        ),
      );
    }

    final resolvedPeriodId = storageService.getServerId(periodId) ?? periodId;
    final tempBonusId = uuid.v4();
    final optimisticBonus = WorkBonusModel(
      id: tempBonusId,
      workPeriodId: periodId,
      date: date,
      amount: amount,
      notes: notes,
      isSynced: false,
    );
    await localDataSource.cacheBonus(optimisticBonus);

    final mutationPayload = {
      'date': DateFormatter.toApiUtcIso8601String(date),
      'amount': amount,
      if (notes != null && notes.isNotEmpty) 'notes': notes,
    };
    await _queueMutation(
      method: HttpMethod.post,
      endpoint: '/api/v1/workforce/work-periods/$resolvedPeriodId/bonuses',
      payload: mutationPayload,
      tempId: tempBonusId,
      parentId: periodId,
    );
    if (updated != null) {
      await localDataSource.cacheWorkPeriod(updated);
      syncService?.processQueue();
      return Right(updated);
    }
    syncService?.processQueue();
    return const Left(CacheFailure('Work period not found in local cache'));
  }

  @override
  Future<Either<Failure, WorkPeriod>> completeAndSettlePeriod({
    required String periodId,
    required DateTime departureDate,
    required String accountId,
  }) async {
    final clientId = storageService.getClientId(periodId) ?? periodId;
    final serverId = storageService.getServerId(periodId) ?? periodId;

    var cached =
        await localDataSource.getWorkPeriodById(periodId) ??
        await localDataSource.getWorkPeriodById(clientId) ??
        await localDataSource.getWorkPeriodById(serverId);

    if (cached == null) {
      final allLocal = await localDataSource.getAllWorkPeriods();
      for (final p in allLocal) {
        if (p.id == periodId || p.id == clientId || p.id == serverId) {
          cached = p;
          break;
        }
      }
    }

    // Cached finalSalary can be stale after offline bonuses or withdrawals; recalculate.
    final totalWithdrawals = cached?.totalWithdrawals ?? 0.0;
    final totalBonuses = cached?.totalBonuses ?? 0.0;

    double workedDays = cached?.totalWorkedDays ?? 0.0;
    if ((workedDays == 0.0 || workedDays.isNaN) && cached != null) {
      workedDays = _calculateWorkedDays(
        cached.arrivalDate,
        cached.arrivalTimeType,
        departureDate,
      );
    }

    var dailyWage = cached?.dailyWage ?? 0.0;
    if (dailyWage == 0.0 && cached != null) {
      dailyWage = _getEmployeeDailyWage(cached.employeeId);
    }

    final totalSalary = workedDays * dailyWage;
    final finalSalary = totalSalary - totalWithdrawals + totalBonuses;

    var accountIntId = int.tryParse(accountId);
    if (accountIntId == null || accountIntId <= 0) {
      accountIntId = _getDefaultFinancialAccountId();
    }

    if (finalSalary > 0) {
      final accIdStr = accountIntId.toString();
      FinanceAccountModel? account;
      final rawAcc = storageService.financeAccountsBox.get(accIdStr);
      if (rawAcc != null) {
        try {
          final decoded = json.decode(rawAcc);
          final hasExplicitBalance = (decoded is Map) &&
              (decoded.containsKey('currentBalance') ||
                  decoded.containsKey('CurrentBalance') ||
                  decoded.containsKey('balance') ||
                  decoded.containsKey('Balance'));
          if (hasExplicitBalance) {
            account = FinanceAccountModel.fromLocalJson(
              Map<String, dynamic>.from(decoded),
            );
          }
        } catch (_) {}
      }
      if (account != null && account.balance < finalSalary) {
        return const Left(
          ValidationFailure(
            'Insufficient funds in the selected financial account.',
          ),
        );
      }
      if (account != null) {
        final updatedAcc = account.copyWith(
          balance: account.balance - finalSalary,
          isSynced: false,
        );
        await storageService.financeAccountsBox.put(
          accIdStr,
          json.encode(updatedAcc.toLocalJson()),
        );
      }
      final optimisticTx = LedgerTransactionModel(
        id: -DateTime.now().millisecondsSinceEpoch,
        accountId: accountIntId,
        type: 'Expense',
        amount: finalSalary,
        date: departureDate,
        description: 'Employee Salary Settlement - Period #$periodId',
        category: 'Employee Salary',
        source: account?.name ?? 'Account #$accountIntId',
        notes: 'Settlement on completion',
        isSynced: false,
      );
      try {
        await storageService.financeLedgerBox.put(
          optimisticTx.id.toString(),
          json.encode(optimisticTx.toLocalJson()),
        );
      } catch (_) {}
    }

    final updated = WorkPeriodModel(
      id: cached?.id ?? periodId,
      employeeId: cached?.employeeId ?? '',
      arrivalDate: cached?.arrivalDate ?? DateTime.now(),
      arrivalTimeType: cached?.arrivalTimeType ?? 'Morning',
      departureDate: departureDate,
      dailyWage: dailyWage,
      totalWithdrawals: totalWithdrawals,
      totalBonuses: totalBonuses,
      totalWorkedDays: workedDays,
      totalSalary: totalSalary,
      finalSalary: finalSalary,
      isSynced: false,
    );

    final resolvedPeriodId = storageService.getServerId(periodId) ?? periodId;

    await _queueMutation(
      method: HttpMethod.post,
      endpoint: '/api/v1/workforce/work-periods/$resolvedPeriodId/complete',
      payload: {
        'departureDate': DateFormatter.toApiUtcIso8601String(departureDate),
      },
      parentId: periodId,
    );

    await _queueMutation(
      method: HttpMethod.post,
      endpoint: '/api/v1/workforce/work-periods/$resolvedPeriodId/settle',
      payload: {
        'financialAccountId': accountIntId,
        'notes': 'Settlement on completion',
      },
      parentId: periodId,
    );

    await localDataSource.cacheWorkPeriod(updated);
    syncService?.processQueue();
    return Right(updated);
  }

  @override
  Future<Either<Failure, List<WorkPeriod>>> getWorkPeriodHistory(
    String employeeId,
  ) async {
    if (int.tryParse(employeeId) == null) {
      final cached = await localDataSource.getWorkPeriodHistory(employeeId);
      return Right(cached);
    }

    final isOnline = await networkInfo.isConnected;
    if (isOnline) {
      try {
        final remote = await remoteDataSource.getWorkPeriodHistory(employeeId);
        final mergedList = <WorkPeriod>[];

        for (final period in remote) {
          final cached = await localDataSource.getWorkPeriodById(period.id);
          final hasPendingFinancials =
              cached != null &&
              (!cached.isSynced ||
                  cached.totalBonuses > period.totalBonuses ||
                  cached.totalWithdrawals > period.totalWithdrawals);

          final effectiveWorkedDays =
              (cached != null &&
                  !cached.isSynced &&
                  (cached.totalWorkedDays ?? 0) > 0)
              ? cached.totalWorkedDays
              : (period.totalWorkedDays ?? cached?.totalWorkedDays);

          final effectiveDailyWage =
              (cached != null && !cached.isSynced && cached.dailyWage > 0)
              ? cached.dailyWage
              : (period.dailyWage > 0
                    ? period.dailyWage
                    : (cached?.dailyWage ?? _getEmployeeDailyWage(employeeId)));

          final effectiveBonuses =
              (hasPendingFinancials &&
                  cached.totalBonuses > period.totalBonuses)
              ? cached.totalBonuses
              : period.totalBonuses;
          final effectiveWithdrawals =
              (hasPendingFinancials &&
                  cached.totalWithdrawals > period.totalWithdrawals)
              ? cached.totalWithdrawals
              : period.totalWithdrawals;

          final effectiveTotalSalary =
              (cached != null &&
                  !cached.isSynced &&
                  cached.totalSalary != null &&
                  cached.totalSalary! > 0)
              ? cached.totalSalary!
              : (period.totalSalary ??
                    ((effectiveWorkedDays ?? 0.0) * effectiveDailyWage));

          final effectiveFinalSalary =
              (cached != null && !cached.isSynced && cached.finalSalary != null)
              ? cached.finalSalary!
              : (period.finalSalary ??
                    (effectiveTotalSalary -
                        effectiveWithdrawals +
                        effectiveBonuses));

          final isPeriodSynced =
              !(hasPendingFinancials || (cached != null && !cached.isSynced));

          final merged = WorkPeriodModel.fromEntity(
            period.copyWith(
              departureDate: period.departureDate ?? cached?.departureDate,
              totalWorkedDays: effectiveWorkedDays,
              dailyWage: effectiveDailyWage,
              totalBonuses: effectiveBonuses,
              totalWithdrawals: effectiveWithdrawals,
              totalSalary: effectiveTotalSalary,
              finalSalary: effectiveFinalSalary,
              isSynced: isPeriodSynced,
            ),
          );
          mergedList.add(merged);
        }

        await _cleanUpSyncedTempWorkPeriods(employeeId);

        final allLocal = await localDataSource.getAllWorkPeriods();
        final remoteIds = remote.map((p) => p.id).toSet();
        for (final p in remote) {
          final clientId = storageService.getClientId(p.id);
          if (clientId != null) remoteIds.add(clientId);
        }

        for (final c in allLocal) {
          final isForEmployee =
              c.employeeId == employeeId ||
              storageService.getServerId(c.employeeId) == employeeId ||
              storageService.getClientId(c.employeeId) == employeeId;
          if (!isForEmployee || c.departureDate == null) {
            continue;
          }

          final serverId = storageService.getServerId(c.id);
          if (remoteIds.contains(c.id) ||
              (serverId != null && remoteIds.contains(serverId))) {
            if (int.tryParse(c.id) == null) {
              await localDataSource.deleteCachedWorkPeriod(c.id);
            }
            continue;
          }

          if (c.isSynced) {
            await localDataSource.deleteCachedWorkPeriod(c.id);
            continue;
          }

          final isDuplicateInRemote = remote.any(
            (r) =>
                r.arrivalDate.isAtSameMomentAs(c.arrivalDate) &&
                r.departureDate != null &&
                r.departureDate!.isAtSameMomentAs(c.departureDate!),
          );
          if (isDuplicateInRemote) {
            if (int.tryParse(c.id) == null) {
              await localDataSource.deleteCachedWorkPeriod(c.id);
            }
            continue;
          }

          var workedDays = c.totalWorkedDays ?? 0.0;
          if (workedDays == 0.0) {
            workedDays = _calculateWorkedDays(
              c.arrivalDate,
              c.arrivalTimeType,
              c.departureDate!,
            );
          }
          var dailyWage = c.dailyWage;
          if (dailyWage == 0.0) {
            dailyWage = _getEmployeeDailyWage(employeeId);
          }
          final totalSalary = (c.totalSalary != null && c.totalSalary! > 0)
              ? c.totalSalary!
              : (workedDays * dailyWage);
          final finalSalary = (c.finalSalary != null && c.finalSalary! != 0.0)
              ? c.finalSalary!
              : (totalSalary - c.totalWithdrawals + c.totalBonuses);
          final completeModel = WorkPeriodModel.fromEntity(
            c.copyWith(
              totalWorkedDays: workedDays,
              dailyWage: dailyWage,
              totalSalary: totalSalary,
              finalSalary: finalSalary,
            ),
          );
          mergedList.add(completeModel);
        }

        final modelsToCache = mergedList
            .map(
              (p) => p is WorkPeriodModel ? p : WorkPeriodModel.fromEntity(p),
            )
            .toList();
        await localDataSource.cacheWorkPeriods(
          modelsToCache,
          employeeId: employeeId,
        );

        mergedList.sort((a, b) => b.arrivalDate.compareTo(a.arrivalDate));
        return Right(mergedList);
      } catch (_) {
        final cached = await localDataSource.getWorkPeriodHistory(employeeId);
        return Right(cached);
      }
    } else {
      final cached = await localDataSource.getWorkPeriodHistory(employeeId);
      return Right(cached);
    }
  }

  @override
  Future<Either<Failure, List<WorkPeriod>>> getCachedWorkPeriodHistory(
    String employeeId,
  ) async {
    try {
      final cached = await localDataSource.getWorkPeriodHistory(employeeId);
      return Right(cached);
    } catch (e) {
      return Left(CacheFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, void>> discardOfflineWorkPeriod(
    String periodId,
  ) async {
    try {
      await localDataSource.deleteCachedWorkPeriod(periodId);

      await storageService.purgePendingMutationsForTempId(periodId);
      final clientId = storageService.getClientId(periodId);
      if (clientId != null && clientId != periodId) {
        await storageService.purgePendingMutationsForTempId(clientId);
      }

      return const Right(null);
    } catch (e) {
      return Left(CacheFailure(e.toString()));
    }
  }

  @override
  Stream<List<WorkPeriod>> watchWorkPeriods() {
    return localDataSource.watchWorkPeriods().map((models) => models.toList());
  }

  @override
  Stream<List<WorkPeriod>> watchWorkPeriodHistory(String employeeId) {
    return localDataSource
        .watchWorkPeriodHistory(employeeId)
        .map((models) => models.toList());
  }

  @override
  Stream<WorkPeriod?> watchActiveWorkPeriod(String employeeId) {
    return localDataSource.watchActiveWorkPeriod(employeeId);
  }

  @override
  Stream<List<WorkWithdrawal>> watchWithdrawals(String periodId) {
    return localDataSource.watchWithdrawals(periodId);
  }

  @override
  Stream<List<WorkBonus>> watchBonuses(String periodId) {
    return localDataSource.watchBonuses(periodId);
  }

  @override
  Future<Either<Failure, List<WorkWithdrawal>>> getCachedWithdrawals(
    String periodId,
  ) async {
    try {
      return Right(await localDataSource.getWithdrawals(periodId));
    } catch (e) {
      return Left(CacheFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, List<WorkWithdrawal>>> getWithdrawals(
    String periodId,
  ) async {
    final resolvedPeriodId = storageService.getServerId(periodId) ?? periodId;
    if (int.tryParse(resolvedPeriodId) == null) {
      return Right(await localDataSource.getWithdrawals(periodId));
    }
    if (await networkInfo.isConnected) {
      try {
        final remote = await remoteDataSource.getWithdrawals(resolvedPeriodId);
        await localDataSource.cacheWithdrawals(periodId, remote);
        return Right(await localDataSource.getWithdrawals(periodId));
      } catch (_) {
        return Right(await localDataSource.getWithdrawals(periodId));
      }
    }
    return Right(await localDataSource.getWithdrawals(periodId));
  }

  FinanceAccountModel? _readAccount(int accountId) {
    try {
      if (!storageService.financeAccountsBox.isOpen) return null;
      final raw = storageService.financeAccountsBox.get(accountId.toString());
      if (raw == null) return null;
      final map = json.decode(raw) as Map<String, dynamic>;
      return FinanceAccountModel.fromLocalJson(map);
    } catch (_) {
      return null;
    }
  }

  Future<void> _saveAccountBalance(
    FinanceAccountModel account,
    double newBalance,
  ) async {
    try {
      if (!storageService.financeAccountsBox.isOpen) return;
      final updated = account.copyWith(balance: newBalance, isSynced: false);
      await storageService.financeAccountsBox.put(
        account.id.toString(),
        json.encode(updated.toLocalJson()),
      );
    } catch (_) {}
  }

  Future<void> _adjustWorkPeriodTotals({
    required String periodId,
    double withdrawalDelta = 0.0,
    double bonusDelta = 0.0,
  }) async {
    final clientId = storageService.getClientId(periodId) ?? periodId;
    final serverId = storageService.getServerId(periodId) ?? periodId;
    final cached =
        await localDataSource.getWorkPeriodById(periodId) ??
        await localDataSource.getWorkPeriodById(clientId) ??
        await localDataSource.getWorkPeriodById(serverId);
    if (cached == null) return;

    final newWithdrawals = (cached.totalWithdrawals + withdrawalDelta).clamp(
      0.0,
      double.infinity,
    );
    final newBonuses = (cached.totalBonuses + bonusDelta).clamp(
      0.0,
      double.infinity,
    );
    final totalSalary =
        cached.totalSalary ??
        (cached.totalWorkedDays ?? 0.0) * cached.dailyWage;
    final newFinal = totalSalary - newWithdrawals + newBonuses;

    await localDataSource.cacheWorkPeriod(
      WorkPeriodModel.fromEntity(
        cached.copyWith(
          totalWithdrawals: newWithdrawals,
          totalBonuses: newBonuses,
          finalSalary: newFinal,
          isSynced: false,
        ),
      ),
    );
  }

  Future<void> _updateOrDeleteWithdrawalLedger({
    required String withdrawalId,
    required double oldAmount,
    double? newAmount,
    int? newAccountId,
    String? newAccountName,
    DateTime? newDate,
    String? newNotes,
    bool delete = false,
  }) async {
    try {
      if (!storageService.financeLedgerBox.isOpen) return;
      final tag = '[Withdrawal:$withdrawalId]';
      final box = storageService.financeLedgerBox;
      dynamic matchedKey;
      LedgerTransactionModel? matchedTx;

      for (final key in box.keys) {
        final raw = box.get(key);
        if (raw == null) continue;
        final map = json.decode(raw) as Map<String, dynamic>;
        final tx = LedgerTransactionModel.fromLocalJson(map);
        final notesMatch = tx.notes?.contains(tag) == true;
        final offlineMatch =
            !tx.isSynced &&
            tx.category == 'Employee Withdrawal' &&
            (tx.amount - oldAmount).abs() < 0.001;
        if (notesMatch || offlineMatch) {
          matchedKey = key;
          matchedTx = tx;
          if (notesMatch) break;
        }
      }

      if (matchedKey == null || matchedTx == null) return;
      if (delete) {
        await box.delete(matchedKey);
      } else {
        final updatedTx = LedgerTransactionModel(
          id: matchedTx.id,
          accountId: newAccountId ?? matchedTx.accountId,
          type: matchedTx.type,
          amount: newAmount ?? matchedTx.amount,
          date: newDate ?? matchedTx.date,
          description:
              newNotes ?? matchedTx.description,
          category: matchedTx.category,
          source: newAccountName ?? matchedTx.source,
          notes: '$tag Employee withdrawal${newNotes != null ? ' - $newNotes' : ''}',
          isSynced: false,
        );
        await box.put(matchedKey, json.encode(updatedTx.toLocalJson()));
      }
    } catch (_) {}
  }

  @override
  Future<Either<Failure, WorkWithdrawal>> updateWithdrawal({
    required String withdrawalId,
    required String periodId,
    required DateTime date,
    required double amount,
    required int financialAccountId,
    String? notes,
  }) async {
    if (amount <= 0) {
      return const Left(
        ValidationFailure('Amount must be greater than zero.'),
      );
    }
    final existing = await localDataSource.getWithdrawalById(withdrawalId);
    if (existing == null) {
      return const Left(CacheFailure('Withdrawal not found in local cache.'));
    }

    final oldAccId = existing.financialAccountId;
    final oldAcc = oldAccId != null ? _readAccount(oldAccId) : null;
    final newAcc = _readAccount(financialAccountId);

    if (newAcc != null) {
      final availableBalance = (oldAccId == financialAccountId)
          ? (newAcc.balance + existing.amount)
          : newAcc.balance;
      if (availableBalance < amount) {
        return Left(
          ValidationFailure(
            'Insufficient funds in account. Available: EGP ${availableBalance.toStringAsFixed(2)}',
          ),
        );
      }
    }

    if (oldAccId == financialAccountId && newAcc != null) {
      await _saveAccountBalance(
        newAcc,
        newAcc.balance + existing.amount - amount,
      );
    } else {
      if (oldAcc != null) {
        await _saveAccountBalance(oldAcc, oldAcc.balance + existing.amount);
      }
      if (newAcc != null) {
        await _saveAccountBalance(newAcc, newAcc.balance - amount);
      }
    }

    final delta = amount - existing.amount;
    await _adjustWorkPeriodTotals(periodId: periodId, withdrawalDelta: delta);
    await _updateOrDeleteWithdrawalLedger(
      withdrawalId: withdrawalId,
      oldAmount: existing.amount,
      newAmount: amount,
      newAccountId: financialAccountId,
      newAccountName: newAcc?.name,
      newDate: date,
      newNotes: notes,
    );

    final updated = WorkWithdrawalModel.fromEntity(
      existing.copyWith(
        date: date,
        amount: amount,
        financialAccountId: financialAccountId,
        financialAccountName: newAcc?.name ?? existing.financialAccountName,
        notes: notes,
        isSynced: false,
      ),
    );
    await localDataSource.cacheWithdrawal(updated);

    final resolvedId = storageService.getServerId(withdrawalId) ?? withdrawalId;
    final isUnsyncedTemp = int.tryParse(resolvedId) == null;

    var updatedPendingPost = false;
    if (isUnsyncedTemp) {
      try {
        final queue = storageService.mutationQueueBox;
        if (queue.isOpen) {
          for (final key in queue.keys) {
            final raw = queue.get(key);
            if (raw == null) continue;
            final map = json.decode(raw) as Map<String, dynamic>;
            if (map['tempId']?.toString() == withdrawalId &&
                map['method']?.toString().toLowerCase() == 'post') {
              map['payload'] = updated.toUpdateJson();
              await queue.put(key, json.encode(map));
              updatedPendingPost = true;
              break;
            }
          }
        }
      } catch (_) {}
    }

    if (!updatedPendingPost) {
      await _queueMutation(
        method: HttpMethod.put,
        endpoint: '/api/v1/workforce/withdrawals/$resolvedId',
        payload: updated.toUpdateJson(),
        parentId: periodId,
        collection: 'work_withdrawals',
      );
    }

    return Right(updated);
  }

  @override
  Future<Either<Failure, void>> deleteWithdrawal({
    required String withdrawalId,
    required String periodId,
  }) async {
    final existing = await localDataSource.getWithdrawalById(withdrawalId);
    if (existing == null) {
      return const Left(CacheFailure('Withdrawal not found in local cache.'));
    }

    if (existing.financialAccountId != null) {
      final acc = _readAccount(existing.financialAccountId!);
      if (acc != null) {
        await _saveAccountBalance(acc, acc.balance + existing.amount);
      }
    }
    await _updateOrDeleteWithdrawalLedger(
      withdrawalId: withdrawalId,
      oldAmount: existing.amount,
      delete: true,
    );

    await _adjustWorkPeriodTotals(
      periodId: periodId,
      withdrawalDelta: -existing.amount,
    );
    await localDataSource.deleteCachedWithdrawal(withdrawalId);

    final resolvedId = storageService.getServerId(withdrawalId) ?? withdrawalId;
    if (int.tryParse(resolvedId) == null) {
      try {
        await storageService.purgePendingMutationsForTempId(withdrawalId);
      } catch (_) {}
      return const Right(null);
    }

    await _queueMutation(
      method: HttpMethod.delete,
      endpoint: '/api/v1/workforce/withdrawals/$resolvedId',
      parentId: periodId,
      collection: 'work_withdrawals',
    );
    return const Right(null);
  }

  @override
  Future<Either<Failure, List<WorkBonus>>> getCachedBonuses(
    String periodId,
  ) async {
    try {
      return Right(await localDataSource.getBonuses(periodId));
    } catch (e) {
      return Left(CacheFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, List<WorkBonus>>> getBonuses(String periodId) async {
    final resolvedPeriodId = storageService.getServerId(periodId) ?? periodId;
    if (int.tryParse(resolvedPeriodId) == null) {
      return Right(await localDataSource.getBonuses(periodId));
    }
    if (await networkInfo.isConnected) {
      try {
        final remote = await remoteDataSource.getBonuses(resolvedPeriodId);
        await localDataSource.cacheBonuses(periodId, remote);
        return Right(await localDataSource.getBonuses(periodId));
      } catch (_) {
        return Right(await localDataSource.getBonuses(periodId));
      }
    }
    return Right(await localDataSource.getBonuses(periodId));
  }

  @override
  Future<Either<Failure, WorkBonus>> updateBonus({
    required String bonusId,
    required String periodId,
    required DateTime date,
    required double amount,
    String? notes,
  }) async {
    if (amount <= 0) {
      return const Left(
        ValidationFailure('Amount must be greater than zero.'),
      );
    }
    final existing = await localDataSource.getBonusById(bonusId);
    if (existing == null) {
      return const Left(CacheFailure('Bonus not found in local cache.'));
    }

    // Accrued only: do not modify finance accounts or ledger.
    final delta = amount - existing.amount;
    await _adjustWorkPeriodTotals(periodId: periodId, bonusDelta: delta);

    final updated = WorkBonusModel.fromEntity(
      existing.copyWith(
        date: date,
        amount: amount,
        notes: notes,
        isSynced: false,
      ),
    );
    await localDataSource.cacheBonus(updated);

    final resolvedId = storageService.getServerId(bonusId) ?? bonusId;
    var updatedPendingPost = false;
    if (int.tryParse(resolvedId) == null) {
      try {
        final queue = storageService.mutationQueueBox;
        if (queue.isOpen) {
          for (final key in queue.keys) {
            final raw = queue.get(key);
            if (raw == null) continue;
            final map = json.decode(raw) as Map<String, dynamic>;
            if (map['tempId']?.toString() == bonusId &&
                map['method']?.toString().toLowerCase() == 'post') {
              map['payload'] = updated.toUpdateJson();
              await queue.put(key, json.encode(map));
              updatedPendingPost = true;
              break;
            }
          }
        }
      } catch (_) {}
    }

    if (!updatedPendingPost) {
      await _queueMutation(
        method: HttpMethod.put,
        endpoint: '/api/v1/workforce/bonuses/$resolvedId',
        payload: updated.toUpdateJson(),
        parentId: periodId,
        collection: 'work_bonuses',
      );
    }

    return Right(updated);
  }

  @override
  Future<Either<Failure, void>> deleteBonus({
    required String bonusId,
    required String periodId,
  }) async {
    final existing = await localDataSource.getBonusById(bonusId);
    if (existing == null) {
      return const Left(CacheFailure('Bonus not found in local cache.'));
    }

    // Accrued only: do not modify finance accounts or ledger.
    await _adjustWorkPeriodTotals(
      periodId: periodId,
      bonusDelta: -existing.amount,
    );
    await localDataSource.deleteCachedBonus(bonusId);

    final resolvedId = storageService.getServerId(bonusId) ?? bonusId;
    if (int.tryParse(resolvedId) == null) {
      try {
        await storageService.purgePendingMutationsForTempId(bonusId);
      } catch (_) {}
      return const Right(null);
    }

    await _queueMutation(
      method: HttpMethod.delete,
      endpoint: '/api/v1/workforce/bonuses/$resolvedId',
      parentId: periodId,
      collection: 'work_bonuses',
    );
    return const Right(null);
  }

  @override
  Future<Either<Failure, WorkPeriodSettlement?>> getSettlementDetails(
    String periodId,
  ) async {
    final resolvedPeriodId = storageService.getServerId(periodId) ?? periodId;
    final cached = await localDataSource.getCachedSettlement(resolvedPeriodId);

    if (int.tryParse(resolvedPeriodId) == null) {
      return Right(cached);
    }

    if (await networkInfo.isConnected) {
      try {
        final remote = await remoteDataSource.getSettlementDetails(
          resolvedPeriodId,
        );
        if (remote != null) {
          await localDataSource.cacheSettlement(remote);
          return Right(remote);
        }
        return Right(cached);
      } catch (_) {
        return Right(cached);
      }
    }
    return Right(cached);
  }

  Future<void> _queueMutation({
    required HttpMethod method,
    required String endpoint,
    Map<String, dynamic>? payload,
    String? tempId,
    String? parentId,
    String collection = 'work_periods',
  }) async {
    int? activeFarmId;
    try {
      activeFarmId = storageService.activeFarmId;
    } catch (_) {}
    final mutation = PendingMutation(
      id: uuid.v4(),
      method: method,
      endpoint: endpoint,
      payload: payload,
      timestamp: DateTime.now().toUtc(),
      tempId: tempId,
      parentId: parentId,
      collection: collection,
      farmId: activeFarmId,
    );
    await storageService.addMutation(
      mutation.id,
      json.encode(mutation.toJson()),
    );
    final sync =
        syncService ??
        (sl.isRegistered<SyncService>() ? sl<SyncService>() : null);
    sync?.processQueue();
  }
}
