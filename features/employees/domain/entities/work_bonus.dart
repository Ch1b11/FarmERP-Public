import 'package:equatable/equatable.dart';

class WorkBonus extends Equatable {
  final String id;
  final String workPeriodId;
  final DateTime date;
  final double amount;
  final String? notes;
  final bool isSynced;

  const WorkBonus({
    required this.id,
    required this.workPeriodId,
    required this.date,
    required this.amount,
    this.notes,
    this.isSynced = true,
  });

  WorkBonus copyWith({
    String? id,
    String? workPeriodId,
    DateTime? date,
    double? amount,
    String? notes,
    bool? isSynced,
  }) {
    return WorkBonus(
      id: id ?? this.id,
      workPeriodId: workPeriodId ?? this.workPeriodId,
      date: date ?? this.date,
      amount: amount ?? this.amount,
      notes: notes ?? this.notes,
      isSynced: isSynced ?? this.isSynced,
    );
  }

  @override
  List<Object?> get props => [id, workPeriodId, date, amount, notes, isSynced];
}
