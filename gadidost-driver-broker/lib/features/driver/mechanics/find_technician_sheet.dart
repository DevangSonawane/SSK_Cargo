import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:gadidost_core/theme/app_icons.dart';
import 'package:gadidost_core/theme/app_tokens.dart';
import 'package:gadidost_core/theme/app_type.dart';
import 'package:gadidost_driver_broker/features/driver/mechanics/mechanic_models.dart';
import 'package:gadidost_driver_broker/features/driver/mechanics/mechanic_search_panel.dart';

/// "Find Technician" — opened from the Under Maintenance row on the active
/// trip. Tab 1 searches nearby workshops (roadside assistance, 25 km) without
/// leaving the trip; tab 2 is a quick-dial for a technician the driver
/// already knows and never calls the backend.
Future<void> showFindTechnicianSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const _FindTechnicianSheet(),
  );
}

class _FindTechnicianSheet extends StatelessWidget {
  const _FindTechnicianSheet();

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.of(context).size.height;
    return Container(
      height: height * 0.88,
      decoration: const BoxDecoration(
        color: AppColors.canvas,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: DefaultTabController(
        length: 2,
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.line,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 8, 0),
              child: Row(
                children: [
                  const Icon(
                    AppIcons.build_rounded,
                    color: AppColors.warningText,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Find Technician',
                      style: AppType.screenTitle(context),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(AppIcons.close_rounded),
                  ),
                ],
              ),
            ),
            const TabBar(
              labelColor: AppColors.brand,
              unselectedLabelColor: AppColors.textSecondary,
              indicatorColor: AppColors.brand,
              tabs: [
                Tab(text: 'Search Nearby'),
                Tab(text: 'Enter Manually'),
              ],
            ),
            const Expanded(
              child: TabBarView(
                children: [
                  MechanicSearchPanel(
                    initialCategory: MechanicCategory.roadsideAssistance,
                    initialRadiusKm: 25,
                    padding: EdgeInsets.fromLTRB(16, 14, 16, 32),
                  ),
                  _ManualTechnicianTab(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ManualTechnicianTab extends StatefulWidget {
  const _ManualTechnicianTab();

  @override
  State<_ManualTechnicianTab> createState() => _ManualTechnicianTabState();
}

class _ManualTechnicianTabState extends State<_ManualTechnicianTab> {
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _phoneController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  bool get _phoneValid =>
      RegExp(r'^\d{10}$').hasMatch(_phoneController.text.trim());

  Future<void> _call() async {
    final ok = await launchUrl(
      Uri(scheme: 'tel', path: _phoneController.text.trim()),
      mode: LaunchMode.externalApplication,
    );
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open the phone app.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = _nameController.text.trim();
    return ListView(
      padding: EdgeInsets.fromLTRB(
        16,
        18,
        16,
        24 + MediaQuery.of(context).viewInsets.bottom,
      ),
      children: [
        Text(
          'Already know a technician? Enter their details to call them '
          'directly.',
          style: AppType.body(context),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _nameController,
          textCapitalization: TextCapitalization.words,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            labelText: 'Technician name',
            prefixIcon: Icon(AppIcons.person_outline_rounded),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _phoneController,
          keyboardType: TextInputType.phone,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(10),
          ],
          decoration: InputDecoration(
            labelText: 'Phone number',
            hintText: '10-digit mobile number',
            prefixIcon: const Icon(AppIcons.call_rounded),
            errorText:
                _phoneController.text.isNotEmpty &&
                    _phoneController.text.length == 10 &&
                    !_phoneValid
                ? 'Enter a valid 10-digit number'
                : null,
          ),
        ),
        const SizedBox(height: 18),
        FilledButton.icon(
          onPressed: _phoneValid ? _call : null,
          icon: const Icon(AppIcons.call_rounded, size: 18),
          label: Text(name.isEmpty ? 'Call technician' : 'Call $name'),
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.brand,
            minimumSize: const Size.fromHeight(AppSpace.buttonHeight),
          ),
        ),
      ],
    );
  }
}
