import 'package:dartz/dartz.dart';

import '../../../../core/errors/failures.dart';
import '../entities/work_bonus.dart';
import '../entities/work_period.dart';
import '../entities/work_period_settlement.dart';
import '../entities/work_withdrawal.dart';

abstract class IWorkPeriodsRepository {
  Future<Either<Failure, WorkPeriod?>> getActiveWorkPeriod(String employeeId);

  Future<Either<Failure, WorkPeriod?>> getCachedActiveWorkPeriod(
    String employeeId,
  );

  Future<Either<Failure, WorkPeriod>> startWorkPeriod({
    required String employeeId,
    required DateTime arrivalDate,
    required String arrivalTimeType,
  });

  Future<Either<Failure, WorkPeriod>> addWithdrawal({
    required String periodId,
    required double amount,
    required DateTime date,
    String? notes,
  });

  Future<Either<Failure, WorkPeriod>> addBonus({
    required String periodId,
    required double amount,
    required DateTime date,
    String? notes,
  });

  Future<Either<Failure, WorkPeriod>> completeAndSettlePeriod({
    required String periodId,
    required DateTime departureDate,
    required String accountId,
  });

  Future<Either<Failure, List<WorkPeriod>>> getWorkPeriodHistory(
    String employeeId,
  );

  Future<Either<Failure, List<WorkPeriod>>> getCachedWorkPeriodHistory(
    String employeeId,
  );

  Future<Either<Failure, void>> discardOfflineWorkPeriod(String periodId);

  Stream<List<WorkPeriod>> watchWorkPeriods();

  Stream<List<WorkPeriod>> watchWorkPeriodHistory(String employeeId);

  Stream<WorkPeriod?> watchActiveWorkPeriod(String employeeId);

  Future<Either<Failure, List<WorkWithdrawal>>> getWithdrawals(String periodId);

  Future<Either<Failure, List<WorkWithdrawal>>> getCachedWithdrawals(
    String periodId,
  );

  Future<Either<Failure, WorkWithdrawal>> updateWithdrawal({
    required String withdrawalId,
    required String periodId,
    required DateTime date,
    required double amount,
    required int financialAccountId,
    String? notes,
  });

  Future<Either<Failure, void>> deleteWithdrawal({
    required String withdrawalId,
    required String periodId,
  });

  Future<Either<Failure, List<WorkBonus>>> getBonuses(String periodId);

  Future<Either<Failure, List<WorkBonus>>> getCachedBonuses(String periodId);

  Future<Either<Failure, WorkBonus>> updateBonus({
    required String bonusId,
    required String periodId,
    required DateTime date,
    required double amount,
    String? notes,
  });

  Future<Either<Failure, void>> deleteBonus({
    required String bonusId,
    required String periodId,
  });

  Future<Either<Failure, WorkPeriodSettlement?>> getSettlementDetails(
    String periodId,
  );

  Stream<List<WorkWithdrawal>> watchWithdrawals(String periodId);

  Stream<List<WorkBonus>> watchBonuses(String periodId);
}
