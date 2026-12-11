import 'package:equatable/equatable.dart';

class WorkPeriodSettlement extends Equatable {
  final int workPeriodId;
  final int employeeId;
  final String? employeeName;
  final DateTime arrivalDate;
  final DateTime departureDate;
  final double totalWorkedDays;
  final double dailyWage;
  final double totalSalary;
  final double totalWithdrawals;
  final double totalBonuses;
  final double finalSalary;
  final int? financialAccountId;
  final String? financialAccountName;
  final int? transactionId;
  final DateTime settledDate;
  final String status;

  const WorkPeriodSettlement({
    required this.workPeriodId,
    required this.employeeId,
    this.employeeName,
    required this.arrivalDate,
    required this.departureDate,
    required this.totalWorkedDays,
    required this.dailyWage,
    required this.totalSalary,
    required this.totalWithdrawals,
    required this.totalBonuses,
    required this.finalSalary,
    this.financialAccountId,
    this.financialAccountName,
    this.transactionId,
    required this.settledDate,
    required this.status,
  });

  @override
  List<Object?> get props => [
    workPeriodId,
    employeeId,
    employeeName,
    arrivalDate,
    departureDate,
    totalWorkedDays,
    dailyWage,
    totalSalary,
    totalWithdrawals,
    totalBonuses,
    finalSalary,
    financialAccountId,
    financialAccountName,
    transactionId,
    settledDate,
    status,
  ];
}
