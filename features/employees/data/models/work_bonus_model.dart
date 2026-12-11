import '../../../../core/utils/date_formatter.dart';
import '../../domain/entities/work_bonus.dart';

class WorkBonusModel extends WorkBonus {
  const WorkBonusModel({
    required super.id,
    required super.workPeriodId,
    required super.date,
    required super.amount,
    super.notes,
    super.isSynced = true,
  });

  factory WorkBonusModel.fromJson(Map<String, dynamic> json) {
    final rawId =
        json['bonusId'] ??
        json['BonusId'] ??
        json['bonusID'] ??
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

    return WorkBonusModel(
      id: rawId?.toString() ?? '',
      workPeriodId: rawPeriodId.toString(),
      date: parsedDate,
      amount: ((json['amount'] ?? json['Amount']) as num? ?? 0.0).toDouble(),
      notes: (json['notes'] ?? json['Notes'])?.toString(),
      isSynced: json['isSynced'] as bool? ?? true,
    );
  }

  Map<String, dynamic> toUpdateJson() {
    return {
      'date': DateFormatter.toApiUtcIso8601String(date),
      'amount': amount,
      if (notes != null && notes!.trim().isNotEmpty) 'notes': notes!.trim(),
    };
  }

  Map<String, dynamic> toLocalJson() {
    return {
      'id': id,
      'bonusId': int.tryParse(id),
      'workPeriodId': workPeriodId,
      'date': date.toIso8601String(),
      'amount': amount,
      'notes': notes,
      'isSynced': isSynced,
    };
  }

  factory WorkBonusModel.fromLocalJson(Map<String, dynamic> json) {
    return WorkBonusModel(
      id: (json['id'] ?? json['bonusId'] ?? '').toString(),
      workPeriodId: (json['workPeriodId'] ?? '').toString(),
      date:
          DateTime.tryParse(json['date']?.toString() ?? '') ?? DateTime.now(),
      amount: (json['amount'] as num? ?? 0.0).toDouble(),
      notes: json['notes']?.toString(),
      isSynced: json['isSynced'] as bool? ?? true,
    );
  }

  factory WorkBonusModel.fromEntity(WorkBonus entity) {
    return WorkBonusModel(
      id: entity.id,
      workPeriodId: entity.workPeriodId,
      date: entity.date,
      amount: entity.amount,
      notes: entity.notes,
      isSynced: entity.isSynced,
    );
  }
}
