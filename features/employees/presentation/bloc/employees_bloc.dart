import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/cache/sync_cache_provider.dart';
import '../../../../core/utils/sort_utils.dart';
import '../../domain/entities/department.dart';
import '../../domain/entities/employee.dart';
import '../../domain/usecases/create_employee_usecase.dart';
import '../../domain/usecases/deactivate_employee_usecase.dart';
import '../../domain/usecases/delete_employee_usecase.dart';
import '../../domain/usecases/get_active_work_period_usecase.dart';
import '../../domain/usecases/get_cached_employees_usecase.dart';
import '../../domain/usecases/get_departments_usecase.dart';
import '../../domain/usecases/get_employees_usecase.dart';
import '../../domain/usecases/reactivate_employee_usecase.dart';
import '../../domain/usecases/update_employee_usecase.dart';
import 'employees_event.dart';
import 'employees_state.dart';

class EmployeesBloc extends Bloc<EmployeesEvent, EmployeesState> {
  final GetEmployeesUseCase getEmployeesUseCase;
  final GetCachedEmployeesUseCase? getCachedEmployeesUseCase;
  final CreateEmployeeUseCase createEmployeeUseCase;
  final UpdateEmployeeUseCase updateEmployeeUseCase;
  final DeleteEmployeeUseCase deleteEmployeeUseCase;
  final DeactivateEmployeeUseCase deactivateEmployeeUseCase;
  final ReactivateEmployeeUseCase? reactivateEmployeeUseCase;
  final GetDepartmentsUseCase getDepartmentsUseCase;
  final GetActiveWorkPeriodUseCase? getActiveWorkPeriodUseCase;

  StreamSubscription<List<Employee>>? _employeesSubscription;

  EmployeesBloc({
    required this.getEmployeesUseCase,
    this.getCachedEmployeesUseCase,
    required this.createEmployeeUseCase,
    required this.updateEmployeeUseCase,
    required this.deleteEmployeeUseCase,
    required this.deactivateEmployeeUseCase,
    this.reactivateEmployeeUseCase,
    required this.getDepartmentsUseCase,
    this.getActiveWorkPeriodUseCase,
  }) : super(_resolveInitialState(getEmployeesUseCase, getDepartmentsUseCase)) {
    on<EmployeesFetchRequested>(_onFetchRequested);
    on<EmployeesSearchChanged>(_onSearchChanged);
    on<EmployeeDepartmentFilterChanged>(_onDepartmentFilterChanged);
    on<EmployeeStatusFilterChanged>(_onStatusFilterChanged);
    on<EmployeeCreateRequested>(_onCreateRequested);
    on<EmployeeUpdateRequested>(_onUpdateRequested);
    on<EmployeeDeleteRequested>(_onDeleteRequested);
    on<EmployeeDeactivateRequested>(_onDeactivateRequested);
    on<EmployeeReactivateRequested>(_onReactivateRequested);
    on<EmployeesCacheUpdated>(_onCacheUpdated);
    on<EmployeesDepartmentsLoadRequested>(_onDepartmentsLoadRequested);

    _employeesSubscription = getEmployeesUseCase.repository
        .watchEmployees()
        .listen((_) {
          add(const EmployeesCacheUpdated());
        });
  }

  @override
  Future<void> close() {
    _employeesSubscription?.cancel();
    return super.close();
  }

  static List<Employee> _sortList(List<Employee> list) {
    final copy = List<Employee>.from(list);
    copy.sort((a, b) => SortUtils.compareIds(a.id, b.id));
    return copy;
  }

