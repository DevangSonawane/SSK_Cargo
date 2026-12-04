import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:gadidost_core/theme/app_icons.dart';
import 'package:gadidost_core/theme/app_tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:dio/dio.dart';
import 'package:image_picker/image_picker.dart';
import 'package:go_router/go_router.dart';

import 'package:gadidost_core/network/api_client.dart';
import 'package:gadidost_core/providers/kyc_status_provider.dart';
import 'package:gadidost_core/widgets/digilocker_verification_card.dart';
import 'package:gadidost_core/features/auth/presentation/controllers/auth_controller.dart';
import 'package:gadidost_core/l10n/app_localizations.dart';
import 'package:gadidost_core/utils/user_facing_error.dart';

enum _KycStep { details, documents, review, submitted }

class BrokerKycRegistrationScreen extends ConsumerStatefulWidget {
  const BrokerKycRegistrationScreen({super.key});

  @override
  ConsumerState<BrokerKycRegistrationScreen> createState() =>
      _BrokerKycRegistrationScreenState();
}

class _BrokerKycRegistrationScreenState
    extends ConsumerState<BrokerKycRegistrationScreen> {
  final _confirmCheckboxController = ValueNotifier<bool>(false);
  final _picker = ImagePicker();

  final _panController = TextEditingController();
  final _aadhaarController = TextEditingController();
  final _gstController = TextEditingController();
  final _bankAccountController = TextEditingController();
  final _businessRegController = TextEditingController();

  Timer? _refreshTimer;

  _KycStep _step = _KycStep.details;
  bool _initialLoading = true;
  bool _saving = false;
  String? _errorMessage;
  String? _statusLabel;
  String? _rejectionReason;
  DateTime? _submittedAt;
  DateTime? _reviewedAt;
  String? _submissionId;
  bool _hasSubmission = false;
  String? _activeUserId;
  bool _sessionSyncQueued = false;
  // Live DigiLocker state, mirrored out of DigilockerVerificationCard (see
  // the driver screen for the full explanation): typed fallback numbers +
  // per-document statuses. Drives the finish payload and whether the photo
  // uploads (manual-review fallback only) are shown at all.
  Map<String, String> _digiValues = {};
  Map<String, String> _digiStatuses = {};

  /// "Aadhaar + PAN" or "GST" — the toggle side picked on the card. Either
  /// alone satisfies broker KYC (guide Pt2).
  KycPath _digiPath = KycPath.identity;

  /// Backend `isKycSatisfied` for a broker: (Aadhaar and PAN) or GST.
  bool get _digiAllVerified => isKycSatisfied('broker', _digiStatuses);

  /// Whether a document's photo upload (manual-review fallback) applies:
  /// only on the Aadhaar + PAN side, and only once it couldn't be verified.
  bool _uploadNeeded(String? docKey) =>
      docKey != null &&
      _digiPath == KycPath.identity &&
      digiNeedsFallback(_digiStatuses[docKey]);

  /// Web `needsFallback` (any): uploads stay hidden until a document
  /// actually needs the manual-review fallback.
  bool get _digiNeedsFallback =>
      digilockerRequiredDocs('broker').any(_uploadNeeded);

  /// Bank account + business registration are required on either path.
  bool get _businessDetailsFilled =>
      _bankAccountController.text.trim().isNotEmpty &&
      _businessRegController.text.trim().isNotEmpty;

  void _onDigiChanged(DigilockerVerificationSnapshot snapshot) {
    _digiValues = snapshot.values;
    _digiStatuses = snapshot.statuses;
    _digiPath = snapshot.path;
    // Mirror typed values into the inline controllers so the review step
    // shows what was actually entered in the card. Setting .text
    // programmatically doesn't re-fire onChanged — no loop.
    _setControllerText(_panController, snapshot.values['pan_number']);
    _setControllerText(_aadhaarController, snapshot.values['aadhaar_number']);
    _setControllerText(_gstController, snapshot.values['gst_number']);
    _setControllerText(
      _bankAccountController,
      snapshot.values['bank_account_number'],
    );
    _setControllerText(
      _businessRegController,
      snapshot.values['business_registration_number'],
    );
    if (mounted) setState(() {});
  }

  void _setControllerText(TextEditingController controller, String? value) {
    if (value == null) return;
    if (controller.text != value) {
      controller.text = value;
    }
  }

  final Map<String, _KycAttachment> _attachments = {
    for (final doc in _kycDocuments)
      doc.key: doc.uploadable
          ? const _KycAttachment()
          : const _KycAttachment(
              fileName: 'Included in details',
              sourceLabel: 'Form details',
            ),
  };

  @override
  void initState() {
    super.initState();
    _activeUserId = ref.read(authSessionProvider).valueOrNull?.user.id;
    _loadKycStatus();
    _refreshTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (_step == _KycStep.submitted) {
        _loadKycStatus(silent: true);
      }
    });
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _confirmCheckboxController.dispose();
    _panController.dispose();
    _aadhaarController.dispose();
    _gstController.dispose();
    _bankAccountController.dispose();
    _businessRegController.dispose();
    super.dispose();
  }

  static const _kycDocuments = <_KycDocument>[
    _KycDocument(
      key: 'pan_photo_url',
      title: 'PAN Card',
      requiredLabel: 'Required',
      formats: 'JPG, PNG, PDF',
      maxSize: 'Max 10 MB',
      uploadable: true,
    ),
    _KycDocument(
      key: 'aadhaar_photo_url',
      title: 'Aadhaar Card',
      requiredLabel: 'Required',
      formats: 'JPG, PNG, PDF',
      maxSize: 'Max 10 MB',
      uploadable: true,
    ),
  ];

  bool _isApprovedStatus(String status) {
    return status.contains('verified') ||
        status.contains('approved') ||
        status.contains('complete');
  }

  bool _isRejectedStatus(String status) {
    return status.contains('reject') || status.contains('declin');
  }

  String _formatDateTime(DateTime value) {
    final local = value.toLocal();
    return '${local.year.toString().padLeft(4, '0')}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')} ${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
  }

  void _prefillControllers(Map<String, String> documents) {
    _panController.text = documents['pan_number'] ?? _panController.text;
    _aadhaarController.text =
        documents['aadhaar_number'] ?? _aadhaarController.text;
    _gstController.text = documents['gst_number'] ?? _gstController.text;
    _bankAccountController.text =
        documents['bank_account_number'] ?? _bankAccountController.text;
    _businessRegController.text =
        documents['business_registration_number'] ??
        _businessRegController.text;
  }

  Map<String, dynamic> _documentsPayload() {
    final payload = <String, dynamic>{
      'pan_number': _panController.text.trim(),
      'aadhaar_number': _aadhaarController.text.replaceAll(' ', '').trim(),
      'gst_number': _gstController.text.trim(),
      'bank_account_number': _bankAccountController.text.trim(),
      'business_registration_number': _businessRegController.text.trim(),
    };

    // DigiLocker-card values win, and — web parity — only non-empty numbers
    // are sent: verified documents need no number at all.
    _digiValues.forEach((key, value) {
      final text = value.trim();
      if (text.isEmpty) {
        payload.remove(key);
      } else {
        payload[key] = key == 'aadhaar_number'
            ? text.replaceAll(' ', '')
            : text;
      }
    });
    payload.removeWhere(
      (key, value) => value is String && value.trim().isEmpty,
    );

    // Send only the chosen path's identity numbers: a broker on the GST tab
    // never populates pan/aadhaar (and gets no photos), and vice versa.
    if (_digiPath == KycPath.gst) {
      payload.remove('pan_number');
      payload.remove('aadhaar_number');
      return payload;
    }
    payload.remove('gst_number');

    final panAttachment = _attachments['pan_photo_url'];
    final aadhaarAttachment = _attachments['aadhaar_photo_url'];
    if (panAttachment?.url != null && panAttachment!.url!.isNotEmpty) {
      payload['pan_photo_url'] = panAttachment.url;
    }
    if (aadhaarAttachment?.url != null && aadhaarAttachment!.url!.isNotEmpty) {
      payload['aadhaar_photo_url'] = aadhaarAttachment.url;
    }

    return payload;
  }

  Map<String, String> _documentsFromMap(Map<String, dynamic>? input) {
    if (input == null) {
      return const {};
    }
    return input.map(
      (key, value) => MapEntry(key.toString(), value?.toString() ?? ''),
    );
  }

  void _applyUploadedDocumentsFromSubmission(Map<String, String> documents) {
    final l10n = AppLocalizations.of(context)!;
    final panUrl = documents['pan_photo_url'];
    if (panUrl != null && panUrl.isNotEmpty) {
      _attachments['pan_photo_url'] = _KycAttachment(
        fileName: l10n.driverKycPanCard,
        sourceLabel: l10n.brokerKycSubmittedUrl,
        url: panUrl,
      );
    }

    final aadhaarUrl = documents['aadhaar_photo_url'];
    if (aadhaarUrl != null && aadhaarUrl.isNotEmpty) {
      _attachments['aadhaar_photo_url'] = _KycAttachment(
        fileName: l10n.driverKycAadhaarCard,
        sourceLabel: l10n.brokerKycSubmittedUrl,
        url: aadhaarUrl,
      );
    }
  }

  void _resetAttachments() {
    for (final doc in _kycDocuments) {
      _attachments[doc.key] = doc.uploadable
          ? const _KycAttachment()
          : const _KycAttachment(
              fileName: 'Included in details',
              sourceLabel: 'Form details',
            );
    }
  }

  void _resetForSessionChange() {
    _confirmCheckboxController.value = false;
    _step = _KycStep.details;
    _initialLoading = true;
    _saving = false;
    _errorMessage = null;
    _statusLabel = null;
    _rejectionReason = null;
    _submittedAt = null;
    _reviewedAt = null;
    _submissionId = null;
    _hasSubmission = false;
    _digiValues = {};
    _digiStatuses = {};
    _digiPath = KycPath.identity;
    _resetAttachments();
    _panController.clear();
    _aadhaarController.clear();
    _gstController.clear();
    _bankAccountController.clear();
    _businessRegController.clear();
  }

  void _syncSession(String? userId) {
    _sessionSyncQueued = false;
    _activeUserId = userId;
    if (!mounted) return;

    setState(() {
      _resetForSessionChange();
    });

    if (userId == null) {
      if (!mounted) return;
      setState(() {
        _initialLoading = false;
      });
      return;
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _loadKycStatus();
    });
  }

  Future<void> _loadKycStatus({bool silent = false}) async {
    final session = ref.read(authSessionProvider).valueOrNull;
    if (session == null) {
      if (mounted) {
        setState(() {
          _initialLoading = false;
          _errorMessage = AppLocalizations.of(
            context,
          )!.brokerKycNoActiveSessionFound;
        });
      }
      return;
    }

    try {
      final apiClient = ref.read(apiClientProvider);
      final response = await apiClient.getKycStatusForUser(
        accessToken: session.tokens.accessToken,
        userId: session.user.id,
      );

      final data = (response['data'] as Map<String, dynamic>?) ?? const {};
      final submission = data['submission'] as Map<String, dynamic>?;
      final documents = _documentsFromMap(
        submission?['documents'] as Map<String, dynamic>?,
      );
      final hasSubmission = submission != null && submission.isNotEmpty;
      final status = data['kyc_status']?.toString();

      if (mounted) {
        setState(() {
          _hasSubmission = hasSubmission;
          _statusLabel = status;
          _submissionId = submission?['id']?.toString();
          _rejectionReason = submission?['rejection_reason']?.toString();
          _submittedAt = DateTime.tryParse(
            submission?['submitted_at']?.toString() ?? '',
          );
          _reviewedAt = DateTime.tryParse(
            submission?['reviewed_at']?.toString() ?? '',
          );
          _resetAttachments();

          if (hasSubmission && documents.isNotEmpty) {
            _prefillControllers(documents);
          }
          _applyUploadedDocumentsFromSubmission(documents);

          // Prefill already-verified rows so the card shows them instead of
          // asking again (web prefill effect). First load only.
          if (_digiStatuses.isEmpty) {
            _digiStatuses = parseVerificationStatuses(
              submission?['verification_results'] as Map<String, dynamic>?,
              kycTrackedDocs('broker'),
            );
          }

          if (!_hasSubmission) {
            _step = _KycStep.details;
          } else if (status != null && _isRejectedStatus(status)) {
            _step = _KycStep.details;
          } else {
            _step = _KycStep.submitted;
          }

          _errorMessage = null;
          _initialLoading = false;
        });
      }
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _initialLoading = false;
        if (!silent) {
          _errorMessage = error is ApiException
              ? userFacingError(error)
              : userFacingError(error);
        }
      });
    }
  }

  /// DigiLocker verified every required document: submit right away — no
  /// review step, no confirm checkbox — so `kyc_status` flips to verified
  /// without the user walking through the rest of the wizard. Only for a
  /// first submission or a resubmission after rejection.
  void _onDigilockerDone(bool allVerified) {
    // The submit also needs bank account + business registration; without
    // them it would 422, so leave it to the normal Continue flow.
    if (!allVerified || !_businessDetailsFilled || _saving || !mounted) {
      return;
    }
    final status = (_statusLabel ?? '').trim().toLowerCase();
    final canSubmit = !_hasSubmission || _isRejectedStatus(status);
    if (!canSubmit) return;
    _submitKyc(skipConfirm: true);
  }

  Future<void> _submitKyc({bool skipConfirm = false}) async {
    if (!skipConfirm && !(_confirmCheckboxController.value)) {
      setState(() {
        _step = _KycStep.review;
        _errorMessage = AppLocalizations.of(
          context,
        )!.brokerKycPleaseConfirmAllInformationIsAccurate;
      });
      return;
    }

    final session = ref.read(authSessionProvider).valueOrNull;
    if (session == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(context)!.brokerKycPleaseSignInAgainToSubmitKYC,
          ),
          backgroundColor: AppColors.dangerIcon,
        ),
      );
      return;
    }

    setState(() {
      _saving = true;
      _errorMessage = null;
    });

    try {
      final response = await ref
          .read(apiClientProvider)
          .submitBrokerKyc(
            accessToken: session.tokens.accessToken,
            documents: _documentsPayload(),
          );
      final data = (response['data'] as Map<String, dynamic>?) ?? const {};
      _hasSubmission = true;
      _submittedAt = DateTime.now();
      _statusLabel = data['kyc_status']?.toString() ?? 'submitted';
      _rejectionReason = null;
      _step = _KycStep.submitted;
      ref.invalidate(kycStatusProvider);
      await _loadKycStatus(silent: true);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _statusLabel == 'verified'
                  ? AppLocalizations.of(context)!.brokerKycYouAreVerified
                  : AppLocalizations.of(context)!.brokerKycSubmittedForReview,
            ),
            backgroundColor: AppColors.brand,
          ),
        );
      }
    } on ApiException catch (error) {
      if (!mounted) return;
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
        setState(() => _saving = false);
      }
    }
  }

  Future<void> _pickDocument(_KycDocument document, ImageSource source) async {
    try {
      final picked = await _picker.pickImage(
        source: source,
        imageQuality: 85,
        maxWidth: 1600,
        maxHeight: 1600,
      );
      if (picked == null) {
        return;
      }

      if (!document.uploadable) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppLocalizations.of(
                context,
              )!.brokerKycIsProvidedInTheDetailsSection(
                _brokerKycDocumentTitle(
                  AppLocalizations.of(context)!,
                  document,
                ),
              ),
            ),
            backgroundColor: AppColors.brand,
          ),
        );
        return;
      }

      final session = ref.read(authSessionProvider).valueOrNull;
      if (session == null) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppLocalizations.of(
                context,
              )!.brokerKycPleaseSignInAgainToUploadDocuments,
            ),
            backgroundColor: AppColors.dangerIcon,
          ),
        );
        return;
      }

      final dio = ref.read(dioProvider);
      final filename = picked.path.split(RegExp(r'[\\/]+')).last;
      final response = await dio.post<Map<String, dynamic>>(
        '/api/kyc/documents/upload',
        data: FormData.fromMap({
          'file': MultipartFile.fromFileSync(picked.path, filename: filename),
          'document_key': document.key,
        }),
        options: Options(
          headers: {'Authorization': 'Bearer ${session.tokens.accessToken}'},
        ),
      );
      final data =
          (response.data?['data'] as Map<String, dynamic>?) ?? const {};
      final uploadedDocument =
          (data['document'] as Map<String, dynamic>?) ?? const {};
      final uploadedName = uploadedDocument['filename']?.toString();
      final uploadedUrl = uploadedDocument['url']?.toString();
      if (!mounted) return;
      setState(() {
        _attachments[document.key] = _KycAttachment(
          fileName: uploadedName != null && uploadedName.isNotEmpty
              ? uploadedName
              : picked.name,
          sourceLabel: source == ImageSource.camera
              ? AppLocalizations.of(context)!.driverKycCamera
              : AppLocalizations.of(context)!.driverKycGallery,
          path: picked.path,
          url: uploadedUrl,
        );
      });
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(context)!.brokerKycUnableToPickDocumentRightNow,
          ),
          backgroundColor: AppColors.dangerIcon,
        ),
      );
    }
  }

  void _showUploadOptions(_KycDocument document) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: AppColors.line),
              ),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      _brokerKycDocumentTitle(
                        AppLocalizations.of(context)!,
                        document,
                      ),
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      AppLocalizations.of(
                        context,
                      )!.brokerKycChooseHowYouWantToUploadThis,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 16),
                    _SheetAction(
                      icon: AppIcons.photo_camera_rounded,
                      label: AppLocalizations.of(context)!.brokerKycCamera,
                      onTap: () {
                        Navigator.of(context).pop();
                        _pickDocument(document, ImageSource.camera);
                      },
                    ),
                    const SizedBox(height: 10),
                    _SheetAction(
                      icon: AppIcons.photo_library_rounded,
                      label: AppLocalizations.of(context)!.brokerKycGallery,
                      onTap: () {
                        Navigator.of(context).pop();
                        _pickDocument(document, ImageSource.gallery);
                      },
                    ),
                    const SizedBox(height: 10),
                    _SheetAction(
                      icon: AppIcons.close_rounded,
                      label: AppLocalizations.of(context)!.brokerKycCancel,
                      onTap: () => Navigator.of(context).pop(),
                      muted: true,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  void _showAttachmentPreview(String key) {
    final attachment = _attachments[key];
    if (attachment == null || !attachment.isUploaded) return;

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: AppColors.line),
              ),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          AppIcons.document_scanner_rounded,
                          color: AppColors.brand,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            AppLocalizations.of(
                              context,
                            )!.brokerKycDocumentPreview,
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.textPrimary,
                                ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.canvas,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: AppColors.line),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 56,
                            height: 56,
                            decoration: BoxDecoration(
                              color: AppColors.brandFill,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: const Icon(
                              AppIcons.insert_drive_file_rounded,
                              color: AppColors.brand,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  attachment.fileName ??
                                      AppLocalizations.of(
                                        context,
                                      )!.driverKycUploadedFile,
                                  style: Theme.of(context).textTheme.titleMedium
                                      ?.copyWith(
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.textPrimary,
                                      ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  attachment.sourceLabel ??
                                      AppLocalizations.of(
                                        context,
                                      )!.driverKycUpload,
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: AppColors.textSecondary,
                                      ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    FilledButton(
                      onPressed: () => Navigator.of(context).pop(),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.brand,
                        foregroundColor: Colors.white,
                        minimumSize: const Size.fromHeight(52),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: Text(
                        AppLocalizations.of(context)!.brokerKycClose,
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  void _goBack() {
    if (_step == _KycStep.documents) {
      setState(() => _step = _KycStep.details);
      return;
    }
    if (_step == _KycStep.review) {
      setState(() => _step = _KycStep.documents);
      return;
    }
    if (_step == _KycStep.submitted) {
      context.pop();
      return;
    }
    context.pop();
  }

  Widget _buildStepper() {
    final l10n = AppLocalizations.of(context)!;
    final stepLabels = <String>[
      l10n.driverKycStepDetails,
      l10n.driverKycStepDocuments,
      l10n.driverKycStepReview,
      l10n.driverKycStepSubmit,
    ];
    final activeIndex = switch (_step) {
      _KycStep.details => 0,
      _KycStep.documents => 1,
      _KycStep.review => 2,
      _KycStep.submitted => 3,
    };

    return LayoutBuilder(
      builder: (context, constraints) {
        final stepWidth = constraints.maxWidth / stepLabels.length;
        final lineInset = stepWidth / 2;

        return SizedBox(
          height: 66,
          child: Stack(
            children: [
              Positioned(
                left: lineInset,
                right: lineInset,
                top: 18,
                child: Row(
                  children: [
                    for (var i = 0; i < stepLabels.length - 1; i++) ...[
                      Expanded(
                        child: Container(
                          height: 2,
                          color: activeIndex > i
                              ? AppColors.brand
                              : AppColors.line,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Row(
                children: [
                  for (var i = 0; i < stepLabels.length; i++) ...[
                    Expanded(
                      child: _StepperItem(
                        label: stepLabels[i],
                        index: i,
                        activeIndex: activeIndex,
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDetailsStep(BuildContext context) {
    // Verification step (KYC guide Pt2): the card's "Aadhaar + PAN" / "GST"
    // toggle — DigiLocker, Aadhaar OTP and PAN on one side, GSTIN on the
    // other. Bank account + business registration live inside the card.
    final session = ref.watch(authSessionProvider).valueOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          AppLocalizations.of(
            context,
          )!.brokerKycCompleteYourKYCToVerifyYourBrokerage,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: AppColors.textSecondary,
            fontSize: 12,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 12),
        DigilockerVerificationCard(
          role: 'broker',
          accessToken: session?.tokens.accessToken ?? '',
          userName: session?.user.name ?? '',
          initialValues: {
            'pan_number': _panController.text,
            'aadhaar_number': _aadhaarController.text,
            'gst_number': _gstController.text,
            'bank_account_number': _bankAccountController.text,
            'business_registration_number': _businessRegController.text,
          },
          initialStatuses: _digiStatuses,
          onChanged: _onDigiChanged,
          onDigilockerDone: _onDigilockerDone,
        ),
        if (_rejectionReason != null) ...[
          const SizedBox(height: 14),
          _WarningCard(message: _rejectionReason!),
        ],
        if (_errorMessage != null) ...[
          const SizedBox(height: 14),
          _WarningCard(message: _errorMessage!),
        ],
      ],
    );
  }

  Widget _buildDocumentsStep(BuildContext context) {
    // Document photos are only useful for the manual-review fallback — the
    // normal DigiLocker path needs none. When everything verified, this step
    // is just a confirmation to continue through.
    if (!_digiNeedsFallback) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SectionHeader(
            title: AppLocalizations.of(context)!.brokerKycUploadDocuments,
            subtitle: AppLocalizations.of(
              context,
            )!.brokerKycAllYourDocumentsAreVerifiedThroughDigiLocker,
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.brandTint,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.brandBorder),
            ),
            child: Row(
              children: [
                Icon(
                  AppIcons.verified_rounded,
                  color: AppColors.successText,
                  size: 22,
                ),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _digiPath == KycPath.gst
                        ? 'No document photos are needed when verifying with GST. Continue to review.'
                        : AppLocalizations.of(
                            context,
                          )!.brokerKycAadhaarAndPANVerifiedContinueToReview,
                    style: TextStyle(
                      color: AppColors.successText,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (_errorMessage != null) ...[
            const SizedBox(height: 14),
            _WarningCard(message: _errorMessage!),
          ],
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SectionHeader(
          title: AppLocalizations.of(context)!.brokerKycUploadDocuments,
          subtitle: AppLocalizations.of(
            context,
          )!.brokerKycThesePhotosSupportManualReviewForThe,
        ),
        const SizedBox(height: 12),
        Builder(
          builder: (context) {
            // Web parity: only the documents DigiLocker couldn't confirm
            // show a photo card — verified ones never show "Not uploaded".
            final fallbackDocs = _kycDocuments
                .where((doc) {
                  return _uploadNeeded(digiDocKeyForUploadKey(doc.key));
                })
                .toList(growable: false);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < fallbackDocs.length; i++) ...[
                  _KycUploadCard(
                    document: fallbackDocs[i],
                    attachment:
                        _attachments[fallbackDocs[i].key] ??
                        const _KycAttachment(),
                    onUpload: () => _showUploadOptions(fallbackDocs[i]),
                    onCamera: () =>
                        _pickDocument(fallbackDocs[i], ImageSource.camera),
                    onGallery: () =>
                        _pickDocument(fallbackDocs[i], ImageSource.gallery),
                    onView: () => _showAttachmentPreview(fallbackDocs[i].key),
                    onReplace: () => _showUploadOptions(fallbackDocs[i]),
                  ),
                  if (i != fallbackDocs.length - 1) const SizedBox(height: 9),
                ],
              ],
            );
          },
        ),
        if (_errorMessage != null) ...[
          const SizedBox(height: 14),
          _WarningCard(message: _errorMessage!),
        ],
      ],
    );
  }

  Widget _buildReviewStep(BuildContext context) {
    // Same filter as the uploads step: review lists only documents that
    // went through the manual-review fallback.
    final uploadedItems = _kycDocuments
        .where((doc) {
          return _uploadNeeded(digiDocKeyForUploadKey(doc.key));
        })
        .map((doc) => MapEntry(doc, _attachments[doc.key] ?? _KycAttachment()))
        .toList(growable: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SectionHeader(
          title: AppLocalizations.of(context)!.brokerKycReviewYourInformation,
          subtitle: AppLocalizations.of(
            context,
          )!.brokerKycPleaseVerifyEverythingBeforeSubmitting,
        ),
        const SizedBox(height: 12),
        _CardSection(
          title: AppLocalizations.of(context)!.brokerKycBusinessInformation,
          child: Column(
            children: [
              if (_digiPath == KycPath.identity) ...[
                _ReviewFieldRow(
                  label: AppLocalizations.of(context)!.brokerKycPANNumber,
                  value: _panController.text.trim().isEmpty
                      ? AppLocalizations.of(context)!.brokerKycNotProvided
                      : _panController.text.trim(),
                  onEdit: () => setState(() => _step = _KycStep.details),
                ),
                _ReviewFieldRow(
                  label: AppLocalizations.of(context)!.brokerKycAadhaarNumber,
                  value: _aadhaarController.text.trim().isEmpty
                      ? AppLocalizations.of(context)!.brokerKycNotProvided
                      : _aadhaarController.text.trim(),
                  onEdit: () => setState(() => _step = _KycStep.details),
                ),
              ] else
                _ReviewFieldRow(
                  label: AppLocalizations.of(context)!.brokerKycGSTNumber,
                  value: _gstController.text.trim().isEmpty
                      ? AppLocalizations.of(context)!.brokerKycNotProvided
                      : _gstController.text.trim(),
                  onEdit: () => setState(() => _step = _KycStep.details),
                ),
              _ReviewFieldRow(
                label: AppLocalizations.of(context)!.brokerKycBankAccountNumber,
                value: _bankAccountController.text.trim().isEmpty
                    ? AppLocalizations.of(context)!.brokerKycNotProvided
                    : _bankAccountController.text.trim(),
                onEdit: () => setState(() => _step = _KycStep.details),
              ),
              _ReviewFieldRow(
                label: AppLocalizations.of(
                  context,
                )!.brokerKycBusinessRegistrationNumber,
                value: _businessRegController.text.trim().isEmpty
                    ? AppLocalizations.of(context)!.brokerKycNotProvided
                    : _businessRegController.text.trim(),
                onEdit: () => setState(() => _step = _KycStep.details),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        if (uploadedItems.isNotEmpty) ...[
          _CardSection(
            title: AppLocalizations.of(context)!.brokerKycUploadedDocuments,
            child: Column(
              children: [
                for (var i = 0; i < uploadedItems.length; i++) ...[
                  _ReviewDocumentRow(
                    document: uploadedItems[i].key,
                    title: uploadedItems[i].key.title,
                    attachment: uploadedItems[i].value,
                    onView: () =>
                        _showAttachmentPreview(uploadedItems[i].key.key),
                    onReplace: () => _showUploadOptions(uploadedItems[i].key),
                  ),
                  if (i != uploadedItems.length - 1) const SizedBox(height: 8),
                ],
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
        _WarningCard(
          message: AppLocalizations.of(
            context,
          )!.brokerKycVerifyCarefullyWarning,
        ),
        const SizedBox(height: 8),
        ValueListenableBuilder<bool>(
          valueListenable: _confirmCheckboxController,
          builder: (context, checked, _) {
            return CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: checked,
              activeColor: AppColors.brand,
              onChanged: (value) {
                _confirmCheckboxController.value = value ?? false;
                setState(() {});
              },
              title: Text(
                AppLocalizations.of(
                  context,
                )!.brokerKycIConfirmThatAllTheInformationProvided,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildSubmittedStep(BuildContext context) {
    final isApproved =
        _statusLabel != null && _isApprovedStatus(_statusLabel!.toLowerCase());
    final title = isApproved
        ? AppLocalizations.of(context)!.brokerKycCompleteTitle
        : AppLocalizations.of(context)!.brokerKycSubmittedTitle;
    final badgeLabel = isApproved
        ? AppLocalizations.of(context)!.brokerKycVerifiedBadge
        : AppLocalizations.of(context)!.brokerKycSubmittedBadge;
    final description = isApproved
        ? AppLocalizations.of(context)!.brokerKycVerifiedDesc
        : AppLocalizations.of(context)!.brokerKycSubmittedDesc;
    final currentStatus = isApproved
        ? AppLocalizations.of(context)!.brokerKycVerifiedStatus
        : AppLocalizations.of(context)!.brokerKycPendingReviewStatus;
    final statusColor = isApproved ? AppColors.brand : AppColors.brand;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(16, 22, 16, 22),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: AppColors.textPrimary.withValues(alpha: 0.08),
                blurRadius: 22,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            children: [
              Container(
                width: 112,
                height: 112,
                decoration: BoxDecoration(
                  color: isApproved ? AppColors.brandFill : AppColors.brandFill,
                  shape: BoxShape.circle,
                ),
                child: Container(
                  margin: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: isApproved ? AppColors.brand : AppColors.brand,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    isApproved
                        ? AppIcons.check_rounded
                        : AppIcons.hourglass_top_rounded,
                    size: 38,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: isApproved ? AppColors.brand : AppColors.brand,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  badgeLabel,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.1,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                title,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  color: AppColors.textPrimary,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                description,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: AppColors.textSecondary,
                  fontSize: 12,
                  height: 1.42,
                ),
              ),
            ],
          ),
        ),
        if (!isApproved) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: AppColors.textPrimary.withValues(alpha: 0.08),
                  blurRadius: 22,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    _KycIconBadge(
                      icon: AppIcons.assignment_outlined,
                      color: AppColors.brand,
                      background: AppColors.brandFill,
                    ),
                    const SizedBox(width: 10),
                    Text(
                      AppLocalizations.of(
                        context,
                      )!.brokerKycVerificationDetails,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: AppColors.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _verificationInfoRow(
                  icon: AppIcons.verified_rounded,
                  iconColor: AppColors.brand,
                  iconBackground: AppColors.brandFill,
                  label: AppLocalizations.of(context)!.brokerKycCurrentStatus,
                  value: currentStatus,
                  valueColor: statusColor,
                  valueBadge: isApproved,
                ),
                _verificationInfoRow(
                  icon: AppIcons.calendar_month_outlined,
                  iconColor: AppColors.brand,
                  iconBackground: AppColors.brandFill,
                  label: AppLocalizations.of(context)!.brokerKycSubmittedDate,
                  value: _submittedAt != null
                      ? _formatDateTime(_submittedAt!)
                      : AppLocalizations.of(context)!.brokerKycNotAvailable,
                ),
                _verificationInfoRow(
                  icon: AppIcons.badge_outlined,
                  iconColor: AppColors.textSecondary,
                  iconBackground: AppColors.fillSubtle,
                  label: AppLocalizations.of(context)!.brokerKycSubmissionID,
                  value:
                      _submissionId ??
                      AppLocalizations.of(context)!.brokerKycNotAvailable,
                ),
                if (_reviewedAt != null)
                  _verificationInfoRow(
                    icon: AppIcons.schedule_outlined,
                    iconColor: AppColors.warningText,
                    iconBackground: AppColors.warningFill,
                    label: AppLocalizations.of(context)!.brokerKycReviewedAt,
                    value: _formatDateTime(_reviewedAt!),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (isApproved) const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: isApproved ? _showAllDocuments : null,
          icon: const Icon(AppIcons.insert_drive_file_outlined, size: 20),
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.brand,
            disabledBackgroundColor: AppColors.line,
            foregroundColor: Colors.white,
            minimumSize: const Size.fromHeight(48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          label: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                AppLocalizations.of(context)!.brokerKycViewMyDocuments,
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
              ),
              SizedBox(width: 10),
              Icon(AppIcons.arrow_forward_rounded, size: 18),
            ],
          ),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: _goBack,
          icon: const Icon(AppIcons.arrow_back_rounded, size: 19),
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.brand,
            minimumSize: const Size.fromHeight(48),
            side: const BorderSide(color: AppColors.brand, width: 1.5),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          label: Text(
            AppLocalizations.of(context)!.brokerKycGoBack,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
          ),
        ),
        const SizedBox(height: 10),
      ],
    );
  }

  Widget _verificationInfoRow({
    required IconData icon,
    required Color iconColor,
    required Color iconBackground,
    required String label,
    required String value,
    Color? valueColor,
    bool valueBadge = false,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.line)),
      ),
      child: Row(
        children: [
          _KycIconBadge(
            icon: icon,
            color: iconColor,
            background: iconBackground,
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 4,
            child: Text(
              label,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Flexible(
            flex: 5,
            child: valueBadge
                ? Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.brandFill,
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          value,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: valueColor ?? AppColors.brand,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Icon(
                          AppIcons.check_rounded,
                          color: valueColor ?? AppColors.brand,
                          size: 17,
                        ),
                      ],
                    ),
                  )
                : Text(
                    value,
                    textAlign: TextAlign.right,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: valueColor ?? AppColors.textPrimary,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  void _showAllDocuments() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: AppColors.line),
              ),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          AppIcons.folder_copy_rounded,
                          color: AppColors.brand,
                        ),
                        const SizedBox(width: 10),
                        Text(
                          AppLocalizations.of(context)!.brokerKycMyDocuments,
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(
                                fontWeight: FontWeight.w800,
                                color: AppColors.textPrimary,
                              ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    for (var i = 0; i < _kycDocuments.length; i++) ...[
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppColors.canvas,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppColors.line),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              AppIcons.insert_drive_file_rounded,
                              color: AppColors.brand,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _brokerKycDocumentTitle(
                                      AppLocalizations.of(context)!,
                                      _kycDocuments[i],
                                    ),
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.textPrimary,
                                        ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    _attachments[_kycDocuments[i].key]
                                            ?.fileName ??
                                        AppLocalizations.of(
                                          context,
                                        )!.driverKycUploadedFile,
                                    style: Theme.of(context).textTheme.bodySmall
                                        ?.copyWith(
                                          color: AppColors.textSecondary,
                                        ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (i != _kycDocuments.length - 1)
                        const SizedBox(height: 10),
                    ],
                    const SizedBox(height: 14),
                    FilledButton(
                      onPressed: () => Navigator.of(context).pop(),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.brand,
                        foregroundColor: Colors.white,
                        minimumSize: const Size.fromHeight(52),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: Text(
                        AppLocalizations.of(context)!.brokerKycClose,
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _bottomBar(BuildContext context) {
    if (_step == _KycStep.submitted) {
      return const SizedBox.shrink();
    }

    final label = (_step == _KycStep.review || _digiAllVerified)
        ? (_digiAllVerified
              ? AppLocalizations.of(context)!.brokerKycFinish
              : AppLocalizations.of(context)!.brokerKycSubmitKyc)
        : AppLocalizations.of(context)!.brokerKycContinue;
    final action = _digiAllVerified && _step != _KycStep.review
        // The chosen path is already verified: nothing to upload or review —
        // submit directly (bank + business registration still required).
        ? () {
            if (!_businessDetailsFilled) {
              setState(() {
                _step = _KycStep.details;
                _errorMessage =
                    'Enter your bank account and business registration numbers to submit.';
              });
              return;
            }
            _submitKyc(skipConfirm: true);
          }
        : _step == _KycStep.details
        ? () {
            setState(() {
              _errorMessage = null;
              _step = _KycStep.documents;
            });
          }
        : _step == _KycStep.documents
        ? () {
            setState(() {
              _errorMessage = null;
              _step = _KycStep.review;
            });
          }
        : _submitKyc;

    return SafeArea(
      top: false,
      child: Container(
        clipBehavior: Clip.antiAlias,
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: AppColors.line)),
          borderRadius: BorderRadius.only(
            topLeft: Radius.circular(22),
            topRight: Radius.circular(22),
          ),
        ),
        child: SizedBox(
          height: 48,
          child: FilledButton(
            onPressed: _saving ? null : action,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.brand,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
            ),
            child: _saving
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                    ),
                  )
                : Text(
                    label,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
          ),
        ),
      ),
    );
  }

  Widget _stepBody(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      child: switch (_step) {
        _KycStep.details => _buildDetailsStep(context),
        _KycStep.documents => _buildDocumentsStep(context),
        _KycStep.review => _buildReviewStep(context),
        _KycStep.submitted => _buildSubmittedStep(context),
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final currentUserId = ref.watch(
      authSessionProvider.select((value) => value.valueOrNull?.user.id),
    );
    if (currentUserId != _activeUserId && !_sessionSyncQueued) {
      _sessionSyncQueued = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _syncSession(currentUserId);
      });
    }
    final body = _stepBody(context);

    return Scaffold(
      backgroundColor: AppColors.canvas,
      body: _initialLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(
                16,
                0,
                16,
                _step == _KycStep.submitted ? 20 : 84,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _KycPageHeader(),
                  const SizedBox(height: 10),
                  _buildStepper(),
                  const SizedBox(height: 12),
                  body,
                ],
              ),
            ),
      bottomNavigationBar: _bottomBar(context),
    );
  }
}

class _KycPageHeader extends StatelessWidget {
  _KycPageHeader();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        4,
        MediaQuery.of(context).padding.top + 12,
        4,
        8,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.brokerKycKYCRegistration,
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 20,
              fontWeight: FontWeight.w700,
            ),
          ),
          SizedBox(height: 2),
          Text(
            l10n.brokerKycVerifyYourBrokerAccount,
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _KycIconBadge extends StatelessWidget {
  const _KycIconBadge({
    required this.icon,
    required this.color,
    required this.background,
  });

  final IconData icon;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      width: 58,
      height: 58,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Icon(icon, color: color, size: 26),
    );
  }
}

class _KycDocument {
  const _KycDocument({
    required this.key,
    required this.title,
    required this.requiredLabel,
    required this.formats,
    required this.maxSize,
    required this.uploadable,
  });

  final String key;
  final String title;
  final String requiredLabel;
  final String formats;
  final String maxSize;
  final bool uploadable;
}

/// Localized document title, keyed off the stable [document.key] (an API
/// field name — never localized). Mirrors the driver KYC screen helper.
String _brokerKycDocumentTitle(AppLocalizations l10n, _KycDocument document) {
  return switch (document.key) {
    'pan_photo_url' => l10n.driverKycPanCard,
    'aadhaar_photo_url' => l10n.driverKycAadhaarCard,
    _ => document.title,
  };
}

class _KycAttachment {
  const _KycAttachment({this.fileName, this.sourceLabel, this.path, this.url});

  final String? fileName;
  final String? sourceLabel;
  final String? path;
  final String? url;

  bool get isUploaded => fileName != null;
}

class _StepperItem extends StatelessWidget {
  const _StepperItem({
    required this.label,
    required this.index,
    required this.activeIndex,
  });

  final String label;
  final int index;
  final int activeIndex;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isCompleted = index < activeIndex;
    final isActive = index == activeIndex;
    final textMuted = AppColors.textSecondary;
    final muted = AppColors.line;

    Widget circle;
    if (isCompleted) {
      circle = Container(
        width: 34,
        height: 34,
        decoration: const BoxDecoration(
          color: AppColors.brand,
          shape: BoxShape.circle,
        ),
        child: const Icon(
          AppIcons.check_rounded,
          size: 18,
          color: Colors.white,
        ),
      );
    } else if (isActive) {
      circle = Container(
        width: 34,
        height: 34,
        decoration: const BoxDecoration(
          color: AppColors.brand,
          shape: BoxShape.circle,
        ),
        child: Center(
          child: Text(
            '${index + 1}',
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: 13,
            ),
          ),
        ),
      );
    } else {
      circle = Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
          border: Border.all(color: muted),
        ),
        child: Center(
          child: Text(
            '${index + 1}',
            style: const TextStyle(
              color: AppColors.textTertiary,
              fontWeight: FontWeight.w700,
              fontSize: 13,
            ),
          ),
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Center(child: circle),
        const SizedBox(height: 6),
        SizedBox(
          width: double.infinity,
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 10,
              height: 1.0,
              fontWeight: FontWeight.w600,
              color: isCompleted || isActive
                  ? AppColors.textPrimary
                  : textMuted,
            ),
          ),
        ),
      ],
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
            fontSize: 25,
            fontWeight: FontWeight.w800,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          subtitle,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: AppColors.textSecondary,
            height: 1.4,
          ),
        ),
      ],
    );
  }
}

class _CardSection extends StatelessWidget {
  const _CardSection({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.line),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
              fontSize: 12,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }
}

class _WarningCard extends StatelessWidget {
  const _WarningCard({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.warningFill,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.warningBorder),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            AppIcons.info_outline_rounded,
            color: AppColors.warningText,
            size: 18,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: AppColors.warningText,
                fontWeight: FontWeight.w600,
                fontSize: 12,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _KycUploadCard extends StatelessWidget {
  const _KycUploadCard({
    required this.document,
    required this.attachment,
    required this.onUpload,
    required this.onCamera,
    required this.onGallery,
    required this.onView,
    required this.onReplace,
  });

  final _KycDocument document;
  final _KycAttachment attachment;
  final VoidCallback onUpload;
  final VoidCallback onCamera;
  final VoidCallback onGallery;
  final VoidCallback onView;
  final VoidCallback onReplace;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final uploaded = document.uploadable ? attachment.isUploaded : true;
    final borderColor = uploaded ? AppColors.brandBorder : AppColors.line;
    final backgroundColor = uploaded ? AppColors.brandFill : Colors.white;
    final titleColor = uploaded ? AppColors.brandInk : AppColors.textPrimary;
    final badgeLabel = document.uploadable
        ? (uploaded ? l10n.driverKycUploaded : l10n.driverKycRequired)
        : l10n.brokerKycInDetails;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 12,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: uploaded ? AppColors.brandFill : AppColors.brandFill,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  uploaded
                      ? AppIcons.check_circle_rounded
                      : AppIcons.description_rounded,
                  color: uploaded ? AppColors.brand : AppColors.brand,
                  size: 16,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            _brokerKycDocumentTitle(l10n, document),
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 10,
                                  color: titleColor,
                                ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        _TinyTag(label: badgeLabel, uploaded: uploaded),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      l10n.brokerKycSupportedFormats(document.formats),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.textSecondary,
                        fontSize: 9,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      l10n.driverKycMaxSize10Mb,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.textSecondary,
                        fontSize: 9,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              _MiniIconButton(
                icon: AppIcons.cloud_upload_rounded,
                onPressed: document.uploadable
                    ? onUpload
                    : () => _showDetailInfo(context),
              ),
              const SizedBox(width: 6),
              _MiniIconButton(
                icon: AppIcons.photo_camera_rounded,
                onPressed: document.uploadable
                    ? onCamera
                    : () => _showDetailInfo(context),
              ),
              const SizedBox(width: 6),
              _MiniIconButton(
                icon: AppIcons.photo_library_rounded,
                onPressed: document.uploadable
                    ? onGallery
                    : () => _showDetailInfo(context),
              ),
              if (uploaded) ...[
                const SizedBox(width: 8),
                _MiniIconButton(
                  icon: AppIcons.visibility_rounded,
                  onPressed: onView,
                  filled: true,
                ),
                const SizedBox(width: 6),
                _MiniIconButton(
                  icon: AppIcons.swap_horiz_rounded,
                  onPressed: document.uploadable
                      ? onReplace
                      : () => _showDetailInfo(context),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  void _showDetailInfo(BuildContext context) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          AppLocalizations.of(context)!.brokerKycThisItemIsCoveredInTheDetails,
        ),
        backgroundColor: AppColors.brand,
      ),
    );
  }
}

class _MiniIconButton extends StatelessWidget {
  const _MiniIconButton({
    required this.icon,
    required this.onPressed,
    this.filled = false,
  });

  final IconData icon;
  final VoidCallback onPressed;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final background = filled ? AppColors.brand : Colors.white;
    final iconColor = filled ? Colors.white : AppColors.textSecondary;
    final borderColor = filled ? AppColors.brand : AppColors.line;

    return SizedBox(
      width: 30,
      height: 30,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          padding: EdgeInsets.zero,
          backgroundColor: background,
          foregroundColor: iconColor,
          side: BorderSide(color: borderColor),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
        ),
        child: Icon(icon, size: 14, color: iconColor),
      ),
    );
  }
}

class _TinyTag extends StatelessWidget {
  const _TinyTag({required this.label, required this.uploaded});

  final String label;
  final bool uploaded;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
      decoration: BoxDecoration(
        color: uploaded ? AppColors.brandFill : AppColors.fillSubtle,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: uploaded ? AppColors.brandInk : AppColors.textSecondary,
          fontSize: 9,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _ReviewFieldRow extends StatelessWidget {
  const _ReviewFieldRow({
    required this.label,
    required this.value,
    required this.onEdit,
  });

  final String label;
  final String value;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.line),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: onEdit,
            icon: const Icon(AppIcons.edit_rounded),
            color: AppColors.brand,
          ),
        ],
      ),
    );
  }
}

class _ReviewDocumentRow extends StatelessWidget {
  const _ReviewDocumentRow({
    required this.document,
    required this.title,
    required this.attachment,
    required this.onView,
    required this.onReplace,
  });

  final _KycDocument document;
  final String title;
  final _KycAttachment attachment;
  final VoidCallback onView;
  final VoidCallback onReplace;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final uploaded = document.uploadable ? attachment.isUploaded : true;
    final hasPreview =
        attachment.path != null && File(attachment.path!).existsSync();
    final subtitle = document.uploadable
        ? (uploaded ? l10n.driverKycUploaded : l10n.driverKycWaitingForUpload)
        : l10n.brokerKycIncludedInDetails;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.line),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Container(
              width: 38,
              height: 38,
              color: uploaded ? AppColors.brandFill : AppColors.brandFill,
              child: hasPreview
                  ? Image.file(File(attachment.path!), fit: BoxFit.cover)
                  : Icon(
                      uploaded
                          ? AppIcons.check_rounded
                          : AppIcons.insert_drive_file_rounded,
                      color: uploaded ? AppColors.brand : AppColors.brand,
                      size: 18,
                    ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: uploaded
                        ? AppColors.brandInk
                        : AppColors.textSecondary,
                    fontSize: 10,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          _MiniIconButton(
            icon: AppIcons.visibility_rounded,
            onPressed: onView,
            filled: true,
          ),
          const SizedBox(width: 8),
          _MiniIconButton(
            icon: AppIcons.swap_horiz_rounded,
            onPressed: onReplace,
          ),
        ],
      ),
    );
  }
}

class _SheetAction extends StatelessWidget {
  const _SheetAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.muted = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: muted ? AppColors.fillSubtle : AppColors.canvas,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.line),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              color: muted ? AppColors.textSecondary : AppColors.brand,
            ),
            const SizedBox(width: 12),
            Text(
              label,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
