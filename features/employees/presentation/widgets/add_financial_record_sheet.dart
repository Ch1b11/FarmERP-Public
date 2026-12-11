import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';

import '../../../../core/utils/arabic_number_utils.dart';
import '../../../../core/widgets/app_action_button.dart';
import '../../../../core/widgets/app_dropdown_field.dart';
import '../../../../core/widgets/app_editor_sheet.dart';
import '../../../../core/widgets/app_number_field.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/entities/work_bonus.dart';
import '../../domain/entities/work_withdrawal.dart';
import '../bloc/employee_profile_bloc.dart';
import '../bloc/employee_profile_event.dart';
import '../bloc/employee_profile_state.dart';

enum FinancialRecordType { withdrawal, bonus }

class AddFinancialRecordSheet extends StatefulWidget {
  final FinancialRecordType type;
  final String periodId;
  final WorkWithdrawal? existingWithdrawal;
  final WorkBonus? existingBonus;

  const AddFinancialRecordSheet({
    super.key,
    required this.type,
    required this.periodId,
    this.existingWithdrawal,
    this.existingBonus,
  });

  static Future<void> show(
    BuildContext context, {
    required FinancialRecordType type,
    required String periodId,
    WorkWithdrawal? existingWithdrawal,
    WorkBonus? existingBonus,
  }) {
    final bloc = context.read<EmployeeProfileBloc>();
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => BlocProvider.value(
        value: bloc,
        child: AddFinancialRecordSheet(
          type: type,
          periodId: periodId,
          existingWithdrawal: existingWithdrawal,
          existingBonus: existingBonus,
        ),
      ),
    );
  }

  @override
  State<AddFinancialRecordSheet> createState() =>
      _AddFinancialRecordSheetState();
}