  static List<Employee> _filterList(
    List<Employee> all,
    String query,
    String? departmentId,
    EmployeeStatusFilter statusFilter,
  ) {
    var result = all;
    if (statusFilter == EmployeeStatusFilter.active) {
      result = result.where((e) => e.isActive).toList();
    } else if (statusFilter == EmployeeStatusFilter.inactive) {
      result = result.where((e) => !e.isActive).toList();
    }
    if (departmentId != null) {
      result = result.where((e) => e.departmentId == departmentId).toList();
    }
    if (query.trim().isNotEmpty) {
      final lower = query.toLowerCase();
      result = result.where((e) {
        return e.fullName.toLowerCase().contains(lower) ||
            (e.jobTitle?.toLowerCase().contains(lower) ?? false) ||
            (e.departmentName?.toLowerCase().contains(lower) ?? false);
      }).toList();
    }
    return result;
  }

  static List<Employee> _enrichEmployeesList(
    List<Employee> employees,
    List<Department> departments,
  ) {
    return employees.map((emp) {
      String? enrichedDepartmentName = emp.departmentName;

      if (emp.departmentId != null) {
        final dept = departments
            .where((d) => d.id.toString() == emp.departmentId)
            .firstOrNull;
        if (dept != null) {
          enrichedDepartmentName = dept.name;
        }
      }

      if (enrichedDepartmentName != emp.departmentName) {
        return emp.copyWith(departmentName: enrichedDepartmentName);
      }
      return emp;
    }).toList();
  }

  static EmployeesState _resolveInitialState(
    GetEmployeesUseCase getEmployeesUseCase,
    GetDepartmentsUseCase getDepartmentsUseCase,
  ) {
    try {
      final snapshot = readSyncCachedRepo<Employee>(
        getEmployeesUseCase.repository,
      );
      if (snapshot != null && snapshot.hasSeedableCache) {
        final departments =
            readSyncCachedRepo<Department>(getDepartmentsUseCase.repository)
                ?.items ??
            <Department>[];
        final enriched = _enrichEmployeesList(snapshot.items, departments);
        final sorted = _sortList(enriched);
        return EmployeesLoaded(
          allEmployees: sorted,
          filteredEmployees: _filterList(
            sorted,
            '',
            null,
            EmployeeStatusFilter.active,
          ),
          statusFilter: EmployeeStatusFilter.active,
          departments: departments,
        );
      }
    } catch (_) {}
    return const EmployeesInitial();
  }

  List<Employee> _sort(List<Employee> list) => _sortList(list);

  List<Employee> _filter(
    List<Employee> all,
    String query,
    String? departmentId,
    EmployeeStatusFilter statusFilter,
  ) => _filterList(all, query, departmentId, statusFilter);

  List<Employee> _enrichEmployees(
    List<Employee> employees,
    List<Department> departments,
  ) => _enrichEmployeesList(employees, departments);

  Future<void> _onCacheUpdated(
    EmployeesCacheUpdated event,
    Emitter<EmployeesState> emit,
  ) async {
    final cacheResult = getCachedEmployeesUseCase != null
        ? await getCachedEmployeesUseCase!()
        : await getEmployeesUseCase.getCachedEmployees();

    cacheResult.fold((_) {}, (cached) {
      if (state is EmployeesLoaded) {
        final current = state as EmployeesLoaded;
        final enriched = _enrichEmployees(cached, current.departments);
        final sorted = _sort(enriched);
        emit(
          current.copyWith(
            allEmployees: sorted,
            filteredEmployees: _filter(
              sorted,
              current.searchQuery,
              current.departmentFilter,
              current.statusFilter,
            ),
          ),
        );
      } else if (cached.isNotEmpty) {
        final enriched = _enrichEmployees(cached, const []);
        final sorted = _sort(enriched);
        emit(
          EmployeesLoaded(
            allEmployees: sorted,
            filteredEmployees: _filter(
              sorted,
              '',
              null,
              EmployeeStatusFilter.active,
            ),
            statusFilter: EmployeeStatusFilter.active,
            departments: const [],
          ),
        );
      }
    });
  }

