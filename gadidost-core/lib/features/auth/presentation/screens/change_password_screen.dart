import 'dart:developer' as developer;

import 'package:flutter/material.dart';
import 'package:gadidost_core/theme/app_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:gadidost_core/l10n/app_localizations.dart';

import 'package:gadidost_core/network/api_client.dart';
import 'package:gadidost_core/theme/app_theme.dart';
import 'package:gadidost_core/features/auth/presentation/controllers/auth_controller.dart';
import 'package:gadidost_core/utils/user_facing_error.dart';

class ChangePasswordScreen extends ConsumerStatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  ConsumerState<ChangePasswordScreen> createState() =>
      _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends ConsumerState<ChangePasswordScreen> {
  final _currentPasswordController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  bool _obscureCurrent = true;
  bool _obscureNew = true;
  bool _obscureConfirm = true;
  bool _isSubmitting = false;

  @override
  void dispose() {
    _currentPasswordController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  String _loginRouteForRole(String? role) {
    return '/login';
  }

  Future<void> _submit() async {
    final l10n = AppLocalizations.of(context)!;
    final currentPassword = _currentPasswordController.text;
    final newPassword = _newPasswordController.text;
    final confirmPassword = _confirmPasswordController.text;
    final role = ref.read(authSessionProvider).valueOrNull?.user.role;

    if (currentPassword.isEmpty ||
        newPassword.isEmpty ||
        confirmPassword.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.changePasswordAllFieldsRequired)),
      );
      return;
    }

    if (newPassword != confirmPassword) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.changePasswordMismatch)),
      );
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      developer.log('Submitting password change', name: 'SSK.Auth');
      await ref
          .read(authSessionProvider.notifier)
          .changePassword(
            currentPassword: currentPassword,
            newPassword: newPassword,
          );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            l10n.changePasswordSuccessLoggedOut,
          ),
          backgroundColor: Color(0xFF2FA56E),
          duration: Duration(seconds: 2),
        ),
      );

      await Future<void>.delayed(const Duration(milliseconds: 1200));
      await ref.read(authSessionProvider.notifier).logout();

      if (!mounted) return;
      context.go(_loginRouteForRole(role));
    } on ApiException catch (error) {
      developer.log(
        'Change password failed status=${error.statusCode} message=${userFacingError(error)}',
        name: 'SSK.Auth',
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(userFacingError(error)),
          backgroundColor: const Color(0xFFE23A4B),
        ),
      );
    } catch (error) {
      developer.log(
        'Change password unexpected error: $error',
        name: 'SSK.Auth',
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(userFacingError(error)),
          backgroundColor: const Color(0xFFE23A4B),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Theme(
      data: AppTheme.light,
      child: Scaffold(
        backgroundColor: const Color(0xFFF5F7FB),
        appBar: AppBar(
          backgroundColor: const Color(0xFFF5F7FB),
          foregroundColor: const Color(0xFF182344),
          elevation: 0,
          leading: IconButton(
            onPressed: () => context.pop(),
            icon: const Icon(AppIcons.arrow_back_rounded),
          ),
          title: Text(l10n.changePasswordScreenTitle),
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
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: const Color(0xFFE8EDF2)),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.03),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _passwordField(
                        label: l10n.changePasswordCurrentLabel,
                        hint: l10n.changePasswordCurrentHint,
                        controller: _currentPasswordController,
                        obscureText: _obscureCurrent,
                        onToggle: () =>
                            setState(() => _obscureCurrent = !_obscureCurrent),
                      ),
                      const SizedBox(height: 16),
                      _passwordField(
                        label: l10n.changePasswordNewLabel,
                        hint: l10n.changePasswordNewHint,
                        controller: _newPasswordController,
                        obscureText: _obscureNew,
                        onChanged: (_) => setState(() {}),
                        onToggle: () =>
                            setState(() => _obscureNew = !_obscureNew),
                      ),
                      const SizedBox(height: 18),
                      _PasswordStrengthMeter(
                        password: _newPasswordController.text,
                      ),
                      const SizedBox(height: 18),
                      _passwordField(
                        label: l10n.changePasswordConfirmLabel,
                        hint: l10n.changePasswordConfirmHint,
                        controller: _confirmPasswordController,
                        obscureText: _obscureConfirm,
                        onToggle: () =>
                            setState(() => _obscureConfirm = !_obscureConfirm),
                      ),
                      const SizedBox(height: 22),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: _isSubmitting ? null : _submit,
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF2FA56E),
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(18),
                            ),
                          ),
                          child: _isSubmitting
                              ? const SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : Text(l10n.changePasswordSubmitButton),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _passwordField({
    required String label,
    required String hint,
    required TextEditingController controller,
    required bool obscureText,
    required VoidCallback onToggle,
    ValueChanged<String>? onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: Color(0xFF354267),
            fontSize: 14,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 7),
        TextField(
          controller: controller,
          obscureText: obscureText,
          onChanged: onChanged,
          cursorColor: const Color(0xFF2FA56E),
          style: const TextStyle(color: Color(0xFF182344), fontSize: 14),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: const TextStyle(color: Color(0xFF7783A2)),
            prefixIcon: const Icon(
              AppIcons.lock_outline_rounded,
              color: Color(0xFF657291),
              size: 22,
            ),
            suffixIcon: IconButton(
              onPressed: onToggle,
              icon: Icon(
                obscureText
                    ? AppIcons.visibility_off_outlined
                    : AppIcons.visibility_outlined,
                color: const Color(0xFF3E4867),
                size: 22,
              ),
            ),
            filled: true,
            fillColor: const Color(0xFFFCFDFF),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 18,
              vertical: 14,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(18),
              borderSide: const BorderSide(color: Color(0xFFD5E0F3)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(18),
              borderSide: const BorderSide(
                color: Color(0xFF1764E8),
                width: 1.5,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _PasswordStrengthMeter extends StatelessWidget {
  const _PasswordStrengthMeter({required this.password});

  final String password;

  int get _score {
    if (password.isEmpty) return 0;

    final checks = [
      password.length >= 8,
      RegExp(r'[A-Z]').hasMatch(password),
      RegExp(r'[a-z]').hasMatch(password),
      RegExp(r'\d').hasMatch(password),
      RegExp(r'[^A-Za-z0-9]').hasMatch(password),
    ];

    return checks.where((passed) => passed).length.clamp(1, 4);
  }

  Color get _color {
    return switch (_score) {
      0 => const Color(0xFF98A2B3),
      1 => const Color(0xFFE23A4B),
      2 => const Color(0xFFF59E0B),
      3 => const Color(0xFF1764E8),
      _ => const Color(0xFF13A86B),
    };
  }

  String labelOf(AppLocalizations l10n) {
    return switch (_score) {
      0 => l10n.changePasswordStrengthTitle,
      1 => l10n.changePasswordStrengthWeak,
      2 => l10n.changePasswordStrengthFair,
      3 => l10n.changePasswordStrengthGood,
      _ => l10n.changePasswordStrengthStrong,
    };
  }

  String hintOf(AppLocalizations l10n) {
    if (password.isEmpty) return l10n.changePasswordStrengthEmptyHint;
    if (password.length < 8) return l10n.changePasswordStrengthMinLength;
    if (!RegExp(r'[A-Z]').hasMatch(password)) {
      return l10n.changePasswordStrengthUppercase;
    }
    if (!RegExp(r'[a-z]').hasMatch(password)) {
      return l10n.changePasswordStrengthLowercase;
    }
    if (!RegExp(r'\d').hasMatch(password)) {
      return l10n.changePasswordStrengthNumber;
    }
    if (!RegExp(r'[^A-Za-z0-9]').hasMatch(password)) {
      return l10n.changePasswordStrengthSymbol;
    }
    return l10n.changePasswordStrengthStrongHint;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final score = _score;
    final color = _color;
    final label = labelOf(l10n);
    final hint = hintOf(l10n);

    return Row(
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            shape: BoxShape.circle,
          ),
          child: Icon(
            score >= 4
                ? AppIcons.verified_user_outlined
                : AppIcons.shield_outlined,
            color: color,
            size: 22,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      label,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: const Color(0xFF354267),
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (password.isNotEmpty)
                    Text(
                      '$score/4',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: color,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                hint,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: const Color(0xFF5C6B8C),
                  fontSize: 11,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: List.generate(
                  4,
                  (index) => Expanded(
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      height: 7,
                      margin: EdgeInsets.only(right: index == 3 ? 0 : 8),
                      decoration: BoxDecoration(
                        color: index < score ? color : const Color(0xFFE0E7F3),
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
