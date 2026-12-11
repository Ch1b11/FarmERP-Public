import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/errors/failures.dart';
import '../../domain/entities/employee.dart';
import '../../../finance/domain/entities/finance_account.dart';
import '../../../finance/domain/usecases/get_finance_accounts_usecase.dart';
import '../../domain/entities/work_bonus.dart';
import '../../domain/entities/work_period.dart';
import '../../domain/entities/work_withdrawal.dart';
import '../../domain/usecases/add_bonus_usecase.dart';
import '../../domain/usecases/add_withdrawal_usecase.dart';
import '../../domain/usecases/complete_and_settle_period_usecase.dart';
import '../../domain/usecases/deactivate_employee_usecase.dart';
import '../../domain/usecases/delete_employee_usecase.dart';
import '../../domain/usecases/discard_offline_work_period_usecase.dart';
import '../../domain/usecases/get_active_work_period_usecase.dart';
import '../../domain/usecases/get_employee_by_id_usecase.dart';
import '../../domain/usecases/get_work_period_history_usecase.dart';
import '../../domain/usecases/manage_work_period_financials_usecase.dart';
import '../../domain/usecases/reactivate_employee_usecase.dart';
import '../../domain/usecases/start_work_period_usecase.dart';
import 'employee_profile_event.dart';
import 'employee_profile_state.dart';