  Future<void> _onFetchRequested(
    EmployeesFetchRequested event,
    Emitter<EmployeesState> emit,
  ) async {
    final currentQuery = state is EmployeesLoaded
        ? (state as EmployeesLoaded).searchQuery
        : '';
    final currentDeptFilter = state is EmployeesLoaded
        ? (state as EmployeesLoaded).departmentFilter
        : null;
    final currentStatusFilter = state is EmployeesLoaded
        ? (state as EmployeesLoaded).statusFilter
        : EmployeeStatusFilter.active;
    final currentDepts = state is EmployeesLoaded
        ? (state as EmployeesLoaded).departments
        : <Department>[];

    final cacheResult = getCachedEmployeesUseCase != null
        ? await getCachedEmployeesUseCase!()
        : await getEmployeesUseCase.getCachedEmployees();
    var cached = cacheResult.getOrElse(() => []);

    cached = _enrichEmployees(cached, currentDepts);
    cached = _sort(cached);

    if (cached.isEmpty) {
      if (state is! EmployeesLoaded) emit(const EmployeesLoading());
    } else {
      emit(
        EmployeesLoaded(
          allEmployees: cached,
          filteredEmployees: _filter(
            cached,
            currentQuery,
            currentDeptFilter,
            currentStatusFilter,
          ),
          searchQuery: currentQuery,
          departmentFilter: currentDeptFilter,
          statusFilter: currentStatusFilter,
          departments: currentDepts,
          isActionInProgress: false,
        ),
      );
    }

    try {
      final result = await getEmployeesUseCase(forceRefresh: true);
      result.fold(
        (failure) {
          if (state is! EmployeesLoaded) {
            emit(EmployeesError(message: failure.message));
          }
        },
        (fresh) {
          final activeDepts = state is EmployeesLoaded
              ? (state as EmployeesLoaded).departments
              : currentDepts;
          final enriched = _enrichEmployees(fresh, activeDepts);
          final sorted = _sort(enriched);
          final activeQuery = state is EmployeesLoaded
              ? (state as EmployeesLoaded).searchQuery
              : currentQuery;
          final activeDept = state is EmployeesLoaded
              ? (state as EmployeesLoaded).departmentFilter
              : currentDeptFilter;
          final activeStatus = state is EmployeesLoaded
              ? (state as EmployeesLoaded).statusFilter
              : currentStatusFilter;
          emit(
            EmployeesLoaded(
              allEmployees: sorted,
              filteredEmployees: _filter(
                sorted,
                activeQuery,
                activeDept,
                activeStatus,
              ),
              searchQuery: activeQuery,
              departmentFilter: activeDept,
              statusFilter: activeStatus,
              departments: activeDepts,
              isActionInProgress: false,
            ),
          );
        },
      );
    } catch (e) {
      if (state is! EmployeesLoaded) {
        emit(EmployeesError(message: e.toString()));
      }
    }

    add(const EmployeesDepartmentsLoadRequested());
  }

  Future<void> _onDepartmentsLoadRequested(
    EmployeesDepartmentsLoadRequested event,
    Emitter<EmployeesState> emit,
  ) async {
    if (state is! EmployeesLoaded) return;
    final current = state as EmployeesLoaded;
    try {
      final result = await getDepartmentsUseCase();
      result.fold(
        (_) {},
        (depts) => emit(current.copyWith(departments: depts)),
      );
    } catch (e) {
      debugPrint('[EmployeesBloc] Departments load failed: $e');
    }
  }

  void _onSearchChanged(
    EmployeesSearchChanged event,
    Emitter<EmployeesState> emit,
  ) {
    if (state is EmployeesLoaded) {
      final current = state as EmployeesLoaded;
      emit(
        current.copyWith(
          searchQuery: event.query,
          filteredEmployees: _filter(
            current.allEmployees,
            event.query,
            current.departmentFilter,
            current.statusFilter,
          ),
        ),
      );
    }
  }

