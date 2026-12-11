# FarmERP - Workforce & Employee Management Module

This repository contains the `employees` feature module extracted from **FarmERP**, a multi-tenant agricultural ERP built with Flutter and Dart (`com.ch1b1.farmerp` on Google Play). It demonstrates Feature-First Clean Architecture, BLoC state management, offline-first Hive CE caching with outbox sync, and responsive mobile/tablet/desktop layouts across 56 Dart files.

* **App Demo:** [Watch on YouTube](https://www.youtube.com/watch?v=fwcBo6fPIsE)

## Architecture Overview

The module separates domain rules, data sources/repositories, and UI into three layers under `lib/features/employees/`, backed by shared core infrastructure in the main app:

```text
lib/
├── core/
│   ├── cache/
│   │   └── sync_cache_provider.dart     # Synchronous cache seeding for zero-flash startup
│   ├── constants/
│   │   ├── api_constants.dart           # Production, bootstrap, and local probe URLs
│   │   └── constants.dart               # Theme palettes, design tokens, layout helpers
│   ├── di/
│   │   └── injection_container.dart     # GetIt dependency registration
│   ├── errors/
│   │   ├── exceptions.dart              # Data-layer exceptions
│   │   └── failures.dart                # Domain failures (Server, Network, Cache, Auth, Validation)
│   ├── layout_manager/
│   │   └── adaptive_layout_manager.dart # Mobile (<600), Tablet (600-1023), Desktop (1024+)
│   ├── network/
│   │   ├── api_client.dart              # Dio client setup
│   │   ├── auth_event_bus.dart          # Session epoch & auth resume/unauthorized events
│   │   ├── auth_interceptor.dart        # JWT + X-Farm-Id injection & single-flight 401 refresh
│   │   ├── basic_network_interceptor.dart
│   │   ├── failover_interceptor.dart    # Idempotency-gated dead-host failover
│   │   └── network_info.dart            # Connectivity check wrapper
│   ├── routing/
│   │   ├── app_router.dart              # GoRouter routes & ShellRoute wrapper
│   │   ├── go_router_refresh_stream.dart
│   │   └── rbac_guard.dart              # Fail-closed role-based route guard
│   ├── services/
│   │   ├── permissions_service.dart     # Dynamic role permissions cache
│   │   ├── remote_endpoint_service.dart # Remote bootstrap endpoint discovery
│   │   ├── session_manager.dart         # Farm switching & cross-user outbox isolation
│   │   ├── storage_service.dart         # Farm-scoped Hive CE box & outbox lifecycle
│   │   └── subscription_service.dart    # Tenant subscription notice state
│   ├── shell/
│   │   ├── drawer_favorites_cubit.dart  # Per-user pinned navigation routes
│   │   └── main_app_shell.dart          # AppBar, drawer, sync error listener, global providers
│   ├── sync/
│   │   ├── async_lock.dart              # Non-reentrant lock for outbox operations
│   │   ├── pending_mutation.dart        # Serialized outbox mutation model
│   │   └── sync_service.dart            # FIFO outbox drain, temp-ID swapping, 4xx rollbacks
│   ├── theme/
│   │   ├── app_spacing.dart
│   │   ├── language_cubit.dart          # English / Arabic runtime locale toggle
│   │   ├── native_theme_bridge.dart     # Android native splash/window theme sync
│   │   ├── theme.dart                   # Light, Dark, and OLED themes
│   │   ├── theme_cubit.dart
│   │   └── theme_state.dart
│   ├── utils/                           # Arabic numeral normalization, date/sort/logger/error helpers
│   └── widgets/                         # Shared buttons, inputs, cards, modals, skeletons
│
├── features/                            # 20 feature modules in the full app
│   ├── auth/
│   ├── contracts/
│   ├── crop_types/
│   ├── customer_statements/
│   ├── customers/
│   ├── dashboard/
│   ├── deliveries/
│   ├── departments/
│   ├── employees/                       # Included in this repository
│   │   ├── data/
│   │   │   ├── datasources/             # Local Hive CE + remote Dio data sources
│   │   │   ├── models/                  # DTOs with API & local JSON serialization
│   │   │   └── repositories/            # Offline-first repositories & outbox queuing
│   │   ├── domain/
│   │   │   ├── entities/                # Employee, Department, WorkPeriod, Withdrawal, Bonus, Settlement
│   │   │   ├── repositories/            # Repository interfaces
│   │   │   ├── usecases/                # 17 use case files
│   │   │   └── utils/                   # WorkPeriodCalculator
│   │   └── presentation/
│   │       ├── bloc/                    # EmployeesBloc & EmployeeProfileBloc
│   │       ├── screens/                 # EmployeesScreen & EmployeeProfileScreen
│   │       ├── utils/                   # EmployeeUiHelper
│   │       └── widgets/                 # Sheets, tiles, and mobile/tablet/desktop layouts
│   ├── fertilizer_categories/
│   ├── fertilizer_usage/
│   ├── fields/
│   ├── finance/
│   ├── inventory/
│   ├── planting_batches/
│   ├── purchase_orders/
│   ├── reports/
│   ├── sales_orders/
│   ├── tenants/
│   └── users/
├── l10n/                                # English & Arabic ARB localization (930 keys)
│   ├── app_en.arb
│   ├── app_ar.arb
│   └── app_localizations.dart
└── main.dart                            # Bootstrap, error handlers, Hive CE & sync init
```

## Module Highlights

### Domain Layer
* **17 Use Case Files:** Covers employee CRUD, soft deactivation/reactivation, department lookup, active/historical work periods, mid-period withdrawals and accrued bonuses (create/update/delete), period completion and settlement, and discarding unsynced offline periods.
* **`WorkPeriodCalculator`:** Computes worked days (accounting for morning `1.0` vs. afternoon `0.5` arrival), gross salary, and net payable balance (`totalSalary - totalWithdrawals + totalBonuses`).

### Data Layer & Offline-First Sync
* **Local-First Reads & Optimistic Writes:** Queries emit cached Hive CE data immediately while refreshing from the API in the background. Creates, updates, withdrawals, bonuses, and settlements write locally first (using temporary UUIDs) and enqueue `PendingMutation` entries for `SyncService`.
* **Cross-Module Write-Through:** Cash withdrawals and final salary settlements check account balance locally and update both `financeAccountsBox` and `financeLedgerBox` immediately, while bonuses remain accrued-only on the work period.
* **Functional Error Handling:** Repositories catch data-layer exceptions and return `Either<Failure, T>` via `dartz`.

### State Management & Responsive UI
* **`EmployeesBloc` & `EmployeeProfileBloc`:** Manage reactive Hive stream subscriptions, status filtering (`active`, `inactive`, `all`), department enrichment, search queries, and profile work-period/financial workflows.
* **Responsive Layouts:** `AdaptiveLayoutManager` switches between mobile (`< 600px`), tablet (`600px - 1023px`), and desktop (`>= 1024px`) layouts.

## Tech Stack

* **Framework:** Flutter / Dart
* **State Management:** `flutter_bloc`
* **Local Storage:** `hive_ce`
* **Networking:** `dio`
* **Routing:** `go_router`
* **Functional Types & Equality:** `dartz`, `equatable`
