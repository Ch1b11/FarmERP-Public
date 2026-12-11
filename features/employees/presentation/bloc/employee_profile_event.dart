import 'dart:async';

import 'package:equatable/equatable.dart';

import '../../domain/entities/work_period_settlement.dart';

abstract class EmployeeProfileEvent extends Equatable {
  const EmployeeProfileEvent();

  @override
  List<Object?> get props => [];
}

class ProfileLoadRequested extends EmployeeProfileEvent {
  final String employeeId;

  const ProfileLoadRequested(this.employeeId);

  @override
  List<Object?> get props => [employeeId];
}

class ProfileDeleteRequested extends EmployeeProfileEvent {
  const ProfileDeleteRequested();
}

class ProfileDeactivateRequested extends EmployeeProfileEvent {
  const ProfileDeactivateRequested();
}

class ProfileReactivateRequested extends EmployeeProfileEvent {
  const ProfileReactivateRequested();
}

class StartWorkPeriodSubmitted extends EmployeeProfileEvent {
  final DateTime arrivalDate;
  final String arrivalTimeType;

  const StartWorkPeriodSubmitted({
    required this.arrivalDate,
    required this.arrivalTimeType,
  });

  @override
  List<Object?> get props => [arrivalDate, arrivalTimeType];
}

class WithdrawalSubmitted extends EmployeeProfileEvent {
  final String periodId;
  final double amount;
  final DateTime date;
  final String? notes;

  const WithdrawalSubmitted({
    required this.periodId,
    required this.amount,
    required this.date,
    this.notes,
  });

  @override
  List<Object?> get props => [periodId, amount, date, notes];
}

class BonusSubmitted extends EmployeeProfileEvent {
  final String periodId;
  final double amount;
  final DateTime date;
  final String? notes;

  const BonusSubmitted({
    required this.periodId,
    required this.amount,
    required this.date,
    this.notes,
  });

  @override
  List<Object?> get props => [periodId, amount, date, notes];
}

class PeriodCompletionSubmitted extends EmployeeProfileEvent {
  final String periodId;
  final DateTime departureDate;
  final String accountId;

  const PeriodCompletionSubmitted({
    required this.periodId,
    required this.departureDate,
    required this.accountId,
  });

  @override
  List<Object?> get props => [periodId, departureDate, accountId];
}

class DiscardWorkPeriodRequested extends EmployeeProfileEvent {
  final String periodId;

  const DiscardWorkPeriodRequested(this.periodId);

  @override
  List<Object?> get props => [periodId];
}

class WorkHistoryUpdated extends EmployeeProfileEvent {
  final List<dynamic> history;

  const WorkHistoryUpdated(this.history);

  @override
  List<Object?> get props => [history];
}

class ActivePeriodUpdated extends EmployeeProfileEvent {
  final dynamic activePeriod;

  const ActivePeriodUpdated(this.activePeriod);

  @override
  List<Object?> get props => [activePeriod];
}

class UpdateWithdrawalSubmitted extends EmployeeProfileEvent {
  final String withdrawalId;
  final String periodId;
  final double amount;
  final DateTime date;
  final int financialAccountId;
  final String? notes;

  const UpdateWithdrawalSubmitted({
    required this.withdrawalId,
    required this.periodId,
    required this.amount,
    required this.date,
    required this.financialAccountId,
    this.notes,
  });

  @override
  List<Object?> get props => [
    withdrawalId,
    periodId,
    amount,
    date,
    financialAccountId,
    notes,
  ];
}

class DeleteWithdrawalRequested extends EmployeeProfileEvent {
  final String withdrawalId;
  final String periodId;

  const DeleteWithdrawalRequested({
    required this.withdrawalId,
    required this.periodId,
  });

  @override
  List<Object?> get props => [withdrawalId, periodId];
}

class UpdateBonusSubmitted extends EmployeeProfileEvent {
  final String bonusId;
  final String periodId;
  final double amount;
  final DateTime date;
  final String? notes;

  const UpdateBonusSubmitted({
    required this.bonusId,
    required this.periodId,
    required this.amount,
    required this.date,
    this.notes,
  });

  @override
  List<Object?> get props => [bonusId, periodId, amount, date, notes];
}

class DeleteBonusRequested extends EmployeeProfileEvent {
  final String bonusId;
  final String periodId;

  const DeleteBonusRequested({
    required this.bonusId,
    required this.periodId,
  });

  @override
  List<Object?> get props => [bonusId, periodId];
}

class LoadPeriodSettlementRequested extends EmployeeProfileEvent {
  final String periodId;
  final Completer<WorkPeriodSettlement?>? completer;

  const LoadPeriodSettlementRequested({
    required this.periodId,
    this.completer,
  });

  @override
  List<Object?> get props => [periodId];
}

class PeriodWithdrawalsUpdated extends EmployeeProfileEvent {
  final List<dynamic> withdrawals;

  const PeriodWithdrawalsUpdated(this.withdrawals);

  @override
  List<Object?> get props => [withdrawals];
}

class PeriodBonusesUpdated extends EmployeeProfileEvent {
  final List<dynamic> bonuses;

  const PeriodBonusesUpdated(this.bonuses);

  @override
  List<Object?> get props => [bonuses];
}