  void _onDepartmentFilterChanged(
    EmployeeDepartmentFilterChanged event,
    Emitter<EmployeesState> emit,
  ) {
    if (state is EmployeesLoaded) {
      final current = state as EmployeesLoaded;
      final newFilter = event.departmentId;
      emit(
        EmployeesLoaded(
          allEmployees: current.allEmployees,
          filteredEmployees: _filter(
            current.allEmployees,
            current.searchQuery,
            newFilter,
            current.statusFilter,
          ),
          searchQuery: current.searchQuery,
          departmentFilter: newFilter,
          statusFilter: current.statusFilter,
          departments: current.departments,
          isActionInProgress: false,
        ),
      );
    }
  }

  void _onStatusFilterChanged(
    EmployeeStatusFilterChanged event,
    Emitter<EmployeesState> emit,
  ) {
    if (state is EmployeesLoaded) {
      final current = state as EmployeesLoaded;
      emit(
        current.copyWith(
          statusFilter: event.statusFilter,
          filteredEmployees: _filter(
            current.allEmployees,
            current.searchQuery,
            current.departmentFilter,
            event.statusFilter,
          ),
        ),
      );
    }
  }

  Future<void> _onCreateRequested(
    EmployeeCreateRequested event,
    Emitter<EmployeesState> emit,
  ) async {
    if (state is! EmployeesLoaded) return;
    final current = state as EmployeesLoaded;
    emit(current.copyWith(isActionInProgress: true));

    final result = await createEmployeeUseCase(
      firstName: event.firstName,
      middleName: event.middleName,
      lastName: event.lastName,
      nationalId: event.nationalId,
      mobileNumber: event.mobileNumber,
      jobTitle: event.jobTitle,
      departmentId: event.departmentId,
      dailyWage: event.dailyWage,
    );

    result.fold(
      (failure) => emit(
        current.copyWith(
          actionMessage: failure.message,
          isActionInProgress: false,
        ),
      ),
      (created) {
        final updatedAll = _sort([created, ...current.allEmployees]);
        emit(
          EmployeesLoaded(
            allEmployees: updatedAll,
            filteredEmployees: _filter(
              updatedAll,
              current.searchQuery,
              current.departmentFilter,
              current.statusFilter,
            ),
            searchQuery: current.searchQuery,
            departmentFilter: current.departmentFilter,
            statusFilter: current.statusFilter,
            departments: current.departments,
            actionMessage: 'employeeCreated',
            isActionInProgress: false,
          ),
        );
      },
    );
  }

  Future<void> _onUpdateRequested(
    EmployeeUpdateRequested event,
    Emitter<EmployeesState> emit,
  ) async {
    if (state is! EmployeesLoaded) return;
    final current = state as EmployeesLoaded;
    emit(current.copyWith(isActionInProgress: true));

    final result = await updateEmployeeUseCase(
      id: event.id,
      firstName: event.firstName,
      middleName: event.middleName,
      lastName: event.lastName,
      nationalId: event.nationalId,
      mobileNumber: event.mobileNumber,
      jobTitle: event.jobTitle,
      departmentId: event.departmentId,
      dailyWage: event.dailyWage,
    );

    result.fold(
      (failure) => emit(
        current.copyWith(
          actionMessage: failure.message,
          isActionInProgress: false,
        ),
      ),
      (updated) {
        final updatedAll = _sort(
          current.allEmployees
              .map((e) => e.id == updated.id ? updated : e)
              .toList(),
        );
        emit(
          EmployeesLoaded(
            allEmployees: updatedAll,
            filteredEmployees: _filter(
              updatedAll,
              current.searchQuery,
              current.departmentFilter,
              current.statusFilter,
            ),
            searchQuery: current.searchQuery,
            departmentFilter: current.departmentFilter,
            statusFilter: current.statusFilter,
            departments: current.departments,
            actionMessage: 'employeeUpdated',
            isActionInProgress: false,
          ),
        );
      },
    );
  }

