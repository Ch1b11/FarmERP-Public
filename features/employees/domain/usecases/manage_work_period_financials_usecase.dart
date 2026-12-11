import 'package:dartz/dartz.dart';

import '../../../../core/errors/failures.dart';
import '../entities/work_bonus.dart';
import '../entities/work_period_settlement.dart';
import '../entities/work_withdrawal.dart';
import '../repositories/i_work_periods_repository.dart';

class ManageWorkPeriodFinancialsUseCase {
  final IWorkPeriodsRepository repository;

  ManageWorkPeriodFinancialsUseCase(this.repository);

  Future<Either<Failure, List<WorkWithdrawal>>> getWithdrawals(String periodId) =>
      repository.getWithdrawals(periodId);

  Future<Either<Failure, List<WorkWithdrawal>>> getCachedWithdrawals(
    String periodId,
  ) => repository.getCachedWithdrawals(periodId);

  Stream<List<WorkWithdrawal>> watchWithdrawals(String periodId) =>
      repository.watchWithdrawals(periodId);

  Future<Either<Failure, WorkWithdrawal>> updateWithdrawal({
    required String withdrawalId,
    required String periodId,
    required DateTime date,
    required double amount,
    required int financialAccountId,
    String? notes,
  }) => repository.updateWithdrawal(
    withdrawalId: withdrawalId,
    periodId: periodId,
    date: date,
    amount: amount,
    financialAccountId: financialAccountId,
    notes: notes,
  );

  Future<Either<Failure, void>> deleteWithdrawal({
    required String withdrawalId,
    required String periodId,
  }) => repository.deleteWithdrawal(
    withdrawalId: withdrawalId,
    periodId: periodId,
  );

  Future<Either<Failure, List<WorkBonus>>> getBonuses(String periodId) =>
      repository.getBonuses(periodId);

  Future<Either<Failure, List<WorkBonus>>> getCachedBonuses(String periodId) =>
      repository.getCachedBonuses(periodId);

  Stream<List<WorkBonus>> watchBonuses(String periodId) =>
      repository.watchBonuses(periodId);

  Future<Either<Failure, WorkBonus>> updateBonus({
    required String bonusId,
    required String periodId,
    required DateTime date,
    required double amount,
    String? notes,
  }) => repository.updateBonus(
    bonusId: bonusId,
    periodId: periodId,
    date: date,
    amount: amount,
    notes: notes,
  );

  Future<Either<Failure, void>> deleteBonus({
    required String bonusId,
    required String periodId,
  }) => repository.deleteBonus(bonusId: bonusId, periodId: periodId);

  Future<Either<Failure, WorkPeriodSettlement?>> getSettlementDetails(
    String periodId,
  ) => repository.getSettlementDetails(periodId);
}
