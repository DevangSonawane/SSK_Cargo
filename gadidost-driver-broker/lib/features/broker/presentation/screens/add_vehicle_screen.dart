import 'package:flutter/material.dart';
import 'package:gadidost_core/theme/app_icons.dart';
import 'package:gadidost_core/theme/app_tokens.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:gadidost_core/network/api_client.dart';
import 'package:gadidost_core/features/auth/presentation/controllers/auth_controller.dart';
import 'package:gadidost_core/features/booking/widgets/client_flow_widgets.dart';
import 'package:gadidost_core/features/fleet/broker_flow_widgets.dart';
import 'package:gadidost_core/l10n/app_localizations.dart';
import 'package:gadidost_core/utils/user_facing_error.dart';

class AddVehicleScreen extends ConsumerStatefulWidget {
  const AddVehicleScreen({super.key, this.existingTruck});

  final BrokerVehicle? existingTruck;

  @override
  ConsumerState<AddVehicleScreen> createState() => _AddVehicleScreenState();
}

class _AddVehicleScreenState extends ConsumerState<AddVehicleScreen> {
  final _formKey = GlobalKey<FormState>();
  final _registrationController = TextEditingController();
  final _capacityController = TextEditingController();
  final _makeController = TextEditingController();
  final _yearController = TextEditingController();
  final _insuranceExpiryController = TextEditingController();
  BrokerDriver? _selectedDriver;
  int _selectedVehicleIndex = 1;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    final truck = widget.existingTruck;
    if (truck != null) {
      _registrationController.text = truck.plateNumber;
      _capacityController.text = truck.capacity;
      _makeController.text = truck.make;
      _yearController.text = truck.year;
      _insuranceExpiryController.text = truck.insuranceExpiry;
      _selectedVehicleIndex = _vehicleIndexForLabel(truck.label);
    }
  }

  @override
  void dispose() {
    _registrationController.dispose();
    _capacityController.dispose();
    _makeController.dispose();
    _yearController.dispose();
    _insuranceExpiryController.dispose();
    super.dispose();
  }

  Future<void> _submitTruck() async {
    if (_submitting) {
      return;
    }

    final session = ref.read(authSessionProvider).valueOrNull;
    if (session == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context)!.addVehiclePleaseSignInAgainToAddA)),
      );
      return;
    }

    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    final selectedVehicle = vehicleOptions[_selectedVehicleIndex];
    final driver = _selectedDriver;
    if (driver == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(AppLocalizations.of(context)!.addVehiclePleaseAssignADriver)));
      return;
    }

    final year = int.tryParse(_yearController.text.trim());
    if (year == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context)!.addVehiclePleaseEnterAValidYear)),
      );
      return;
    }

    setState(() {
      _submitting = true;
    });

    try {
      final truckPayload = {
        'driver_id': driver.id,
        'type': selectedVehicle.label,
        'category': _truckCategoryForVehicle(selectedVehicle.label),
        'capacity': _capacityController.text.trim(),
        'make': _makeController.text.trim(),
        'year': year,
        'insurance_expiry': _insuranceExpiryController.text.trim(),
      };

      if (widget.existingTruck == null) {
        await ref
            .read(apiClientProvider)
            .createTruck(
              accessToken: session.tokens.accessToken,
              truck: {
                'registration': _registrationController.text.trim(),
                ...truckPayload,
              },
            );
      } else {
        await ref
            .read(apiClientProvider)
            .updateTruck(
              accessToken: session.tokens.accessToken,
              id: widget.existingTruck!.id,
              truck: truckPayload,
            );
      }

      if (!mounted) {
        return;
      }
      ref.invalidate(brokerTrucksProvider((status: null, page: 1, limit: 50)));

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            widget.existingTruck == null
                ? AppLocalizations.of(context)!.addVehicleTruckAddedSuccessfully
                : AppLocalizations.of(context)!.addVehicleTruckUpdatedSuccessfully,
          ),
        ),
      );
      Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(userFacingError(error)),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _submitting = false;
        });
      }
    }
  }

  Future<void> _pickInsuranceExpiry() async {
    final now = DateTime.now();
    final parsed = DateTime.tryParse(_insuranceExpiryController.text.trim());
    final initialDate = parsed ?? now;
    final firstDate = DateTime(now.year, 1, 1);
    final lastDate = DateTime(now.year + 20, 12, 31);

    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate.isBefore(firstDate)
          ? firstDate
          : (initialDate.isAfter(lastDate) ? lastDate : initialDate),
      firstDate: firstDate,
      lastDate: lastDate,
      helpText: AppLocalizations.of(context)!.addVehicleInsuranceExpiryHelp,
    );

    if (picked == null || !mounted) return;

    setState(() {
      _insuranceExpiryController.text = picked
          .toIso8601String()
          .split('T')
          .first;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final driversAsync = ref.watch(
      brokerDriversApiProvider((status: null, page: 1, limit: 50)),
    );
    final drivers = driversAsync.valueOrNull ?? const <BrokerDriver>[];
    final isEditing = widget.existingTruck != null;
    if (_selectedDriver == null &&
        widget.existingTruck != null &&
        drivers.isNotEmpty) {
      final resolved = _driverForName(
        drivers,
        widget.existingTruck!.assignedDriverName,
      );
      if (resolved != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _selectedDriver == null) {
            setState(() => _selectedDriver = resolved);
          }
        });
      }
    }

    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(AppIcons.arrow_back_rounded),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(
          isEditing
              ? l10n.addVehicleEditTruckTitle
              : l10n.addVehicleAddTruckTitle,
        ),
        backgroundColor: Colors.white,
        foregroundColor: AppColors.textPrimary,
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        children: [
          Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isEditing
                      ? l10n.addVehicleEditTruckSubtitle
                      : l10n.addVehicleAddTruckSubtitle,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 18),
                GridView.builder(
                  itemCount: vehicleOptions.length,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 1.05,
                  ),
                  itemBuilder: (context, index) {
                    final vehicle = vehicleOptions[index];
                    return VehicleSelectionTile(
                      vehicle: vehicle,
                      selected: _selectedVehicleIndex == index,
                      onTap: () => setState(() {
                        _selectedVehicleIndex = index;
                        if (!isEditing &&
                            _capacityController.text.trim().isEmpty) {
                          _capacityController.text = vehicle.capacity;
                        }
                      }),
                    );
                  },
                ),
                const SizedBox(height: 20),
                TextFormField(
                  controller: _registrationController,
                  textInputAction: TextInputAction.next,
                  decoration: _fieldDecoration(
                    labelText: AppLocalizations.of(context)!.addVehicleRegistration,
                    prefixIcon: AppIcons.confirmation_number_rounded,
                  ),
                  enabled: !isEditing,
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return l10n.addVehicleErrRegistration;
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _capacityController,
                  textInputAction: TextInputAction.next,
                  decoration: _fieldDecoration(
                    labelText: AppLocalizations.of(context)!.addVehicleCapacity,
                    prefixIcon: AppIcons.scale_rounded,
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return l10n.addVehicleErrCapacity;
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<BrokerDriver>(
                  initialValue: _selectedDriver,
                  isExpanded: true,
                  isDense: true,
                  itemHeight: 56,
                  dropdownColor: Colors.white,
                  menuMaxHeight: 320,
                  borderRadius: BorderRadius.circular(12),
                  icon: const Icon(
                    AppIcons.keyboard_arrow_down_rounded,
                    color: AppColors.textSecondary,
                  ),
                  selectedItemBuilder: (context) {
                    return drivers
                        .map(
                          (driver) => Align(
                            alignment: Alignment.centerLeft,
                            child: Row(
                              children: [
                                _DriverAvatar(
                                  initials: _driverInitials(driver.name),
                                  compact: true,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    driver.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                        .toList();
                  },
                  decoration: _fieldDecoration(
                    labelText: AppLocalizations.of(context)!.addVehicleAssignDriver,
                    prefixIcon: AppIcons.person_rounded,
                  ),
                  items: drivers
                      .map(
                        (driver) => DropdownMenuItem<BrokerDriver>(
                          value: driver,
                          child: _DriverDropdownMenuItem(driver: driver),
                        ),
                      )
                      .toList(),
                  onChanged: (value) => setState(() => _selectedDriver = value),
                  validator: (value) {
                    if (value == null) {
                      return l10n.addVehicleErrSelectDriver;
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _makeController,
                  textInputAction: TextInputAction.next,
                  decoration: _fieldDecoration(
                    labelText: AppLocalizations.of(context)!.addVehicleMake,
                    prefixIcon: AppIcons.precision_manufacturing_rounded,
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return l10n.addVehicleErrMake;
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _yearController,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  textInputAction: TextInputAction.next,
                  decoration: _fieldDecoration(
                    labelText: AppLocalizations.of(context)!.addVehicleYear,
                    prefixIcon: AppIcons.event_rounded,
                  ),
                  validator: (value) {
                    final parsed = int.tryParse(value?.trim() ?? '');
                    if (parsed == null || parsed < 1900) {
                      return l10n.addVehicleErrYear;
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _insuranceExpiryController,
                  readOnly: true,
                  textInputAction: TextInputAction.done,
                  onTap: _pickInsuranceExpiry,
                  decoration: _fieldDecoration(
                    labelText: AppLocalizations.of(context)!.addVehicleInsuranceExpiry,
                    hintText: AppLocalizations.of(context)!.addVehiclePickADate,
                    prefixIcon: AppIcons.event_available_rounded,
                    suffixIcon: AppIcons.calendar_month_rounded,
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return l10n.addVehicleErrInsuranceExpiry;
                    }
                    if (DateTime.tryParse(value.trim()) == null) {
                      return l10n.addVehicleUseYyyyMmdd;
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 24),
                SizedBox(
                  height: 56,
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _submitting ? null : _submitTruck,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.brand,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadius.button),
                      ),
                    ),
                    child: _submitting
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text(
                            AppLocalizations.of(context)!.addVehicleSaveTruck,
                            style: TextStyle(fontWeight: FontWeight.w700),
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

int _vehicleIndexForLabel(String label) {
  final lower = label.toLowerCase();
  for (var i = 0; i < vehicleOptions.length; i++) {
    final option = vehicleOptions[i];
    if (option.label.toLowerCase() == lower) {
      return i;
    }
  }
  if (lower.contains('small')) return 0;
  if (lower.contains('medium')) return 1;
  if (lower.contains('big')) return 2;
  return 3;
}

BrokerDriver? _driverForName(List<BrokerDriver> drivers, String name) {
  for (final driver in drivers) {
    if (driver.name == name) {
      return driver;
    }
  }
  return null;
}

InputDecoration _fieldDecoration({
  required String labelText,
  required IconData prefixIcon,
  String? hintText,
  IconData? suffixIcon,
}) {
  return InputDecoration(
    labelText: labelText,
    hintText: hintText,
    filled: true,
    fillColor: Colors.white,
    prefixIcon: Icon(prefixIcon, color: AppColors.textSecondary),
    suffixIcon: suffixIcon == null
        ? null
        : Icon(suffixIcon, color: AppColors.textSecondary),
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.field),
      borderSide: const BorderSide(color: AppColors.line),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.field),
      borderSide: const BorderSide(color: AppColors.line),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.field),
      borderSide: const BorderSide(color: AppColors.brand, width: 1.4),
    ),
  );
}

String _truckCategoryForVehicle(String label) {
  final text = label.toLowerCase();
  if (text.contains('small')) return 'small';
  if (text.contains('medium')) return 'medium';
  if (text.contains('big')) return 'large';
  return 'part';
}

String _driverInitials(String name) {
  final parts = name
      .trim()
      .split(RegExp(r'\s+'))
      .where((part) => part.isNotEmpty)
      .toList();
  if (parts.isEmpty) return '?';
  if (parts.length == 1) {
    final first = parts.first;
    return first.substring(0, first.length.clamp(1, 2)).toUpperCase();
  }
  return '${parts.first.substring(0, 1)}${parts.last.substring(0, 1)}'
      .toUpperCase();
}

class _DriverDropdownMenuItem extends StatelessWidget {
  const _DriverDropdownMenuItem({required this.driver});

  final BrokerDriver driver;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Row(
      children: [
        _DriverAvatar(initials: _driverInitials(driver.name), compact: false),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            driver.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                      color: AppColors.textPrimary,
                                    ),
          ),
        ),
      ],
    );
  }
}

class _DriverAvatar extends StatelessWidget {
  const _DriverAvatar({required this.initials, required this.compact});

  final String initials;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      width: compact ? 34 : 38,
      height: compact ? 34 : 38,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.brand, AppColors.brandBright],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(compact ? 12 : 14),
      ),
      alignment: Alignment.center,
      child: Text(
        initials,
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.2,
          fontSize: 12,
        ),
      ),
    );
  }
}