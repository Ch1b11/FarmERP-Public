import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../../core/constants/constants.dart';
import '../../../../../core/widgets/app_responsive_grid.dart';
import '../../../../../core/widgets/app_search_bar.dart';
import '../../../../../core/widgets/empty_state_indicator.dart';
import '../../../../../core/widgets/skeleton_loader.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../domain/entities/department.dart';
import '../../../domain/entities/employee.dart';
import '../../bloc/employees_bloc.dart';
import '../../bloc/employees_event.dart';
import '../../bloc/employees_state.dart';
import '../employee_editor_sheet.dart';
import '../employee_list_tile.dart';

class EmployeesDesktopLayout extends StatefulWidget {
  final List<Employee> employees;
  final String searchQuery;
  final List<Department> departments;
  final String? selectedDepartmentId;
  final EmployeeStatusFilter selectedStatusFilter;
  final bool isLoading;

  const EmployeesDesktopLayout({
    super.key,
    required this.employees,
    this.searchQuery = '',
    this.departments = const [],
    this.selectedDepartmentId,
    this.selectedStatusFilter = EmployeeStatusFilter.active,
    this.isLoading = false,
  });

  @override
  State<EmployeesDesktopLayout> createState() => _EmployeesDesktopLayoutState();
}

class _EmployeesDesktopLayoutState extends State<EmployeesDesktopLayout> {
  late final TextEditingController _searchController;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(text: widget.searchQuery);
  }

  @override
  void didUpdateWidget(covariant EmployeesDesktopLayout oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.searchQuery != widget.searchQuery &&
        _searchController.text != widget.searchQuery) {
      _searchController.text = widget.searchQuery;
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;

    return RefreshIndicator(
      onRefresh: () async => context.read<EmployeesBloc>().add(
        const EmployeesFetchRequested(forceRefresh: true),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(32, 24, 32, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppSearchBar(
                  controller: _searchController,
                  hintText: l10n.searchEmployees,
                  onChanged: (v) => context.read<EmployeesBloc>().add(
                    EmployeesSearchChanged(v),
                  ),
                ),
                const SizedBox(height: 14),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final entry in [
                        (EmployeeStatusFilter.active, l10n.filterActive),
                        (EmployeeStatusFilter.inactive, l10n.filterInactive),
                        (EmployeeStatusFilter.all, l10n.filterAll),
                      ])
                        Padding(
                          padding: const EdgeInsetsDirectional.only(end: 8),
                          child: FilterChip(
                            label: Text(entry.$2),
                            selected: widget.selectedStatusFilter == entry.$1,
                            onSelected: (_) {
                              context.read<EmployeesBloc>().add(
                                EmployeeStatusFilterChanged(entry.$1),
                              );
                            },
                          ),
                        ),
                    ],
                  ),
                ),
                if (widget.departments.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        Padding(
                          padding: const EdgeInsetsDirectional.only(end: 8),
                          child: FilterChip(
                            label: Text(l10n.allDepartments),
                            selected: widget.selectedDepartmentId == null,
                            onSelected: (_) {
                              context.read<EmployeesBloc>().add(
                                const EmployeeDepartmentFilterChanged(null),
                              );
                            },
                          ),
                        ),
                        ...widget.departments.map((d) {
                          return Padding(
                            padding: const EdgeInsetsDirectional.only(end: 8),
                            child: FilterChip(
                              label: Text(d.name),
                              selected: widget.selectedDepartmentId == d.id,
                              onSelected: (_) {
                                context.read<EmployeesBloc>().add(
                                  EmployeeDepartmentFilterChanged(d.id),
                                );
                              },
                            ),
                          );
                        }),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    '${widget.employees.length} ${l10n.employees}',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: (widget.isLoading && widget.employees.isEmpty)
                ? const EmployeeListSkeleton()
                : widget.employees.isEmpty
                ? Center(
                    child: SingleChildScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      child: EmptyStateIndicator(
                        icon: widget.searchQuery.isNotEmpty
                            ? Icons.search_off_rounded
                            : Icons.people_outline_rounded,
                        message: widget.searchQuery.isNotEmpty
                            ? '${l10n.noEmployeesMatch} "${widget.searchQuery}"'
                            : l10n.noEmployeesFound,
                        verticalPadding: 48,
                      ),
                    ),
                  )
                : AppResponsiveGridBuilder(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.fromLTRB(
                      32,
                      8,
                      32,
                      AppLayout.bottomListClearance(context, hasFab: true),
                    ),
                    maxCrossAxisExtent: 500,
                    crossAxisSpacing: 16,
                    mainAxisSpacing: 16,
                    itemCount: widget.employees.length,
                    itemBuilder: (context, index) {
                      final emp = widget.employees[index];
                      return EmployeeListTile(
                        employee: emp,
                        onEdit: () =>
                            EmployeeEditorSheet.show(context, employee: emp),
                        onDelete: () => context.read<EmployeesBloc>().add(
                          EmployeeDeactivateRequested(emp.id),
                        ),
                        onReactivate: () => context.read<EmployeesBloc>().add(
                          EmployeeReactivateRequested(emp.id),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
