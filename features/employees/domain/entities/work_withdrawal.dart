import 'package:equatable/equatable.dart';

class WorkWithdrawal extends Equatable {
  final String id;
  final String workPeriodId;
  final DateTime date;
  final double amount;
  final String? notes;
  final int? financialAccountId;
  final String? financialAccountName;
  final bool isSynced;

  const WorkWithdrawal({
    required this.id,
    required this.workPeriodId,
    required this.date,
    required this.amount,
    this.notes,
    this.financialAccountId,
    this.financialAccountName,
    this.isSynced = true,
  });

  WorkWithdrawal copyWith({
    String? id,
    String? workPeriodId,
    DateTime? date,
    double? amount,
    String? notes,
    int? financialAccountId,
    String? financialAccountName,
    bool? isSynced,
  }) {
    return WorkWithdrawal(
      id: id ?? this.id,
      workPeriodId: workPeriodId ?? this.workPeriodId,
      date: date ?? this.date,
      amount: amount ?? this.amount,
      notes: notes ?? this.notes,
      financialAccountId: financialAccountId ?? this.financialAccountId,
      financialAccountName: financialAccountName ?? this.financialAccountName,
      isSynced: isSynced ?? this.isSynced,
    );
  }

  @override
  List<Object?> get props => [
    id,
    workPeriodId,
    date,
    amount,
    notes,
    financialAccountId,
    financialAccountName,
    isSynced,
  ];
}
