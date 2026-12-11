import 'package:dartz/dartz.dart';

import '../../../../core/errors/failures.dart';
import '../entities/employee.dart';
import '../repositories/i_employees_repository.dart';

class ReactivateEmployeeUseCase {
  final IEmployeesRepository repository;

  ReactivateEmployeeUseCase(this.repository);

  Future<Either<Failure, Employee>> call(String id) {
    return repository.reactivateEmployee(id);
  }
}
