import '../../domain/entities/work_period_settlement.dart';

class WorkPeriodSettlementModel extends WorkPeriodSettlement {
  const WorkPeriodSettlementModel({
    required super.workPeriodId,
    required super.employeeId,
    super.employeeName,
    required super.arrivalDate,
    required super.departureDate,
    required super.totalWorkedDays,
    required super.dailyWage,
    required super.totalSalary,
    required super.totalWithdrawals,
    required super.totalBonuses,
    required super.finalSalary,
    super.financialAccountId,
    super.financialAccountName,
    super.transactionId,
    required super.settledDate,
    required super.status,
  });

  static DateTime _parseDate(dynamic value) {
    if (value is DateTime) return value;
    if (value is String) return DateTime.tryParse(value) ?? DateTime.now();
    return DateTime.now();
  }

  static int? _parseInt(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value.toString());
  }

  factory WorkPeriodSettlementModel.fromJson(Map<String, dynamic> json) {
    return WorkPeriodSettlementModel(
      workPeriodId:
          _parseInt(json['workPeriodId'] ?? json['WorkPeriodId']) ?? 0,
      employeeId: _parseInt(json['employeeId'] ?? json['EmployeeId']) ?? 0,
      employeeName: (json['employeeName'] ?? json['EmployeeName'])?.toString(),
      arrivalDate: _parseDate(json['arrivalDate'] ?? json['ArrivalDate']),
      departureDate: _parseDate(json['departureDate'] ?? json['DepartureDate']),
      totalWorkedDays:
          ((json['totalWorkedDays'] ?? json['TotalWorkedDays']) as num? ?? 0.0)
              .toDouble(),
      dailyWage:
          ((json['dailyWage'] ?? json['DailyWage']) as num? ?? 0.0).toDouble(),
      totalSalary:
          ((json['totalSalary'] ?? json['TotalSalary']) as num? ?? 0.0)
              .toDouble(),
      totalWithdrawals:
          ((json['totalWithdrawals'] ?? json['TotalWithdrawals']) as num? ??
                  0.0)
              .toDouble(),
      totalBonuses:
          ((json['totalBonuses'] ?? json['TotalBonuses']) as num? ?? 0.0)
              .toDouble(),
      finalSalary:
          ((json['finalSalary'] ?? json['FinalSalary']) as num? ?? 0.0)
              .toDouble(),
      financialAccountId: _parseInt(
        json['financialAccountId'] ?? json['FinancialAccountId'],
      ),
      financialAccountName:
          (json['financialAccountName'] ?? json['FinancialAccountName'])
              ?.toString(),
      transactionId: _parseInt(
        json['transactionId'] ?? json['TransactionId'],
      ),
      settledDate: _parseDate(json['settledDate'] ?? json['SettledDate']),
      status: (json['status'] ?? json['Status'] ?? 'SETTLED').toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'workPeriodId': workPeriodId,
      'employeeId': employeeId,
      'employeeName': employeeName,
      'arrivalDate': arrivalDate.toIso8601String(),
      'departureDate': departureDate.toIso8601String(),
      'totalWorkedDays': totalWorkedDays,
      'dailyWage': dailyWage,
      'totalSalary': totalSalary,
      'totalWithdrawals': totalWithdrawals,
      'totalBonuses': totalBonuses,
      'finalSalary': finalSalary,
      'financialAccountId': financialAccountId,
      'financialAccountName': financialAccountName,
      'transactionId': transactionId,
      'settledDate': settledDate.toIso8601String(),
      'status': status,
    };
  }
}