class EmployeeProfileBloc
    extends Bloc<EmployeeProfileEvent, EmployeeProfileState> {
  final GetEmployeeByIdUseCase getEmployeeByIdUseCase;
  final GetActiveWorkPeriodUseCase getActiveWorkPeriodUseCase;
  final GetWorkPeriodHistoryUseCase getWorkPeriodHistoryUseCase;
  final GetFinanceAccountsUseCase getFinanceAccountsUseCase;
  final StartWorkPeriodUseCase startWorkPeriodUseCase;
  final AddWithdrawalUseCase addWithdrawalUseCase;
  final AddBonusUseCase addBonusUseCase;
  final CompleteAndSettlePeriodUseCase completeAndSettlePeriodUseCase;
  final DeleteEmployeeUseCase deleteEmployeeUseCase;
  final DeactivateEmployeeUseCase deactivateEmployeeUseCase;
  final ReactivateEmployeeUseCase? reactivateEmployeeUseCase;
  final DiscardOfflineWorkPeriodUseCase? discardOfflineWorkPeriodUseCase;
  final ManageWorkPeriodFinancialsUseCase? manageWorkPeriodFinancialsUseCase;

  StreamSubscription<List<WorkPeriod>>? _historySubscription;
  StreamSubscription<WorkPeriod?>? _activePeriodSubscription;
  StreamSubscription<List<WorkWithdrawal>>? _withdrawalsSubscription;
  StreamSubscription<List<WorkBonus>>? _bonusesSubscription;
  String? _watchedPeriodId;

  EmployeeProfileBloc({
    required this.getEmployeeByIdUseCase,
    required this.getActiveWorkPeriodUseCase,
    required this.getWorkPeriodHistoryUseCase,
    required this.getFinanceAccountsUseCase,
    required this.startWorkPeriodUseCase,
    required this.addWithdrawalUseCase,
    required this.addBonusUseCase,
    required this.completeAndSettlePeriodUseCase,
    required this.deleteEmployeeUseCase,
    required this.deactivateEmployeeUseCase,
    this.reactivateEmployeeUseCase,
    this.discardOfflineWorkPeriodUseCase,
    this.manageWorkPeriodFinancialsUseCase,
  }) : super(EmployeeProfileInitial()) {
    on<ProfileLoadRequested>(_onProfileLoadRequested);
    on<ProfileDeleteRequested>(_onProfileDeleteRequested);
    on<ProfileDeactivateRequested>(_onProfileDeactivateRequested);
    on<ProfileReactivateRequested>(_onProfileReactivateRequested);
    on<StartWorkPeriodSubmitted>(_onStartWorkPeriodSubmitted);
    on<WithdrawalSubmitted>(_onWithdrawalSubmitted);
    on<BonusSubmitted>(_onBonusSubmitted);
    on<UpdateWithdrawalSubmitted>(_onUpdateWithdrawalSubmitted);
    on<DeleteWithdrawalRequested>(_onDeleteWithdrawalRequested);
    on<UpdateBonusSubmitted>(_onUpdateBonusSubmitted);
    on<DeleteBonusRequested>(_onDeleteBonusRequested);
    on<LoadPeriodSettlementRequested>(_onLoadPeriodSettlementRequested);
    on<PeriodWithdrawalsUpdated>(_onPeriodWithdrawalsUpdated);
    on<PeriodBonusesUpdated>(_onPeriodBonusesUpdated);
    on<PeriodCompletionSubmitted>(_onPeriodCompletionSubmitted);
    on<DiscardWorkPeriodRequested>(_onDiscardWorkPeriodRequested);
    on<WorkHistoryUpdated>(_onWorkHistoryUpdated);
    on<ActivePeriodUpdated>(_onActivePeriodUpdated);
  }

  Future<void> _subscribeAndFetchPeriodFinancials(
    String? periodId, {
    bool fetchRemote = true,
  }) async {
    final manager = manageWorkPeriodFinancialsUseCase;
    if (manager == null) return;
    if (periodId == null || periodId.isEmpty) {
      _watchedPeriodId = null;
      await _withdrawalsSubscription?.cancel();
      await _bonusesSubscription?.cancel();
      _withdrawalsSubscription = null;
      _bonusesSubscription = null;
      return;
    }

    if (_watchedPeriodId != periodId) {
      _watchedPeriodId = periodId;
      await _withdrawalsSubscription?.cancel();
      _withdrawalsSubscription = manager
          .watchWithdrawals(periodId)
          .listen((list) => add(PeriodWithdrawalsUpdated(list)));

      await _bonusesSubscription?.cancel();
      _bonusesSubscription = manager
          .watchBonuses(periodId)
          .listen((list) => add(PeriodBonusesUpdated(list)));
    }

    if (fetchRemote) {
      await Future.wait([
        manager.getWithdrawals(periodId),
        manager.getBonuses(periodId),
      ]);
    }
  }

  Future<void> _onProfileLoadRequested(
    ProfileLoadRequested event,
    Emitter<EmployeeProfileState> emit,
  ) async {
    _historySubscription?.cancel();
    _historySubscription = getWorkPeriodHistoryUseCase
        .watch(event.employeeId)
        .listen((updatedHistory) {
          add(WorkHistoryUpdated(updatedHistory));
        });

    _activePeriodSubscription?.cancel();
    _activePeriodSubscription = getActiveWorkPeriodUseCase
        .watch(event.employeeId)
        .listen((updatedActivePeriod) {
          add(ActivePeriodUpdated(updatedActivePeriod));
        });

    final cachedEmployeeRes = await getEmployeeByIdUseCase.getCached(
      event.employeeId,
    );
    final cachedPeriodRes = await getActiveWorkPeriodUseCase.getCached(
      event.employeeId,
    );
    final cachedHistoryRes = await getWorkPeriodHistoryUseCase.getCached(
      event.employeeId,
    );
    final cachedFinanceRes = await getFinanceAccountsUseCase.getCached();

    final cachedEmployee = cachedEmployeeRes.fold((_) => null, (e) => e);
    final cachedPeriod = cachedPeriodRes.fold((_) => null, (p) => p);
    final cachedHistory = cachedHistoryRes.fold(
      (_) => <WorkPeriod>[],
      (h) => h,
    );
    final cachedFinance = cachedFinanceRes.fold(
      (_) => <FinanceAccount>[],
      (a) => a,
    );

    if (cachedEmployee != null) {
      emit(
        EmployeeProfileLoaded(
          employee: cachedEmployee,
          activePeriod: cachedPeriod,
          workHistory: cachedHistory,
          financeAccounts: cachedFinance,
        ),
      );
    } else {
      if (state is! EmployeeProfileLoaded) {
        emit(EmployeeProfileLoading());
      }
    }

    Employee? effectiveEmployee = cachedEmployee;
    if (effectiveEmployee == null) {
      try {
        final employeeResult = await getEmployeeByIdUseCase(event.employeeId);
        effectiveEmployee = await employeeResult.fold(
          (failure) async {
            if (state is! EmployeeProfileLoaded) {
              emit(EmployeeProfileError(failure.message));
            }
            return null;
          },
          (employee) async {
            if (state is! EmployeeProfileLoaded) {
              emit(
                EmployeeProfileLoaded(
                  employee: employee,
                  activePeriod: cachedPeriod,
                  workHistory: cachedHistory,
                  financeAccounts: cachedFinance,
                ),
              );
            }
            return employee;
          },
        );
        if (effectiveEmployee == null) return;
      } catch (e) {
        if (state is! EmployeeProfileLoaded) {
          emit(EmployeeProfileError(e.toString()));
        }
        return;
      }
    }

    try {
      final periodFuture = getActiveWorkPeriodUseCase(event.employeeId);
      final historyFuture = getWorkPeriodHistoryUseCase(event.employeeId);
      final financeFuture = cachedFinance.isEmpty
          ? getFinanceAccountsUseCase()
          : Future.value(Right<Failure, List<FinanceAccount>>(cachedFinance));

      final results = await Future.wait([
        periodFuture,
        historyFuture,
        financeFuture,
      ]);

      if (state is EmployeeProfileLoaded) {
        final currentLoaded = state as EmployeeProfileLoaded;
        final periodResult = results[0] as Either<Failure, WorkPeriod?>;
        final historyResult = results[1] as Either<Failure, List<WorkPeriod>>;
        final financeResult =
            results[2] as Either<Failure, List<FinanceAccount>>;

        final activePeriod = periodResult.fold(
          (_) => currentLoaded.activePeriod,
          (p) => p,
        );
        final workHistory = historyResult.fold(
          (_) => currentLoaded.workHistory,
          (h) => h,
        );
        final financeAccounts = financeResult.fold(
          (_) => currentLoaded.financeAccounts,
          (a) => a,
        );

        emit(
          currentLoaded.copyWith(
            activePeriod: activePeriod,
            workHistory: workHistory,
            financeAccounts: financeAccounts,
          ),
        );
        await _subscribeAndFetchPeriodFinancials(activePeriod?.id);
      }
    } catch (_) {}
  }

  Future<void> _onProfileDeleteRequested(
    ProfileDeleteRequested event,
    Emitter<EmployeeProfileState> emit,
  ) async {
    final currentState = state;
    if (currentState is! EmployeeProfileLoaded) return;

    emit(currentState.copyWith(isSubmitting: true));

    final result = await deleteEmployeeUseCase(currentState.employee.id);
    result.fold(
      (failure) => emit(
        currentState.copyWith(
          isSubmitting: false,
          errorMessage: failure.message,
        ),
      ),
      (_) => emit(
        currentState.copyWith(
          isSubmitting: false,
          isDeleted: true,
          successMessage: 'employeeDeleted',
        ),
      ),
    );
  }

  Future<void> _onProfileDeactivateRequested(
    ProfileDeactivateRequested event,
    Emitter<EmployeeProfileState> emit,
  ) async {
    final currentState = state;
    if (currentState is! EmployeeProfileLoaded) return;

    emit(currentState.copyWith(isSubmitting: true));

    final result = await deactivateEmployeeUseCase(currentState.employee.id);
    result.fold(
      (failure) => emit(
        currentState.copyWith(
          isSubmitting: false,
          errorMessage: failure.message,
        ),
      ),
      (_) => emit(
        currentState.copyWith(
          isSubmitting: false,
          isDeleted: true,
          successMessage: 'employeeDeactivated',
        ),
      ),
    );
  }

  Future<void> _onProfileReactivateRequested(
    ProfileReactivateRequested event,
    Emitter<EmployeeProfileState> emit,
  ) async {
    final currentState = state;
    if (currentState is! EmployeeProfileLoaded) return;
    final useCase = reactivateEmployeeUseCase;
    if (useCase == null) return;

    emit(currentState.copyWith(isSubmitting: true));

    final result = await useCase(currentState.employee.id);
    result.fold(
      (failure) => emit(
        currentState.copyWith(
          isSubmitting: false,
          errorMessage: failure.message,
        ),
      ),
      (reactivated) => emit(
        currentState.copyWith(
          employee: reactivated,
          isSubmitting: false,
          successMessage: 'employeeReactivated',
        ),
      ),
    );
  }

  Future<void> _onStartWorkPeriodSubmitted(
    StartWorkPeriodSubmitted event,
    Emitter<EmployeeProfileState> emit,
  ) async {
    final currentState = state;
    if (currentState is! EmployeeProfileLoaded) return;

    emit(
      currentState.copyWith(
        isSubmitting: true,
        errorMessage: null,
        successMessage: null,
      ),
    );

    final result = await startWorkPeriodUseCase(
      employeeId: currentState.employee.id,
      arrivalDate: event.arrivalDate,
      arrivalTimeType: event.arrivalTimeType,
    );

    result.fold(
      (failure) {
        emit(
          currentState.copyWith(
            isSubmitting: false,
            errorMessage: failure.message,
          ),
        );
      },
      (newPeriod) {
        emit(
          currentState.copyWith(
            isSubmitting: false,
            activePeriod: newPeriod,
            successMessage: 'startWorkPeriodSuccess',
          ),
        );
      },
    );
  }

  Future<void> _onWithdrawalSubmitted(
    WithdrawalSubmitted event,
    Emitter<EmployeeProfileState> emit,
  ) async {
    final currentState = state;
    if (currentState is! EmployeeProfileLoaded) return;

    emit(
      currentState.copyWith(
        isSubmitting: true,
        errorMessage: null,
        successMessage: null,
      ),
    );

    final result = await addWithdrawalUseCase(
      periodId: event.periodId,
      amount: event.amount,
      date: event.date,
      notes: event.notes,
    );

    result.fold(
      (failure) {
        emit(
          currentState.copyWith(
            isSubmitting: false,
            errorMessage: failure.message,
          ),
        );
      },
      (updatedPeriod) {
        emit(
          currentState.copyWith(
            isSubmitting: false,
            activePeriod: updatedPeriod,
            successMessage: 'withdrawalAddedSuccess',
          ),
        );
      },
    );
  }

  Future<void> _onBonusSubmitted(
    BonusSubmitted event,
    Emitter<EmployeeProfileState> emit,
  ) async {
    final currentState = state;
    if (currentState is! EmployeeProfileLoaded) return;

    emit(
      currentState.copyWith(
        isSubmitting: true,
        errorMessage: null,
        successMessage: null,
      ),
    );

    final result = await addBonusUseCase(
      periodId: event.periodId,
      amount: event.amount,
      date: event.date,
      notes: event.notes,
    );

    result.fold(
      (failure) {
        emit(
          currentState.copyWith(
            isSubmitting: false,
            errorMessage: failure.message,
          ),
        );
      },
      (updatedPeriod) {
        emit(
          currentState.copyWith(
            isSubmitting: false,
            activePeriod: updatedPeriod,
            successMessage: 'bonusAddedSuccess',
          ),
        );
      },
    );
  }

  Future<void> _onPeriodCompletionSubmitted(
    PeriodCompletionSubmitted event,
    Emitter<EmployeeProfileState> emit,
  ) async {
    final currentState = state;
    if (currentState is! EmployeeProfileLoaded) return;

    emit(
      currentState.copyWith(
        isSubmitting: true,
        errorMessage: null,
        successMessage: null,
      ),
    );

    final result = await completeAndSettlePeriodUseCase(
      periodId: event.periodId,
      departureDate: event.departureDate,
      accountId: event.accountId,
    );

    result.fold(
      (failure) {
        emit(
          currentState.copyWith(
            isSubmitting: false,
            errorMessage: failure.message,
          ),
        );
      },
      (period) {
        final updatedHistory = [
          period,
          ...currentState.workHistory.where((w) => w.id != period.id),
        ];
        emit(
          currentState.copyWith(
            isSubmitting: false,
            clearActivePeriod: true,
            workHistory: updatedHistory,
            successMessage: 'periodCompletedSuccess',
          ),
        );
      },
    );
  }

  Future<void> _onDiscardWorkPeriodRequested(
    DiscardWorkPeriodRequested event,
    Emitter<EmployeeProfileState> emit,
  ) async {
    final currentState = state;
    if (currentState is! EmployeeProfileLoaded) return;

    if (discardOfflineWorkPeriodUseCase != null) {
      await discardOfflineWorkPeriodUseCase!(event.periodId);
    }

    final isActive = currentState.activePeriod?.id == event.periodId;
    final updatedHistory = currentState.workHistory
        .where((w) => w.id != event.periodId)
        .toList();

    emit(
      currentState.copyWith(
        clearActivePeriod: isActive,
        workHistory: updatedHistory,
        successMessage: 'offlineRecordDiscarded',
      ),
    );
  }

  void _onWorkHistoryUpdated(
    WorkHistoryUpdated event,
    Emitter<EmployeeProfileState> emit,
  ) {
    final currentState = state;
    if (currentState is EmployeeProfileLoaded) {
      final history = event.history.cast<WorkPeriod>();
      emit(currentState.copyWith(workHistory: history));
    }
  }

  void _onActivePeriodUpdated(
    ActivePeriodUpdated event,
    Emitter<EmployeeProfileState> emit,
  ) {
    final currentState = state;
    if (currentState is EmployeeProfileLoaded) {
      final active = event.activePeriod as WorkPeriod?;
      if (active == null) {
        emit(currentState.copyWith(clearActivePeriod: true));
      } else {
        emit(currentState.copyWith(activePeriod: active));
      }
      _subscribeAndFetchPeriodFinancials(active?.id, fetchRemote: false);
    }
  }

  void _onPeriodWithdrawalsUpdated(
    PeriodWithdrawalsUpdated event,
    Emitter<EmployeeProfileState> emit,
  ) {
    final currentState = state;
    if (currentState is EmployeeProfileLoaded) {
      emit(
        currentState.copyWith(
          activeWithdrawals: event.withdrawals.cast<WorkWithdrawal>(),
        ),
      );
    }
  }

  void _onPeriodBonusesUpdated(
    PeriodBonusesUpdated event,
    Emitter<EmployeeProfileState> emit,
  ) {
    final currentState = state;
    if (currentState is EmployeeProfileLoaded) {
      emit(
        currentState.copyWith(
          activeBonuses: event.bonuses.cast<WorkBonus>(),
        ),
      );
    }
  }

  Future<void> _onUpdateWithdrawalSubmitted(
    UpdateWithdrawalSubmitted event,
    Emitter<EmployeeProfileState> emit,
  ) async {
    final manager = manageWorkPeriodFinancialsUseCase;
    final currentState = state;
    if (manager == null || currentState is! EmployeeProfileLoaded) return;

    emit(currentState.copyWith(isSubmitting: true));

    final result = await manager.updateWithdrawal(
      withdrawalId: event.withdrawalId,
      periodId: event.periodId,
      date: event.date,
      amount: event.amount,
      financialAccountId: event.financialAccountId,
      notes: event.notes,
    );

    final refreshedPeriod = await getActiveWorkPeriodUseCase.getCached(
      currentState.employee.id,
    );
    final updatedPeriod = refreshedPeriod.fold(
      (_) => currentState.activePeriod,
      (p) => p ?? currentState.activePeriod,
    );

    result.fold(
      (failure) => emit(
        currentState.copyWith(
          isSubmitting: false,
          errorMessage: failure.message,
        ),
      ),
      (_) => emit(
        currentState.copyWith(
          isSubmitting: false,
          activePeriod: updatedPeriod,
          successMessage: 'withdrawalUpdatedSuccess',
        ),
      ),
    );
  }

  Future<void> _onDeleteWithdrawalRequested(
    DeleteWithdrawalRequested event,
    Emitter<EmployeeProfileState> emit,
  ) async {
    final manager = manageWorkPeriodFinancialsUseCase;
    final currentState = state;
    if (manager == null || currentState is! EmployeeProfileLoaded) return;

    emit(currentState.copyWith(isSubmitting: true));

    final result = await manager.deleteWithdrawal(
      withdrawalId: event.withdrawalId,
      periodId: event.periodId,
    );

    final refreshedPeriod = await getActiveWorkPeriodUseCase.getCached(
      currentState.employee.id,
    );
    final updatedPeriod = refreshedPeriod.fold(
      (_) => currentState.activePeriod,
      (p) => p ?? currentState.activePeriod,
    );

    result.fold(
      (failure) => emit(
        currentState.copyWith(
          isSubmitting: false,
          errorMessage: failure.message,
        ),
      ),
      (_) => emit(
        currentState.copyWith(
          isSubmitting: false,
          activePeriod: updatedPeriod,
          successMessage: 'withdrawalDeletedSuccess',
        ),
      ),
    );
  }

  Future<void> _onUpdateBonusSubmitted(
    UpdateBonusSubmitted event,
    Emitter<EmployeeProfileState> emit,
  ) async {
    final manager = manageWorkPeriodFinancialsUseCase;
    final currentState = state;
    if (manager == null || currentState is! EmployeeProfileLoaded) return;

    emit(currentState.copyWith(isSubmitting: true));

    final result = await manager.updateBonus(
      bonusId: event.bonusId,
      periodId: event.periodId,
      date: event.date,
      amount: event.amount,
      notes: event.notes,
    );

    final refreshedPeriod = await getActiveWorkPeriodUseCase.getCached(
      currentState.employee.id,
    );
    final updatedPeriod = refreshedPeriod.fold(
      (_) => currentState.activePeriod,
      (p) => p ?? currentState.activePeriod,
    );

    result.fold(
      (failure) => emit(
        currentState.copyWith(
          isSubmitting: false,
          errorMessage: failure.message,
        ),
      ),
      (_) => emit(
        currentState.copyWith(
          isSubmitting: false,
          activePeriod: updatedPeriod,
          successMessage: 'bonusUpdatedSuccess',
        ),
      ),
    );
  }

  Future<void> _onDeleteBonusRequested(
    DeleteBonusRequested event,
    Emitter<EmployeeProfileState> emit,
  ) async {
    final manager = manageWorkPeriodFinancialsUseCase;
    final currentState = state;
    if (manager == null || currentState is! EmployeeProfileLoaded) return;

    emit(currentState.copyWith(isSubmitting: true));

    final result = await manager.deleteBonus(
      bonusId: event.bonusId,
      periodId: event.periodId,
    );

    final refreshedPeriod = await getActiveWorkPeriodUseCase.getCached(
      currentState.employee.id,
    );
    final updatedPeriod = refreshedPeriod.fold(
      (_) => currentState.activePeriod,
      (p) => p ?? currentState.activePeriod,
    );

    result.fold(
      (failure) => emit(
        currentState.copyWith(
          isSubmitting: false,
          errorMessage: failure.message,
        ),
      ),
      (_) => emit(
        currentState.copyWith(
          isSubmitting: false,
          activePeriod: updatedPeriod,
          successMessage: 'bonusDeletedSuccess',
        ),
      ),
    );
  }

  Future<void> _onLoadPeriodSettlementRequested(
    LoadPeriodSettlementRequested event,
    Emitter<EmployeeProfileState> emit,
  ) async {
    final manager = manageWorkPeriodFinancialsUseCase;
    final currentState = state;
    if (manager == null || currentState is! EmployeeProfileLoaded) {
      event.completer?.complete(null);
      return;
    }

    emit(
      currentState.copyWith(
        isLoadingSettlement: true,
        clearSelectedSettlement: true,
      ),
    );

    final result = await manager.getSettlementDetails(event.periodId);
    result.fold(
      (failure) {
        emit(
          currentState.copyWith(
            isLoadingSettlement: false,
            errorMessage: failure.message,
          ),
        );
        event.completer?.complete(null);
      },
      (settlement) {
        emit(
          currentState.copyWith(
            isLoadingSettlement: false,
            selectedSettlement: settlement,
          ),
        );
        event.completer?.complete(settlement);
      },
    );
  }

  @override
  Future<void> close() {
    _historySubscription?.cancel();
    _activePeriodSubscription?.cancel();
    _withdrawalsSubscription?.cancel();
    _bonusesSubscription?.cancel();
    return super.close();
  }
}