  Future<void> _onDeleteRequested(
    EmployeeDeleteRequested event,
    Emitter<EmployeesState> emit,
  ) async {
    if (state is! EmployeesLoaded) return;
    final current = state as EmployeesLoaded;
    emit(current.copyWith(isActionInProgress: true));

    try {
      final result = await deleteEmployeeUseCase(event.id);
      result.fold(
        (failure) => emit(
          current.copyWith(
            actionMessage: failure.message,
            isActionInProgress: false,
          ),
        ),
        (_) {
          final updatedAll = current.allEmployees
              .where((e) => e.id != event.id)
              .toList();
          emit(
            EmployeesLoaded(
              allEmployees: updatedAll,
              filteredEmployees: _filter(
                updatedAll,
                current.searchQuery,
                current.departmentFilter,
                current.statusFilter,
              ),
              searchQuery: current.searchQuery,
              departmentFilter: current.departmentFilter,
              statusFilter: current.statusFilter,
              departments: current.departments,
              actionMessage: 'employeeDeleted',
              isActionInProgress: false,
            ),
          );
        },
      );
    } on StateError catch (e) {
      emit(
        EmployeesError(
          message: e.message,
          cachedEmployees: current.allEmployees,
        ),
      );
    } catch (e) {
      emit(
        EmployeesError(
          message: e.toString(),
          cachedEmployees: current.allEmployees,
        ),
      );
    }
  }

  Future<void> _onDeactivateRequested(
    EmployeeDeactivateRequested event,
    Emitter<EmployeesState> emit,
  ) async {
    if (state is! EmployeesLoaded) return;
    final current = state as EmployeesLoaded;
    emit(current.copyWith(isActionInProgress: true));

    try {
      final result = await deactivateEmployeeUseCase(event.id);
      result.fold(
        (failure) => emit(
          current.copyWith(
            actionMessage: failure.message,
            isActionInProgress: false,
          ),
        ),
        (_) {
          final updatedAll = current.allEmployees
              .map(
                (e) => e.id == event.id
                    ? e.copyWith(isActive: false, isSynced: false)
                    : e,
              )
              .toList();
          emit(
            EmployeesLoaded(
              allEmployees: updatedAll,
              filteredEmployees: _filter(
                updatedAll,
                current.searchQuery,
                current.departmentFilter,
                current.statusFilter,
              ),
              searchQuery: current.searchQuery,
              departmentFilter: current.departmentFilter,
              statusFilter: current.statusFilter,
              departments: current.departments,
              actionMessage: 'employeeDeactivated',
              isActionInProgress: false,
            ),
          );
        },
      );
    } catch (e) {
      emit(
        current.copyWith(
          actionMessage: e.toString(),
          isActionInProgress: false,
        ),
      );
    }
  }

  Future<void> _onReactivateRequested(
    EmployeeReactivateRequested event,
    Emitter<EmployeesState> emit,
  ) async {
    if (state is! EmployeesLoaded) return;
    final current = state as EmployeesLoaded;
    final useCase = reactivateEmployeeUseCase;
    if (useCase == null) return;

    emit(current.copyWith(isActionInProgress: true));

    try {
      final result = await useCase(event.id);
      result.fold(
        (failure) => emit(
          current.copyWith(
            actionMessage: failure.message,
            isActionInProgress: false,
          ),
        ),
        (reactivated) {
          final updatedAll = _sort(
            current.allEmployees
                .map((e) => e.id == event.id ? reactivated : e)
                .toList(),
          );
          emit(
            EmployeesLoaded(
              allEmployees: updatedAll,
              filteredEmployees: _filter(
                updatedAll,
                current.searchQuery,
                current.departmentFilter,
                current.statusFilter,
              ),
              searchQuery: current.searchQuery,
              departmentFilter: current.departmentFilter,
              statusFilter: current.statusFilter,
              departments: current.departments,
              actionMessage: 'employeeReactivated',
              isActionInProgress: false,
            ),
          );
        },
      );
    } catch (e) {
      emit(
        current.copyWith(
          actionMessage: e.toString(),
          isActionInProgress: false,
        ),
      );
    }
  }
}
