import 'package:equatable/equatable.dart';

import '../../../finance/domain/entities/finance_account.dart';
import '../../domain/entities/employee.dart';
import '../../domain/entities/work_bonus.dart';
import '../../domain/entities/work_period.dart';
import '../../domain/entities/work_period_settlement.dart';
import '../../domain/entities/work_withdrawal.dart';

abstract class EmployeeProfileState extends Equatable {
  const EmployeeProfileState();

  @override
  List<Object?> get props => [];
}

class EmployeeProfileInitial extends EmployeeProfileState {}

class EmployeeProfileLoading extends EmployeeProfileState {}

class EmployeeProfileLoaded extends EmployeeProfileState {
  final Employee employee;
  final WorkPeriod? activePeriod;
  final List<WorkPeriod> workHistory;
  final List<FinanceAccount> financeAccounts;
  final List<WorkWithdrawal> activeWithdrawals;
  final List<WorkBonus> activeBonuses;
  final WorkPeriodSettlement? selectedSettlement;
  final bool isLoadingSettlement;
  final bool isSubmitting;
  final bool isDeleted;
  final String? errorMessage;
  final String? successMessage;

  const EmployeeProfileLoaded({
    required this.employee,
    this.activePeriod,
    this.workHistory = const [],
    this.financeAccounts = const [],
    this.activeWithdrawals = const [],
    this.activeBonuses = const [],
    this.selectedSettlement,
    this.isLoadingSettlement = false,
    this.isSubmitting = false,
    this.isDeleted = false,
    this.errorMessage,
    this.successMessage,
  });

  EmployeeProfileLoaded copyWith({
    Employee? employee,
    WorkPeriod? activePeriod,
    bool clearActivePeriod = false,
    List<WorkPeriod>? workHistory,
    List<FinanceAccount>? financeAccounts,
    List<WorkWithdrawal>? activeWithdrawals,
    List<WorkBonus>? activeBonuses,
    WorkPeriodSettlement? selectedSettlement,
    bool clearSelectedSettlement = false,
    bool? isLoadingSettlement,
    bool? isSubmitting,
    bool? isDeleted,
    String? errorMessage,
    String? successMessage,
  }) {
    return EmployeeProfileLoaded(
      employee: employee ?? this.employee,
      activePeriod: clearActivePeriod
          ? null
          : (activePeriod ?? this.activePeriod),
      workHistory: workHistory ?? this.workHistory,
      financeAccounts: financeAccounts ?? this.financeAccounts,
      activeWithdrawals: clearActivePeriod
          ? const []
          : (activeWithdrawals ?? this.activeWithdrawals),
      activeBonuses: clearActivePeriod
          ? const []
          : (activeBonuses ?? this.activeBonuses),
      selectedSettlement: clearSelectedSettlement
          ? null
          : (selectedSettlement ?? this.selectedSettlement),
      isLoadingSettlement: isLoadingSettlement ?? this.isLoadingSettlement,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      isDeleted: isDeleted ?? this.isDeleted,
      errorMessage: errorMessage,
      successMessage: successMessage,
    );
  }

  @override
  List<Object?> get props => [
    employee,
    activePeriod,
    workHistory,
    financeAccounts,
    activeWithdrawals,
    activeBonuses,
    selectedSettlement,
    isLoadingSettlement,
    isSubmitting,
    isDeleted,
    errorMessage,
    successMessage,
  ];
}

class EmployeeProfileError extends EmployeeProfileState {
  final String message;

  const EmployeeProfileError(this.message);

  @override
  List<Object?> get props => [message];
}