class _AddFinancialRecordSheetState extends State<AddFinancialRecordSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amountCtrl;
  late final TextEditingController _notesCtrl;
  late DateTime _selectedDate;
  int? _selectedAccountId;

  bool get _isWithdrawal => widget.type == FinancialRecordType.withdrawal;
  bool get _isEditing =>
      widget.existingWithdrawal != null || widget.existingBonus != null;

  @override
  void initState() {
    super.initState();
    if (widget.existingWithdrawal != null) {
      final w = widget.existingWithdrawal!;
      _amountCtrl = TextEditingController(text: w.amount.toStringAsFixed(2));
      _notesCtrl = TextEditingController(text: w.notes ?? '');
      _selectedDate = w.date;
      _selectedAccountId = w.financialAccountId;
    } else if (widget.existingBonus != null) {
      final b = widget.existingBonus!;
      _amountCtrl = TextEditingController(text: b.amount.toStringAsFixed(2));
      _notesCtrl = TextEditingController(text: b.notes ?? '');
      _selectedDate = b.date;
    } else {
      _amountCtrl = TextEditingController();
      _notesCtrl = TextEditingController();
      _selectedDate = DateTime.now();
    }
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;

    final amount = ArabicNumberUtils.tryParseDouble(_amountCtrl.text.trim());
    if (amount == null || amount <= 0) return;

    final notes = _notesCtrl.text.trim().isEmpty
        ? null
        : _notesCtrl.text.trim();
    final bloc = context.read<EmployeeProfileBloc>();

    if (_isWithdrawal) {
      if (widget.existingWithdrawal != null) {
        final accId =
            _selectedAccountId ??
            widget.existingWithdrawal!.financialAccountId ??
            1;
        bloc.add(
          UpdateWithdrawalSubmitted(
            withdrawalId: widget.existingWithdrawal!.id,
            periodId: widget.periodId,
            amount: amount,
            date: _selectedDate,
            financialAccountId: accId,
            notes: notes,
          ),
        );
      } else {
        bloc.add(
          WithdrawalSubmitted(
            periodId: widget.periodId,
            amount: amount,
            date: _selectedDate,
            notes: notes,
          ),
        );
      }
    } else {
      if (widget.existingBonus != null) {
        bloc.add(
          UpdateBonusSubmitted(
            bonusId: widget.existingBonus!.id,
            periodId: widget.periodId,
            amount: amount,
            date: _selectedDate,
            notes: notes,
          ),
        );
      } else {
        bloc.add(
          BonusSubmitted(
            periodId: widget.periodId,
            amount: amount,
            date: _selectedDate,
            notes: notes,
          ),
        );
      }
    }

    Navigator.pop(context);
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(now.year - 2),
      lastDate: DateTime(now.year + 2),
    );
    if (picked != null) {
      setState(() {
        _selectedDate = picked;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    final accentColor = _isWithdrawal
        ? Colors.orange.shade800
        : Colors.green.shade700;
    final title = _isWithdrawal
        ? (_isEditing ? l10n.editWithdrawal : l10n.addWithdrawal)
        : (_isEditing ? l10n.editBonus : l10n.addBonus);
    final icon = _isWithdrawal
        ? Icons.money_off_rounded
        : Icons.add_circle_outline_rounded;
    final profileState = context.watch<EmployeeProfileBloc>().state;
    final accounts = profileState is EmployeeProfileLoaded
        ? profileState.financeAccounts.where((a) => a.active).toList()
        : const [];
    final effectiveAccountId =
        (_selectedAccountId != null &&
            accounts.any((a) => a.id == _selectedAccountId))
        ? _selectedAccountId
        : (accounts.isNotEmpty ? accounts.first.id : null);

    return AppEditorSheet(
      headerIcon: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: accentColor.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, color: accentColor, size: 24),
      ),
      title: title,
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppNumberField(
              controller: _amountCtrl,
              label: '${l10n.amount} *',
              hint: l10n.amountHint,
              unit: l10n.unitEgp,
              prefixIcon: Icons.payments_outlined,
              borderRadius: 12,
              allowDecimal: true,
              maxDecimalPlaces: 2,
              min: 0,
              exclusiveMin: true,
              isRequired: true,
              requiredErrorMessage: l10n.amountRequired,
              invalidErrorMessage: l10n.invalidAmount,
              validator: (parsed, _) {
                if (parsed == null || parsed <= 0) {
                  return l10n.invalidAmount;
                }
                return null;
              },
            ),
            const SizedBox(height: 16),
            InkWell(
              onTap: _pickDate,
              borderRadius: BorderRadius.circular(12),
              child: InputDecorator(
                decoration: InputDecoration(
                  labelText: l10n.date,
                  prefixIcon: const Icon(
                    Icons.calendar_today_outlined,
                    size: 20,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text(
                  DateFormat('yyyy-MM-dd').format(_selectedDate),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            AppTextField(
              controller: _notesCtrl,
              label: l10n.notesOptional,
              hint: l10n.notesHint,
              prefixIcon: Icons.note_alt_outlined,
              borderRadius: 12,
              maxLines: 2,
              validator: (v) {
                if (v != null && v.length > 500) {
                  return l10n.notesLengthError;
                }
                return null;
              },
            ),
            if (_isWithdrawal && _isEditing && accounts.isNotEmpty) ...[
              const SizedBox(height: 16),
              AppDropdownField<int>(
                label: l10n.financialAccountLabel,
                value: effectiveAccountId,
                prefixIconData: Icons.account_balance_wallet_outlined,
                items: accounts
                    .map(
                      (a) => DropdownMenuItem<int>(
                        value: a.id,
                        child: Text(a.name),
                      ),
                    )
                    .toList(),
                onChanged: (val) => setState(() => _selectedAccountId = val),
              ),
            ],
            const SizedBox(height: 24),
          ],
        ),
      ),
      actions: [
        AppActionButton(
          label: l10n.cancel,
          isFilled: false,
          onTap: () => Navigator.of(context).pop(),
        ),
        AppActionButton(
          label: l10n.save,
          isFilled: true,
          color: accentColor,
          onTap: _submit,
        ),
      ],
    );
  }
}
