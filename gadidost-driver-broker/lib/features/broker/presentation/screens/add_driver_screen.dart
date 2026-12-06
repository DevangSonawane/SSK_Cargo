import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:gadidost_core/theme/app_icons.dart';
import 'package:gadidost_core/theme/app_tokens.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import 'package:gadidost_core/network/api_client.dart';
import 'package:gadidost_core/theme/app_theme.dart';
import 'package:gadidost_core/widgets/profile_avatar.dart';
import 'package:gadidost_core/features/auth/presentation/controllers/auth_controller.dart';
import 'package:gadidost_core/features/fleet/broker_flow_widgets.dart';
import 'package:gadidost_core/l10n/app_localizations.dart';
import 'package:gadidost_core/utils/user_facing_error.dart';

class AddDriverScreen extends ConsumerStatefulWidget {
  const AddDriverScreen({super.key, this.existingDriver});

  final BrokerDriver? existingDriver;

  @override
  ConsumerState<AddDriverScreen> createState() => _AddDriverScreenState();
}

class _AddDriverScreenState extends ConsumerState<AddDriverScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _licenseController = TextEditingController();
  final _aadhaarController = TextEditingController();
  final _licenseExpiryController = TextEditingController();
  final _truckIdController = TextEditingController();
  final _picker = ImagePicker();

  String? _selectedTruckId;
  String? _selectedStatus;
  bool _isSubmitting = false;
  Uint8List? _pickedAvatarBytes;
  String? _pickedAvatarDataUrl;
  String? _originalAvatarUrl;

  bool get _isEditing => widget.existingDriver != null;

  String _normalizeDigits(String value) {
    return value.replaceAll(RegExp(r'\D'), '');
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _licenseController.dispose();
    _aadhaarController.dispose();
    _licenseExpiryController.dispose();
    _truckIdController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    // Always fetch real trucks for the assignment dropdown — never serve
    // a cached list that could miss newly added vehicles.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.invalidate(brokerTrucksProvider((status: null, page: 1, limit: 50)));
    });
    final driver = widget.existingDriver;
    if (driver == null) {
      return;
    }

    _nameController.text = driver.name;
    _phoneController.text = driver.phone;
    _licenseController.text = driver.licenseNo;
    _licenseExpiryController.text = driver.licenseExpiry;
    _originalAvatarUrl = driver.avatar;
    _selectedStatus = _driverStatusToApiValue(driver.status);
    if (driver.assignedVehicle.isNotEmpty) {
      _truckIdController.text = driver.assignedVehicle;
    }
  }

  bool get _hasPickedAvatar => _pickedAvatarBytes != null;

  String? get _avatarPreviewUrl => _hasPickedAvatar ? null : _originalAvatarUrl;

  String _mimeTypeForName(String name) {
    final lower = name.toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.webp')) return 'image/webp';
    return 'image/jpeg';
  }

  String _buildDataUrl(Uint8List bytes, String name) {
    final mimeType = _mimeTypeForName(name);
    return 'data:$mimeType;base64,${base64Encode(bytes)}';
  }

  Future<void> _pickAvatar() async {
    final picked = await _picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
      maxWidth: 1600,
      maxHeight: 1600,
    );
    if (picked == null) {
      return;
    }

    final bytes = await picked.readAsBytes();
    if (!mounted) {
      return;
    }

    setState(() {
      _pickedAvatarBytes = bytes;
      _pickedAvatarDataUrl = _buildDataUrl(bytes, picked.name);
    });
  }

  Future<void> _pickLicenseExpiry() async {
    final currentText = _licenseExpiryController.text.trim();
    final today = DateTime.now();
    final parsedDate = DateTime.tryParse(currentText);
    final initialDate = parsedDate == null || parsedDate.isBefore(today)
        ? today.add(const Duration(days: 365))
        : parsedDate;

    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365 * 20)),
    );

    if (picked == null) {
      return;
    }

    if (!mounted) {
      return;
    }

    setState(() {
      _licenseExpiryController.text = _isoDate(picked);
    });
  }

  Future<void> _submitDriver(List<BrokerVehicle> trucks) async {
    if (_isSubmitting) return;

    final session = ref.read(authSessionProvider).valueOrNull;
    if (session == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!.addDriverPleaseSignInAgainToCreateA),
        ),
      );
      return;
    }

    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    final name = _nameController.text.trim();
    final email = _emailController.text.trim();
    final phone = _normalizeDigits(_phoneController.text);
    final licenseNo = _licenseController.text.trim();
    final aadhaar = _normalizeDigits(_aadhaarController.text);
    final licenseExpiry = _licenseExpiryController.text.trim();
    final manualTruckId = _truckIdController.text.trim();
    final avatar = _pickedAvatarDataUrl ?? _originalAvatarUrl ?? '';
    final selectedTruck = _selectedTruckId == null
        ? null
        : _truckById(trucks, _selectedTruckId!);
    final truckId = selectedTruck != null ? selectedTruck.id : manualTruckId;

    setState(() {
      _isSubmitting = true;
    });

    try {
      final apiClient = ref.read(apiClientProvider);
      if (_isEditing) {
        await apiClient.updateDriverProfile(
          accessToken: session.tokens.accessToken,
          id: widget.existingDriver!.id,
          driver:
              {
                'license_no': licenseNo,
                'license_expiry': licenseExpiry,
                if (aadhaar.isNotEmpty) 'aadhaar': aadhaar,
                'truck_id': truckId,
                if (avatar.isNotEmpty) 'avatar': avatar,
                if (_selectedStatus != null && _selectedStatus!.isNotEmpty)
                  'status': _selectedStatus,
              }..removeWhere(
                (key, value) =>
                    value == null || value.toString().trim().isEmpty,
              ),
        );
      } else {
        // Single register call, same payload shape as the web app — the
        // server generates the driver's temporary password.
        final registrationResponse = await apiClient.createDriverRegistration(
          accessToken: session.tokens.accessToken,
          driver: {
            'name': name,
            'phone': phone,
            'email': email,
            if (licenseNo.isNotEmpty) 'license_no': licenseNo,
            if (licenseExpiry.isNotEmpty) 'license_expiry': licenseExpiry,
            if (aadhaar.length == 12) 'aadhaar': aadhaar,
            if (truckId.isNotEmpty) 'truck_id': truckId,
          },
        );

        final driverId = _extractUserId(registrationResponse);
        // The register call already succeeded server-side at this point, so
        // a missing id must never surface as a failure (that phantom "Bad
        // state" error is what strands brokers into retrying with the same
        // email). Proceed with the success flow; only the extras update
        // needs an id and is skipped without one.
        final driverUpdate =
            <String, dynamic>{
              if (avatar.isNotEmpty) 'avatar': avatar,
              if (_selectedStatus != null && _selectedStatus!.isNotEmpty)
                'status': _selectedStatus,
            }..removeWhere(
              (key, value) => value == null || value.toString().trim().isEmpty,
            );

        if (driverUpdate.isNotEmpty && driverId.isNotEmpty) {
          await apiClient.updateDriverProfile(
            accessToken: session.tokens.accessToken,
            id: driverId,
            driver: driverUpdate,
          );
        }

        final tempPassword = _extractTempPassword(registrationResponse);
        if (!mounted) return;

        ref.invalidate(
          brokerDriversApiProvider((status: null, page: 1, limit: 10)),
        );
        ref.invalidate(
          brokerDriversApiProvider((status: null, page: 1, limit: 50)),
        );
        ref.invalidate(
          brokerDriversApiProvider((status: null, page: 1, limit: 100)),
        );
        ref.invalidate(brokerDriversProvider);
        ref.invalidate(
          brokerTrucksProvider((status: null, page: 1, limit: 50)),
        );

        await _showTempPasswordDialog(
          name: name,
          email: email,
          tempPassword: tempPassword,
        );
        if (!mounted) return;
        Navigator.of(context).pop();
        return;
      }

      if (!mounted) return;

      ref.invalidate(
        brokerDriversApiProvider((status: null, page: 1, limit: 10)),
      );
      ref.invalidate(
        brokerDriversApiProvider((status: null, page: 1, limit: 50)),
      );
      ref.invalidate(
        brokerDriversApiProvider((status: null, page: 1, limit: 100)),
      );
      ref.invalidate(brokerDriversProvider);
      ref.invalidate(brokerTrucksProvider((status: null, page: 1, limit: 50)));

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!.addDriverDriverProfileSavedSuccessfully),
          backgroundColor: AppColors.brand,
        ),
      );
      Navigator.of(context).pop();
    } on ApiException catch (error) {
      if (!mounted) return;
      // A deleted driver's email stays reserved server-side, so recreating
      // with the same email 409s. Don't dead-end on a snackbar: explain and
      // offer the way out (the existing record can be edited instead).
      if (!_isEditing && _isEmailTakenMessage(userFacingError(error))) {
        await _showEmailTakenDialog(email);
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(userFacingError(error)),
          backgroundColor: AppColors.dangerIcon,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(userFacingError(error)),
          backgroundColor: AppColors.dangerIcon,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
      }
    }
  }

  Future<void> _showTempPasswordDialog({
    required String name,
    required String email,
    required String tempPassword,
  }) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        backgroundColor: Colors.white,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 22, 22, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: AppColors.brandFill,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.brandBorder),
                    ),
                    child: const Icon(
                      AppIcons.check_circle_rounded,
                      color: AppColors.brandDark,
                      size: 26,
                    ),
                  ),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Text(
                      AppLocalizations.of(context)!.addDriverHasBeenRegisteredAndAddedToYour(name),
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.fillSubtle,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      email,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      AppLocalizations.of(context)!.addDriverTemporaryPassword,
                      style: TextStyle(
                        color: AppColors.textTertiary,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            tempPassword.isEmpty
                                ? AppLocalizations.of(context)!
                                      .addDriverSharedSeparately
                                : tempPassword,
                            style: const TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              fontFamily: 'monospace',
                              letterSpacing: 0.5,
                            ),
                          ),
                        ),
                        if (tempPassword.isNotEmpty)
                          InkWell(
                            onTap: () async {
                              await Clipboard.setData(
                                ClipboardData(text: tempPassword),
                              );
                              if (dialogContext.mounted) {
                                ScaffoldMessenger.of(
                                  dialogContext,
                                ).showSnackBar(
                                  SnackBar(
                                    content: Text(AppLocalizations.of(context)!.addDriverPasswordCopied),
                                    backgroundColor: AppColors.brand,
                                    duration: Duration(seconds: 1),
                                  ),
                                );
                              }
                            },
                            borderRadius: BorderRadius.circular(10),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.brand,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                AppLocalizations.of(context)!.addDriverCopy,
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Text(
                AppLocalizations.of(context)!.addDriverThisPasswordIsShownOnlyOnceThe,
                style: TextStyle(
                  color: AppColors.warningText,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.brand,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                  child: Text(
                    AppLocalizations.of(context)!.addDriverDone,
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Explains the reserved-email dead-end and routes the broker to the
  /// existing record instead of letting them retry forever.
  Future<void> _showEmailTakenDialog(String email) async {
    final openList = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => Dialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        backgroundColor: Colors.white,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 22, 22, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: AppColors.warningFill,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.warningBorder),
                    ),
                    child: const Icon(
                      AppIcons.email_rounded,
                      color: AppColors.warningText,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Text(
                      AppLocalizations.of(context)!.addDriverEmailAlreadyRegistered,
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        height: 1.25,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                AppLocalizations.of(context)!.addDriverIsAlreadyTiedToADriverAccount(email),
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () =>
                          Navigator.of(dialogContext).pop(false),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.textPrimary,
                        side: const BorderSide(color: AppColors.line),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                      child: Text(
                        AppLocalizations.of(context)!.addDriverKeepEditing,
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: () =>
                          Navigator.of(dialogContext).pop(true),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.brand,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                      child: Text(
                        AppLocalizations.of(context)!.addDriverViewDrivers,
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (openList == true && mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final trucksAsync = ref.watch(
      brokerTrucksProvider((status: null, page: 1, limit: 50)),
    );
    final trucks = trucksAsync.valueOrNull ?? const <BrokerVehicle>[];
    final driver = widget.existingDriver;
    final selectedTruckId =
        _selectedTruckId ??
        (driver == null
            ? null
            : _truckIdForDriver(trucks, driver.assignedVehicle));

    return Theme(
      data: AppTheme.clientLight,
      child: Scaffold(
        backgroundColor: AppColors.canvas,
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 28),
            children: [
              Row(
                children: [
                  BrokerBackButton(
                    onTap: () => Navigator.of(context).maybePop(),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _isEditing ? l10n.addDriverEditTitle : l10n.addDriverAddTitle,
                          style: Theme.of(context).textTheme.headlineMedium
                              ?.copyWith(
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary,
                              ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _isEditing
                              ? l10n.addDriverEditSubtitle
                              : l10n.addDriverCreateAccountSubtitle,
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(
                                color: AppColors.textSecondary,
                                fontWeight: FontWeight.w500,
                                fontSize: 12,
                              ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              _DriverAvatarHero(
                imageUrl: _avatarPreviewUrl,
                imageBytes: _pickedAvatarBytes,
                isEditing: _isEditing,
                driverName: _isEditing ? widget.existingDriver!.name : null,
                onTap: _pickAvatar,
              ),
              const SizedBox(height: 18),
              Form(
                key: _formKey,
                child: Column(
                  children: [
                    if (!_isEditing) ...[
                      _FormSection(
                        title: l10n.addDriverAccountDetails,
                        icon: AppIcons.person_rounded,
                        iconColor: AppColors.brand,
                        children: [
                          TextFormField(
                            controller: _nameController,
                            textInputAction: TextInputAction.next,
                            decoration: brokerFieldDecoration(
                              labelText: AppLocalizations.of(context)!.addDriverFullName,
                              prefixIcon: AppIcons.person_rounded,
                            ),
                            validator: (value) {
                              if (value == null || value.trim().isEmpty) {
                                return l10n.addDriverErrName;
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _emailController,
                            keyboardType: TextInputType.emailAddress,
                            textInputAction: TextInputAction.next,
                            decoration: brokerFieldDecoration(
                              labelText: AppLocalizations.of(context)!.addDriverEmail,
                              prefixIcon: AppIcons.email_rounded,
                            ),
                            validator: (value) {
                              final email = value?.trim() ?? '';
                              if (email.isEmpty) {
                                return l10n.addDriverErrEmail;
                              }
                              if (!RegExp(
                                r'^[^\s@]+@[^\s@]+\.[^\s@]+$',
                              ).hasMatch(email)) {
                                return l10n.addDriverEmailHelper;
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _phoneController,
                            keyboardType: TextInputType.phone,
                            textInputAction: TextInputAction.next,
                            inputFormatters: [
                              FilteringTextInputFormatter.allow(
                                RegExp(r'[0-9+\s-]'),
                              ),
                            ],
                            decoration: brokerFieldDecoration(
                              labelText: AppLocalizations.of(context)!.addDriverMobileNumber,
                              prefixIcon: AppIcons.phone_rounded,
                            ),
                            validator: (value) {
                              final digits =
                                  value?.replaceAll(RegExp(r'\D'), '') ?? '';
                              if (digits.isEmpty) {
                                return l10n.addDriverErrMobile;
                              }
                              if (digits.length != 10) {
                                return l10n.addDriverMobileHelper;
                              }
                              return null;
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                    ] else ...[
                      _ReadonlyDriverCard(driver: driver!),
                      const SizedBox(height: 14),
                    ],
                    _FormSection(
                      title: AppLocalizations.of(context)!.addDriverLicenseDocuments,
                      icon: AppIcons.badge_rounded,
                      iconColor: AppColors.brandDark,
                      children: [
                        TextFormField(
                          controller: _licenseController,
                          textInputAction: TextInputAction.next,
                          decoration: brokerFieldDecoration(
                            labelText: AppLocalizations.of(context)!.addDriverLicenseNumber,
                            prefixIcon: AppIcons.badge_rounded,
                          ),
                          validator: (value) {
                            if (value == null || value.trim().isEmpty) {
                              return l10n.addDriverErrLicense;
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _aadhaarController,
                          textInputAction: TextInputAction.next,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(12),
                            _AadhaarSpacingFormatter(),
                          ],
                          decoration: brokerFieldDecoration(
                            labelText: AppLocalizations.of(context)!.addDriverAadhaarNumber,
                            prefixIcon: AppIcons.credit_card_rounded,
                          ),
                          validator: (value) {
                            final digits =
                                value?.replaceAll(' ', '').trim() ?? '';
                            if (digits.isEmpty) {
                              return null;
                            }
                            if (digits.length != 12) {
                              return AppLocalizations.of(context)!
                                  .addDriverAadhaarMustBe12Digits;
                            }
                            return null;
                          },
                        ),
                        if (_isEditing)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              AppLocalizations.of(context)!.addDriverLeaveBlankToKeepTheCurrentAadhaar,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: AppColors.textSecondary),
                            ),
                          ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _licenseExpiryController,
                          readOnly: true,
                          onTap: _pickLicenseExpiry,
                          decoration: brokerFieldDecoration(
                            labelText: AppLocalizations.of(context)!.addDriverLicenseExpiry,
                            prefixIcon: AppIcons.event_rounded,
                            hintText: AppLocalizations.of(context)!.addDriverYYYYMMDD,
                            suffixIcon: AppIcons.calendar_month_rounded,
                          ),
                          validator: (value) {
                            final text = value?.trim() ?? '';
                            if (text.isEmpty) {
                              return null;
                            }
                            final parsed = DateTime.tryParse(text);
                            if (parsed == null) {
                              return AppLocalizations.of(context)!
                                  .addDriverUseAValidDate;
                            }
                            final today = DateTime.now();
                            final dayStart = DateTime(
                              today.year,
                              today.month,
                              today.day,
                            );
                            if (parsed.isBefore(dayStart)) {
                              return AppLocalizations.of(context)!
                                  .addDriverLicenseExpiryCannotBeInThePast;
                            }
                            return null;
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    _FormSection(
                      title: AppLocalizations.of(context)!.addDriverVehicleAssignment,
                      icon: AppIcons.local_shipping_rounded,
                      iconColor: AppColors.brand,
                      children: [
                        if (trucks.isNotEmpty)
                          DropdownButtonFormField<String>(
                            initialValue: selectedTruckId,
                            isExpanded: true,
                            isDense: true,
                            itemHeight: 56,
                            dropdownColor: Colors.white,
                            menuMaxHeight: 320,
                            borderRadius: BorderRadius.circular(AppRadius.card),
                            icon: const Icon(
                              AppIcons.keyboard_arrow_down_rounded,
                              color: AppColors.textSecondary,
                            ),
                            decoration: brokerFieldDecoration(
                              labelText: AppLocalizations.of(context)!.addDriverAssignTruck,
                              prefixIcon: AppIcons.local_shipping_rounded,
                            ),
                            items: trucks
                                .map(
                                  (truck) => DropdownMenuItem<String>(
                                    value: truck.id,
                                    child: Text(
                                      '${truck.label} • ${truck.plateNumber}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                )
                                .toList(),
                            onChanged: (value) =>
                                setState(() => _selectedTruckId = value),
                            validator: (value) {
                              // Truck assignment is optional, like the web —
                              // a driver can be registered first, assigned later.
                              return null;
                            },
                          )
                        else
                          TextFormField(
                            controller: _truckIdController,
                            textInputAction: TextInputAction.next,
                            decoration: brokerFieldDecoration(
                              labelText: AppLocalizations.of(context)!.addDriverTruckID,
                              prefixIcon: AppIcons.local_shipping_rounded,
                              hintText: AppLocalizations.of(context)!.addDriverEnterTruckUUIDOptional,
                            ),
                            validator: (value) {
                              return null;
                            },
                          ),
                        if (_isEditing) ...[
                          const SizedBox(height: 12),
                          DropdownButtonFormField<String>(
                            initialValue:
                                _selectedStatus ??
                                _driverStatusToApiValue(driver!.status),
                            isExpanded: true,
                            isDense: true,
                            itemHeight: 56,
                            dropdownColor: Colors.white,
                            menuMaxHeight: 320,
                            borderRadius: BorderRadius.circular(AppRadius.card),
                            icon: const Icon(
                              AppIcons.keyboard_arrow_down_rounded,
                              color: AppColors.textSecondary,
                            ),
                            decoration: brokerFieldDecoration(
                              labelText: AppLocalizations.of(context)!.addDriverStatus,
                              prefixIcon: AppIcons.toggle_on_rounded,
                            ),
                            items: [
                              DropdownMenuItem<String>(
                                value: 'available',
                                child: Text(AppLocalizations.of(context)!.addDriverAvailable),
                              ),
                              DropdownMenuItem<String>(
                                value: 'on_trip',
                                child: Text(AppLocalizations.of(context)!.addDriverOnTrip),
                              ),
                              DropdownMenuItem<String>(
                                value: 'offline',
                                child: Text(AppLocalizations.of(context)!.addDriverOffline),
                              ),
                            ],
                            onChanged: (value) =>
                                setState(() => _selectedStatus = value),
                          ),
                        ],
                      ],
                    ),
                    if (trucksAsync.hasError) ...[
                      const SizedBox(height: 10),
                      Text(
                        AppLocalizations.of(context)!.addDriverTruckListCouldNotBeLoadedYou,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      height: 56,
                      child: ElevatedButton(
                        onPressed: _isSubmitting
                            ? null
                            : () => _submitDriver(trucks),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.brand,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(
                              AppRadius.button,
                            ),
                          ),
                        ),
                        child: _isSubmitting
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.4,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    Colors.white,
                                  ),
                                ),
                              )
                            : Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Icon(
                                    AppIcons.local_shipping_rounded,
                                    color: Colors.white,
                                    size: 23,
                                  ),
                                  const SizedBox(width: 12),
                                  Container(
                                    width: 1,
                                    height: 24,
                                    color: Colors.white.withValues(alpha: 0.55),
                                  ),
                                  const SizedBox(width: 12),
                                  Text(
                                    _isEditing ? l10n.addDriverUpdateAction : l10n.addDriverAddTitle,
                                    style: const TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DriverAvatarHero extends StatelessWidget {
  const _DriverAvatarHero({
    required this.imageUrl,
    required this.imageBytes,
    required this.isEditing,
    required this.driverName,
    required this.onTap,
  });

  final String? imageUrl;
  final Uint8List? imageBytes;
  final bool isEditing;
  final String? driverName;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.brand, AppColors.brandDark],
        ),
        borderRadius: BorderRadius.circular(AppRadius.card),
        boxShadow: [
          BoxShadow(
            color: AppColors.brand.withValues(alpha: 0.25),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              SskProfileAvatar(
                imageUrl: imageUrl,
                imageBytes: imageBytes,
                size: 84,
                borderColor: Colors.white,
                onTap: onTap,
              ),
              Positioned(
                right: -2,
                bottom: -2,
                child: Container(
                  padding: const EdgeInsets.all(7),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    AppIcons.camera_alt_outlined,
                    color: AppColors.brandDark,
                    size: 18,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isEditing && driverName != null
                      ? driverName!
                      : l10n.addDriverAddPhotoTitle,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  isEditing && driverName != null
                      ? l10n.addDriverTapToUpdateTheDriverPhoto
                      : l10n.addDriverTapTheCameraToAddADriverPhoto,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Colors.white.withValues(alpha: 0.85),
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 10),
                InkWell(
                  onTap: onTap,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          AppIcons.camera_alt_outlined,
                          color: Colors.white,
                          size: 15,
                        ),
                        SizedBox(width: 6),
                        Text(
                          AppLocalizations.of(context)!.addDriverChangePhoto,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FormSection extends StatelessWidget {
  const _FormSection({
    required this.title,
    required this.icon,
    required this.iconColor,
    required this.children,
  });

  final String title;
  final IconData icon;
  final Color iconColor;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: AppColors.brandFill,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: iconColor, size: 18),
              ),
              const SizedBox(width: 10),
              Text(
                title,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    );
  }
}

class _ReadonlyDriverCard extends StatelessWidget {
  const _ReadonlyDriverCard({required this.driver});

  final BrokerDriver driver;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: AppColors.brandFill,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  AppIcons.person_rounded,
                  color: AppColors.brand,
                  size: 18,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                l10n.addDriverAccountDetails,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            driver.name,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            driver.phone,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }
}

String _isoDate(DateTime date) {
  return date.toIso8601String().split('T').first;
}

class _AadhaarSpacingFormatter extends TextInputFormatter {
  const _AadhaarSpacingFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digits = newValue.text.replaceAll(' ', '');
    final buffer = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      buffer.write(digits[i]);
      if (i == 3 || i == 7) {
        buffer.write(' ');
      }
    }
    final text = buffer.toString().trimRight();
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}

String _driverStatusToApiValue(BrokerDriverStatus status) {
  switch (status) {
    case BrokerDriverStatus.onTrip:
      return 'on_trip';
    case BrokerDriverStatus.idle:
      return 'available';
    case BrokerDriverStatus.offline:
      return 'offline';
  }
}

BrokerVehicle? _truckById(List<BrokerVehicle> trucks, String id) {
  for (final truck in trucks) {
    if (truck.id == id) {
      return truck;
    }
  }
  return null;
}

String? _truckIdForDriver(List<BrokerVehicle> trucks, String assignedVehicle) {
  for (final truck in trucks) {
    if (truck.id == assignedVehicle || truck.plateNumber == assignedVehicle) {
      return truck.id;
    }
  }
  return null;
}

bool _isEmailTakenMessage(String message) {
  final normalized = message.toLowerCase();
  return normalized.contains('already exist') ||
      normalized.contains('already register') ||
      normalized.contains('duplicate');
}

String _extractTempPassword(Map<String, dynamic> response) {
  final candidates = <Object?>[
    response['tempPassword'],
    response['temp_password'],
  ];
  final data = response['data'];
  if (data is Map<String, dynamic>) {
    candidates.addAll([
      data['tempPassword'],
      data['temp_password'],
      data['password'],
    ]);
    final user = data['user'];
    if (user is Map<String, dynamic>) {
      candidates.addAll([user['tempPassword'], user['temp_password']]);
    }
  }
  for (final candidate in candidates) {
    final text = candidate?.toString().trim() ?? '';
    if (text.isNotEmpty && text.toLowerCase() != 'null') {
      return text;
    }
  }
  return '';
}

String _extractUserId(Map<String, dynamic> response) {
  final data = response['data'];
  if (data is Map<String, dynamic>) {
    final nestedUser = data['user'];
    if (nestedUser is Map<String, dynamic>) {
      final userId = nestedUser['id']?.toString().trim();
      if (userId != null && userId.isNotEmpty) {
        return userId;
      }
    }
    final nestedDriver = data['driver'];
    if (nestedDriver is Map<String, dynamic>) {
      final driverId = nestedDriver['id']?.toString().trim();
      if (driverId != null && driverId.isNotEmpty) {
        return driverId;
      }
    }

    for (final key in const ['id', 'user_id', 'userId', 'driver_id', 'driverId']) {
      final value = data[key]?.toString().trim();
      if (value != null && value.isNotEmpty) {
        return value;
      }
    }
  }

  final rootUser = response['user'];
  if (rootUser is Map<String, dynamic>) {
    final userId = rootUser['id']?.toString().trim();
    if (userId != null && userId.isNotEmpty) {
      return userId;
    }
  }
  final rootDriver = response['driver'];
  if (rootDriver is Map<String, dynamic>) {
    final driverId = rootDriver['id']?.toString().trim();
    if (driverId != null && driverId.isNotEmpty) {
      return driverId;
    }
  }
  for (final key in const ['user_id', 'userId', 'driver_id', 'driverId', 'id']) {
    final value = response[key]?.toString().trim();
    if (value != null && value.isNotEmpty) {
      return value;
    }
  }

  return '';
}