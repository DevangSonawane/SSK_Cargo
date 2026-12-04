import 'package:flutter/material.dart';
import 'package:gadidost_core/theme/app_icons.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:gadidost_core/network/api_client.dart';
import 'package:gadidost_core/theme/app_tokens.dart';
import 'package:gadidost_core/l10n/app_localizations.dart';
import 'package:gadidost_core/features/auth/presentation/controllers/auth_controller.dart';
import 'package:gadidost_client/screens/client_payment_methods_shared.dart';
import 'package:gadidost_core/utils/user_facing_error.dart';

class ClientPaymentMethodAddScreen extends ConsumerStatefulWidget {
  const ClientPaymentMethodAddScreen({super.key});

  @override
  ConsumerState<ClientPaymentMethodAddScreen> createState() =>
      _ClientPaymentMethodAddScreenState();
}

class _ClientPaymentMethodAddScreenState
    extends ConsumerState<ClientPaymentMethodAddScreen> {
  final _formKey = GlobalKey<FormState>();
  final _upiController = TextEditingController();
  final _brandController = TextEditingController();
  final _last4Controller = TextEditingController();
  final _bankSearchController = TextEditingController();
  final _walletSearchController = TextEditingController();
  final _accountController = TextEditingController();
  final _ifscController = TextEditingController();
  final _noteController = TextEditingController();

  String _methodType = 'upi';
  String _selectedBank = paymentBankOptions.first.name;
  String _selectedWallet = paymentWalletOptions.first.label;
  bool _setAsDefault = false;
  bool _saving = false;
  String? _errorMessage;

  @override
  void dispose() {
    _upiController.dispose();
    _brandController.dispose();
    _last4Controller.dispose();
    _bankSearchController.dispose();
    _walletSearchController.dispose();
    _accountController.dispose();
    _ifscController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  PaymentMethodDraft? _buildDraft() {
    final l10n = AppLocalizations.of(context)!;
    final note = _noteController.text.trim();

    switch (_methodType) {
      case 'upi':
        final upiId = _upiController.text.trim();
        if (!RegExp(r'^[\w.-]+@[\w.-]+$').hasMatch(upiId)) {
          setState(() {
            _errorMessage = l10n.clientPaymentAddUpiInvalid;
          });
          return null;
        }
        final details = <String, dynamic>{'upi_id': upiId};
        if (note.isNotEmpty) details['note'] = note;
        return PaymentMethodDraft(
          methodType: 'upi',
          label: upiId,
          details: details,
        );
      case 'card':
        final brand = _brandController.text.trim();
        final last4 = _last4Controller.text.replaceAll(RegExp(r'\D'), '');
        if (brand.isEmpty) {
          setState(() {
            _errorMessage = l10n.clientPaymentAddBrandRequired;
          });
          return null;
        }
        if (last4.length != 4) {
          setState(() {
            _errorMessage = l10n.clientPaymentAddLast4Required;
          });
          return null;
        }
        final details = <String, dynamic>{'brand': brand, 'last4': last4};
        if (note.isNotEmpty) details['note'] = note;
        return PaymentMethodDraft(
          methodType: 'card',
          label: '$brand •••• $last4',
          details: details,
        );
      case 'netbanking':
        final bank = _selectedBank.trim();
        final accountNumber = _accountController.text.replaceAll(
          RegExp(r'\D'),
          '',
        );
        final ifsc = _ifscController.text.trim().toUpperCase();
        if (bank.isEmpty) {
          setState(() {
            _errorMessage = l10n.clientPaymentAddBankRequired;
          });
          return null;
        }
        if (accountNumber.length < 9 || accountNumber.length > 18) {
          setState(() {
            _errorMessage = l10n.clientPaymentAddAccountInvalid;
          });
          return null;
        }
        if (!RegExp(r'^[A-Z]{4}0[A-Z0-9]{6}$').hasMatch(ifsc)) {
          setState(() {
            _errorMessage = l10n.clientPaymentAddIfscInvalid;
          });
          return null;
        }
        final details = <String, dynamic>{
          'bank': bank,
          'ifsc': ifsc,
          'account_last4': accountNumber.substring(accountNumber.length - 4),
          'account_number': accountNumber,
        };
        if (note.isNotEmpty) details['note'] = note;
        return PaymentMethodDraft(
          methodType: 'netbanking',
          label: bank,
          details: details,
        );
      case 'wallet':
        final wallet = _selectedWallet.trim();
        if (wallet.isEmpty) {
          setState(() {
            _errorMessage = l10n.clientPaymentAddWalletRequired;
          });
          return null;
        }
        final details = <String, dynamic>{'wallet': wallet};
        if (note.isNotEmpty) details['note'] = note;
        return PaymentMethodDraft(
          methodType: 'wallet',
          label: wallet,
          details: details,
        );
      default:
        return null;
    }
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    final draft = _buildDraft();
    if (draft == null) {
      return;
    }

    final session = ref.read(authSessionProvider).valueOrNull;
    if (session == null) {
      setState(() {
        _errorMessage = AppLocalizations.of(
          context,
        )!.clientPaymentAddSignInRequired;
      });
      return;
    }

    setState(() {
      _saving = true;
      _errorMessage = null;
    });

    final navigator = Navigator.of(context);
    try {
      final response = await ref
          .read(apiClientProvider)
          .createSavedPaymentMethod(
            accessToken: session.tokens.accessToken,
            methodType: draft.methodType,
            label: draft.label,
            details: draft.details,
          );
      final saved = SavedPaymentMethod.fromJson(
        pickResponseItem(response, 'paymentMethod'),
      );
      if (!mounted) return;
      if (saved.id.isNotEmpty && _setAsDefault) {
        try {
          await ref
              .read(apiClientProvider)
              .setDefaultSavedPaymentMethod(
                accessToken: session.tokens.accessToken,
                id: saved.id,
              );
        } catch (_) {
          // Saving succeeded even if the follow-up default call fails.
        }
      }
      navigator.pop(true);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = userFacingError(error);
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = userFacingError(error);
      });
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    return Scaffold(
      backgroundColor: colors.canvas,
      appBar: AppBar(
        backgroundColor: colors.canvas,
        elevation: 0,
        leading: IconButton(
          onPressed: () => context.pop(),
          icon: const Icon(AppIcons.arrow_back_rounded),
        ),
        title: Text(l10n.clientPaymentAddTitle),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: colors.line),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.03),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        l10n.clientPaymentAddTypeLabel,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: colors.textSecondary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final width = constraints.maxWidth;
                          final columns = width >= 520 ? 4 : 2;
                          return GridView.count(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            crossAxisCount: columns,
                            mainAxisSpacing: 8,
                            crossAxisSpacing: 8,
                            childAspectRatio: 0.92,
                            children: [
                              for (final option in paymentMethodTypeOptions)
                                _TypeChip(
                                  label: _paymentMethodTypeLabel(
                                    l10n,
                                    option.id,
                                  ),
                                  icon: option.icon,
                                  selected: _methodType == option.id,
                                  onTap: () => setState(() {
                                    _methodType = option.id;
                                    _errorMessage = null;
                                  }),
                                ),
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: 14),
                      if (_methodType == 'upi') ...[
                        _FieldLabel(text: l10n.clientPaymentAddUpiLabel),
                        const SizedBox(height: 8),
                        _CardField(
                          child: TextFormField(
                            controller: _upiController,
                            keyboardType: TextInputType.emailAddress,
                            textInputAction: TextInputAction.next,
                            decoration: const InputDecoration(
                              hintText: 'name@okhdfc',
                              border: InputBorder.none,
                            ),
                          ),
                        ),
                      ] else if (_methodType == 'card') ...[
                        _FieldLabel(text: l10n.clientPaymentAddBrandLabel),
                        const SizedBox(height: 8),
                        _CardField(
                          child: TextFormField(
                            controller: _brandController,
                            textInputAction: TextInputAction.next,
                            decoration: const InputDecoration(
                              hintText: 'HDFC Bank',
                              border: InputBorder.none,
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        _FieldLabel(text: l10n.clientPaymentAddLast4Label),
                        const SizedBox(height: 8),
                        _CardField(
                          child: TextFormField(
                            controller: _last4Controller,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(4),
                            ],
                            textInputAction: TextInputAction.next,
                            decoration: const InputDecoration(
                              hintText: '4242',
                              border: InputBorder.none,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          l10n.clientPaymentAddCardNote,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: colors.textTertiary),
                        ),
                      ] else if (_methodType == 'netbanking') ...[
                        _FieldLabel(text: l10n.clientPaymentAddBankLabel),
                        const SizedBox(height: 8),
                        _CardField(
                          child: TextFormField(
                            controller: _bankSearchController,
                            decoration: InputDecoration(
                              hintText: l10n.clientPaymentAddBankSearchHint,
                              border: InputBorder.none,
                              isDense: true,
                            ),
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                        const SizedBox(height: 10),
                        _BankGrid(
                          banks: paymentBankOptions
                              .where(
                                (bank) => bank.name.toLowerCase().contains(
                                  _bankSearchController.text
                                      .trim()
                                      .toLowerCase(),
                                ),
                              )
                              .toList(growable: false),
                          selectedBank: _selectedBank,
                          onSelect: (bank) => setState(() {
                            _selectedBank = bank;
                            _errorMessage = null;
                          }),
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _FieldLabel(
                                    text: l10n.clientPaymentAddAccountLabel,
                                  ),
                                  const SizedBox(height: 8),
                                  _CardField(
                                    child: TextFormField(
                                      controller: _accountController,
                                      keyboardType: TextInputType.number,
                                      inputFormatters: [
                                        FilteringTextInputFormatter.digitsOnly,
                                        LengthLimitingTextInputFormatter(18),
                                      ],
                                      decoration: const InputDecoration(
                                        hintText: 'e.g. 123456789012',
                                        border: InputBorder.none,
                                        isDense: true,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _FieldLabel(
                                    text: l10n.clientPaymentAddIfscLabel,
                                  ),
                                  const SizedBox(height: 8),
                                  _CardField(
                                    child: TextFormField(
                                      controller: _ifscController,
                                      textCapitalization:
                                          TextCapitalization.characters,
                                      inputFormatters: [
                                        LengthLimitingTextInputFormatter(11),
                                        FilteringTextInputFormatter.allow(
                                          RegExp(r'[A-Za-z0-9]'),
                                        ),
                                      ],
                                      decoration: const InputDecoration(
                                        hintText: 'HDFC0001234',
                                        border: InputBorder.none,
                                        isDense: true,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ] else if (_methodType == 'wallet') ...[
                        _FieldLabel(text: l10n.clientPaymentAddWalletLabel),
                        const SizedBox(height: 8),
                        _CardField(
                          child: TextFormField(
                            controller: _walletSearchController,
                            decoration: InputDecoration(
                              hintText: l10n.clientPaymentAddWalletSearchHint,
                              border: InputBorder.none,
                              isDense: true,
                            ),
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                        const SizedBox(height: 10),
                        _WalletGrid(
                          wallets: paymentWalletOptions
                              .where(
                                (wallet) => wallet.label.toLowerCase().contains(
                                  _walletSearchController.text
                                      .trim()
                                      .toLowerCase(),
                                ),
                              )
                              .toList(growable: false),
                          selectedWallet: _selectedWallet,
                          onSelect: (wallet) => setState(() {
                            _selectedWallet = wallet;
                            _errorMessage = null;
                          }),
                        ),
                      ],
                      const SizedBox(height: 14),
                      _FieldLabel(text: l10n.clientPaymentAddNoteLabel),
                      const SizedBox(height: 8),
                      _CardField(
                        child: TextFormField(
                          controller: _noteController,
                          maxLength: 60,
                          decoration: const InputDecoration(
                            hintText: 'e.g. Corporate Account, Backup Funding',
                            border: InputBorder.none,
                            counterText: '',
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      CheckboxListTile(
                        value: _setAsDefault,
                        onChanged: (value) {
                          setState(() {
                            _setAsDefault = value ?? false;
                          });
                        },
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        title: Text(
                          l10n.clientPaymentAddDefaultOption,
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: colors.textSecondary),
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (_errorMessage != null) ...[
                        _InlineError(message: _errorMessage!),
                        const SizedBox(height: 14),
                      ],
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: _saving ? null : _save,
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF2FA56E),
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(18),
                            ),
                          ),
                          child: _saving
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    valueColor: AlwaysStoppedAnimation<Color>(
                                      Colors.white,
                                    ),
                                  ),
                                )
                              : Text(l10n.clientPaymentAddSaveButton),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        l10n.clientPaymentAddPrivacyNote,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: colors.textTertiary,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BankGrid extends StatelessWidget {
  const _BankGrid({
    required this.banks,
    required this.selectedBank,
    required this.onSelect,
  });

  final List<PaymentBankOption> banks;
  final String selectedBank;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    if (banks.isEmpty) {
      return const SizedBox.shrink();
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final columns = width >= 700 ? 3 : 2;
        return GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: columns,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 3.1,
          children: [
            for (final bank in banks)
              _SelectableLogoTile(
                label: bank.name,
                selected: selectedBank == bank.name,
                onTap: () => onSelect(bank.name),
                logo: Image.asset(bank.assetPath, fit: BoxFit.contain),
              ),
          ],
        );
      },
    );
  }
}

class _WalletGrid extends StatelessWidget {
  const _WalletGrid({
    required this.wallets,
    required this.selectedWallet,
    required this.onSelect,
  });

  final List<PaymentWalletOption> wallets;
  final String selectedWallet;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    if (wallets.isEmpty) {
      return const SizedBox.shrink();
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final columns = width >= 700 ? 3 : 2;
        return GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: columns,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 3.1,
          children: [
            for (final wallet in wallets)
              _SelectableLogoTile(
                label: wallet.label,
                selected: selectedWallet == wallet.label,
                onTap: () => onSelect(wallet.label),
                logo: Builder(builder: wallet.logoBuilder),
              ),
          ],
        );
      },
    );
  }
}

class _SelectableLogoTile extends StatelessWidget {
  const _SelectableLogoTile({
    required this.label,
    required this.selected,
    required this.onTap,
    required this.logo,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Widget logo;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: selected
              ? context.colors.brandFill
              : context.colors.fillSubtle,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? const Color(0xFF2FA56E) : context.colors.line,
          ),
        ),
        child: Row(
          children: [
            SizedBox(width: 24, height: 24, child: logo),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: selected
                      ? const Color(0xFF2FA56E)
                      : context.colors.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TypeChip extends StatelessWidget {
  const _TypeChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        decoration: BoxDecoration(
          color: selected
              ? context.colors.brandFill
              : context.colors.fillSubtle,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected ? const Color(0xFF2FA56E) : context.colors.line,
          ),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              color: selected
                  ? const Color(0xFF2FA56E)
                  : context.colors.textSecondary,
            ),
            const SizedBox(height: 6),
            Text(
              label,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: selected
                    ? const Color(0xFF2FA56E)
                    : context.colors.textSecondary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: Theme.of(context).textTheme.bodySmall?.copyWith(
        color: context.colors.textSecondary,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}

class _CardField extends StatelessWidget {
  const _CardField({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      decoration: BoxDecoration(
        color: context.colors.fillSubtle,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: context.colors.line),
      ),
      child: child,
    );
  }
}

class _InlineError extends StatelessWidget {
  const _InlineError({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF1F3),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFFECDD6)),
      ),
      child: Text(
        message,
        style: Theme.of(
          context,
        ).textTheme.bodySmall?.copyWith(color: const Color(0xFFB42318)),
      ),
    );
  }
}

String _paymentMethodTypeLabel(AppLocalizations l10n, String methodType) {
  switch (methodType) {
    case 'card':
      return l10n.clientPaymentTypeCard;
    case 'netbanking':
      return l10n.clientPaymentTypeBank;
    case 'wallet':
      return l10n.clientPaymentTypeWallet;
    case 'upi':
      return l10n.clientPaymentTypeUpi;
    default:
      return l10n.clientPaymentTypeMethod;
  }
}
