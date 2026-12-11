import '../../../../core/utils/date_formatter.dart';
import '../../domain/entities/work_withdrawal.dart';

class WorkWithdrawalModel extends WorkWithdrawal {
  const WorkWithdrawalModel({
    required super.id,
    required super.workPeriodId,
    required super.date,
    required super.amount,
    super.notes,
    super.financialAccountId,
    super.financialAccountName,
    super.isSynced = true,
  });

  factory WorkWithdrawalModel.fromJson(Map<String, dynamic> json) {
    final rawId =
        json['withdrawalId'] ??
        json['WithdrawalId'] ??
        json['withdrawalID'] ??
        json['id'] ??
        json['Id'];
    final rawPeriodId =
        json['workPeriodId'] ??
        json['WorkPeriodId'] ??
        json['workPeriodID'] ??
        '';
    final rawDate = json['date'] ?? json['Date'];
    final parsedDate = rawDate is String
        ? (DateTime.tryParse(rawDate) ?? DateTime.now())
        : (rawDate is DateTime ? rawDate : DateTime.now());
    final rawAccId = json['financialAccountId'] ?? json['FinancialAccountId'];

    return WorkWithdrawalModel(
      id: rawId?.toString() ?? '',
      workPeriodId: rawPeriodId.toString(),
      date: parsedDate,
      amount: ((json['amount'] ?? json['Amount']) as num? ?? 0.0).toDouble(),
      notes: (json['notes'] ?? json['Notes'])?.toString(),
      financialAccountId: rawAccId is int
          ? rawAccId
          : int.tryParse(rawAccId?.toString() ?? ''),
      financialAccountName:
          (json['financialAccountName'] ?? json['FinancialAccountName'])
              ?.toString(),
      isSynced: json['isSynced'] as bool? ?? true,
    );
  }

  Map<String, dynamic> toUpdateJson() {
    return {
      'date': DateFormatter.toApiUtcIso8601String(date),
      'amount': amount,
      'financialAccountId': financialAccountId ?? 1,
      if (notes != null && notes!.trim().isNotEmpty) 'notes': notes!.trim(),
    };
  }

  Map<String, dynamic> toLocalJson() {
    return {
      'id': id,
      'withdrawalId': int.tryParse(id),
      'workPeriodId': workPeriodId,
      'date': date.toIso8601String(),
      'amount': amount,
      'notes': notes,
      'financialAccountId': financialAccountId,
      'financialAccountName': financialAccountName,
      'isSynced': isSynced,
    };
  }

  factory WorkWithdrawalModel.fromLocalJson(Map<String, dynamic> json) {
    return WorkWithdrawalModel(
      id: (json['id'] ?? json['withdrawalId'] ?? '').toString(),
      workPeriodId: (json['workPeriodId'] ?? '').toString(),
      date:
          DateTime.tryParse(json['date']?.toString() ?? '') ?? DateTime.now(),
      amount: (json['amount'] as num? ?? 0.0).toDouble(),
      notes: json['notes']?.toString(),
      financialAccountId: (json['financialAccountId'] as num?)?.toInt(),
      financialAccountName: json['financialAccountName']?.toString(),
      isSynced: json['isSynced'] as bool? ?? true,
    );
  }

  factory WorkWithdrawalModel.fromEntity(WorkWithdrawal entity) {
    return WorkWithdrawalModel(
      id: entity.id,
      workPeriodId: entity.workPeriodId,
      date: entity.date,
      amount: entity.amount,
      notes: entity.notes,
      financialAccountId: entity.financialAccountId,
      financialAccountName: entity.financialAccountName,
      isSynced: entity.isSynced,
    );
  }
}
