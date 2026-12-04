import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:gadidost_core/theme/app_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import 'package:gadidost_core/theme/app_tokens.dart';
import 'package:gadidost_core/network/api_client.dart';
import 'package:gadidost_core/features/auth/presentation/controllers/auth_controller.dart';
import 'package:gadidost_core/providers/driver_tracking_state_provider.dart';
import 'package:gadidost_core/l10n/app_localizations.dart';
import 'package:gadidost_driver_broker/features/driver/data/driver_trip_handoff_utils.dart';
import 'package:gadidost_core/utils/user_facing_error.dart';

class DriverDeliveryPhotoUploadScreen extends ConsumerStatefulWidget {
  const DriverDeliveryPhotoUploadScreen({
    super.key,
    required this.tripId,
    this.requiresPayment = true,
  });

  final String tripId;
  final bool requiresPayment;

  @override
  ConsumerState<DriverDeliveryPhotoUploadScreen> createState() =>
      _DriverDeliveryPhotoUploadScreenState();
}

class _DriverDeliveryPhotoUploadScreenState
    extends ConsumerState<DriverDeliveryPhotoUploadScreen> {
  static const int _minMedia = 2;
  static const int _maxMedia = 6;

  final _picker = ImagePicker();
  final List<_CapturedMedia> _media = [];
  bool _uploading = false;
  bool _loadingTrip = true;
  bool _resumingFromRemoteState = false;
  String? _tripPaymentStatus;
  List<dynamic> _remotePodMedia = const [];
  String _podStatus = '';
  String _podRejectionReason = '';
  int _podMinRequired = _minMedia;

  int get _effectiveRemoteCount =>
      _podStatus == 'rejected' ? 0 : _remotePodMedia.length;
  int get _remoteMediaCount => _remotePodMedia.length;
  int get _effectiveMin =>
      _podMinRequired >= _minMedia ? _podMinRequired : _minMedia;
  int get _totalMediaCount => _effectiveRemoteCount + _media.length;

  bool get _isRejected => _podStatus == 'rejected';
  bool get _isPendingVerification => _podStatus == 'pending_verification';

  void _goToWaiting() {
    if (!mounted) return;
    context.go('/driver/pod-waiting/${widget.tripId}');
  }

  String _readTripString(Map<String, dynamic> json, List<String> keys) {
    for (final key in keys) {
      final value = json[key]?.toString().trim();
      if (value != null && value.isNotEmpty && value.toLowerCase() != 'null') {
        return value;
      }
    }
    return '';
  }

  void _setTripSession({required String tripId, String? paymentStatus}) {
    final resolvedTripId = tripId.trim();
    if (resolvedTripId.isEmpty) {
      return;
    }

    final currentSession = ref.read(driverTripSessionProvider);
    ref.read(driverActiveTripIdProvider.notifier).state = resolvedTripId;
    ref.read(driverTripSessionProvider.notifier).state = DriverTripSession(
      tripId: resolvedTripId,
      bookingId: currentSession?.bookingId,
      bookingNumber: currentSession?.bookingNumber,
      status: currentSession?.status,
      paymentStatus: paymentStatus?.trim().isNotEmpty == true
          ? paymentStatus!.trim()
          : currentSession?.paymentStatus,
      updatedAt: DateTime.now(),
    );
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _setTripSession(tripId: widget.tripId);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_loadRemoteTripState());
    });
  }

  Future<void> _loadRemoteTripState({bool allowNavigate = true}) async {
    final session = ref.read(authSessionProvider).valueOrNull;
    if (session == null) {
      if (!mounted) return;
      setState(() => _loadingTrip = false);
      return;
    }

    try {
      final response = await ref
          .read(apiClientProvider)
          .getTrip(
            accessToken: session.tokens.accessToken,
            tripId: widget.tripId,
          );
      final trip = extractTripFromResponse(response) ?? response;
      final paymentStatus = trip['paymentStatus']
          ?.toString()
          .trim()
          .toLowerCase();
      final podMedia = trip['podMedia'];
      final podPhotos = trip['podPhotos'];
      final podStatus = _readTripString(trip, const [
        'podStatus',
        'pod_status',
      ]).toLowerCase();
      final podRejectionReason = _readTripString(trip, const [
        'podRejectionReason',
        'pod_rejection_reason',
        'podRejectReason',
      ]);
      final podMinRequired =
          int.tryParse(
            trip['podMinRequired']?.toString() ??
                trip['pod_min_required']?.toString() ??
                '',
          ) ??
          _minMedia;

      if (!mounted) return;
      setState(() {
        _tripPaymentStatus = paymentStatus;
        _remotePodMedia = podMedia is List
            ? podMedia
            : podPhotos is List
            ? podPhotos
            : const [];
        _podStatus = podStatus;
        _podRejectionReason = podRejectionReason;
        _podMinRequired = podMinRequired >= _minMedia
            ? podMinRequired
            : _minMedia;
        _loadingTrip = false;
      });
      _setTripSession(tripId: widget.tripId, paymentStatus: paymentStatus);

      // Auto-advance only on the initial load — never from the post-upload
      // refresh below, which decides the next screen itself. (Double `go`
      // calls raced and left a stale payment screen behind.)
      if (!allowNavigate) return;
      // A rejected batch doesn't count toward the minimum — stay on this
      // screen so the driver uploads a fresh batch (mirrors web).
      if (_isRejected) return;
      // Already under client review — wait there instead of re-uploading.
      if (_isPendingVerification) {
        _goToWaiting();
        return;
      }
      if (_remoteMediaCount >= _minMedia && !_resumingFromRemoteState) {
        _resumingFromRemoteState = true;
        if (!mounted) return;
        if (!const {'pending', 'partial'}.contains(paymentStatus)) {
          _goToWaiting();
        } else {
          context.go('/driver/payment/${widget.tripId}');
        }
      }
    } on ApiException {
      if (!mounted) return;
      setState(() => _loadingTrip = false);
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingTrip = false);
    }
  }

  Future<void> _pickImage(ImageSource source) async {
    if (_totalMediaCount >= _maxMedia) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!.photoUploadMaxItems),
        ),
      );
      return;
    }

    try {
      final picked = await _picker.pickImage(
        source: source,
        imageQuality: 85,
        maxWidth: 1600,
        maxHeight: 1600,
      );
      if (picked == null) return;

      final bytes = await picked.readAsBytes();
      if (!mounted) return;

      setState(() {
        _media.add(
          _CapturedMedia(
            bytes: bytes,
            fileName: picked.name,
            type: _PodMediaType.image,
          ),
        );
      });
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(context)!.photoUploadImagePickerError(userFacingError(error)),
          ),
          backgroundColor: AppColors.dangerIcon,
        ),
      );
    }
  }

  Future<void> _pickVideo() async {
    if (_totalMediaCount >= _maxMedia) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!.photoUploadMaxItems),
        ),
      );
      return;
    }

    try {
      final picked = await _picker.pickVideo(
        source: ImageSource.camera,
        maxDuration: const Duration(minutes: 2),
      );
      if (picked == null) return;

      final bytes = await picked.readAsBytes();
      if (!mounted) return;

      setState(() {
        _media.add(
          _CapturedMedia(
            bytes: bytes,
            fileName: picked.name,
            type: _PodMediaType.video,
          ),
        );
      });
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(context)!.photoUploadVideoCameraError(userFacingError(error)),
          ),
          backgroundColor: AppColors.dangerIcon,
        ),
      );
    }
  }

  Future<void> _submitPhotos() async {
    if (_totalMediaCount < _effectiveMin) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(
              context,
            )!.photoUploadAddMore('${_effectiveMin - _totalMediaCount}'),
          ),
          backgroundColor: AppColors.dangerIcon,
        ),
      );
      return;
    }
    final session = ref.read(authSessionProvider).valueOrNull;
    if (session == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!.photoUploadSignInUpload),
        ),
      );
      return;
    }
    if (_media.isEmpty) {
      if (_tripPaymentStatus == 'paid') {
        try {
          await ref
              .read(apiClientProvider)
              .completeTrip(
                accessToken: session.tokens.accessToken,
                tripId: widget.tripId,
              );
          if (!mounted) return;
          context.go('/driver/thank-you/${widget.tripId}');
        } on ApiException catch (error) {
          if (!mounted) return;
          if (_isVerificationError(userFacingError(error))) {
            _goToWaiting();
            return;
          }
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(userFacingError(error)),
              backgroundColor: AppColors.dangerIcon,
            ),
          );
        }
      } else {
        context.go('/driver/payment/${widget.tripId}');
      }
      return;
    }

    setState(() => _uploading = true);

    try {
      final files = _media
          .map(
            (item) =>
                MultipartFile.fromBytes(item.bytes, filename: item.fileName),
          )
          .toList(growable: false);

      await ref
          .read(apiClientProvider)
          .uploadTripPod(
            accessToken: session.tokens.accessToken,
            tripId: widget.tripId,
            files: files,
          );

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${_media.length} proof-of-delivery item(s) uploaded successfully.',
          ),
          backgroundColor: AppColors.brand,
        ),
      );

      await _loadRemoteTripState(allowNavigate: false);
      if (!mounted) return;

      // Freshly uploaded POD lands in `pending_verification` — the client
      // must approve before the trip can close (mirrors web). Payment still
      // comes first when money is due; otherwise wait for review.
      if (_isPendingVerification) {
        if (_tripPaymentStatus == 'paid') {
          _goToWaiting();
        } else {
          context.go('/driver/payment/${widget.tripId}');
        }
        return;
      }
      if (_isRejected) return;

      if (_tripPaymentStatus == 'paid') {
        try {
          await ref
              .read(apiClientProvider)
              .completeTrip(
                accessToken: session.tokens.accessToken,
                tripId: widget.tripId,
              );
          if (!mounted) return;
          context.go('/driver/thank-you/${widget.tripId}');
        } on ApiException catch (error) {
          if (!mounted) return;
          if (_isVerificationError(userFacingError(error))) {
            _goToWaiting();
            return;
          }
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(userFacingError(error)),
              backgroundColor: AppColors.dangerIcon,
            ),
          );
        }
      } else {
        context.go('/driver/payment/${widget.tripId}');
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
        setState(() => _uploading = false);
      }
    }
  }

  bool _isVerificationError(String message) {
    final normalized = message.toLowerCase();
    return normalized.contains('verif') ||
        normalized.contains('approv') ||
        normalized.contains('pending_verification') ||
        normalized.contains('rejected');
  }

  @override
  Widget build(BuildContext context) {
    final canSubmit = _totalMediaCount >= _effectiveMin && !_uploading;
    final progress = _totalMediaCount / _maxMedia;

    return Scaffold(
      backgroundColor: AppColors.canvas,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            Row(
              children: [
                InkWell(
                  onTap: () => context.pop(),
                  borderRadius: BorderRadius.circular(999),
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(999),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.06),
                          blurRadius: 10,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: const Icon(
                      AppIcons.arrow_back_rounded,
                      size: 20,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Delivery proof',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Capture proof of the delivered item',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [AppColors.brandDark, AppColors.brand],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.brand.withValues(alpha: 0.28),
                    blurRadius: 22,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: const Icon(
                          AppIcons.verified_rounded,
                          color: Colors.white,
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Proof of delivery',
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w900,
                                  ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              widget.tripId,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: Colors.white.withValues(alpha: 0.85),
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                          ],
                        ),
                      ),
                      Column(
                        children: [
                          Text(
                            '$_totalMediaCount',
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w900,
                                ),
                          ),
                          Text(
                            'of $_maxMedia items',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color: Colors.white.withValues(alpha: 0.85),
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: _loadingTrip ? null : progress.clamp(0, 1),
                      minHeight: 8,
                      backgroundColor: Colors.white.withValues(alpha: 0.22),
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _totalMediaCount < _effectiveMin
                        ? 'Add at least ${_effectiveMin - _totalMediaCount} more to continue'
                        : 'Ready to submit',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Colors.white.withValues(alpha: 0.92),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: AppColors.divider),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_isRejected) ...[
                    Container(
                      padding: const EdgeInsets.all(14),
                      margin: const EdgeInsets.only(bottom: 14),
                      decoration: BoxDecoration(
                        color: AppColors.dangerFill,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppColors.dangerBorder),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            AppIcons.warning_amber_rounded,
                            color: AppColors.dangerIcon,
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'The customer rejected your last upload',
                                  style: Theme.of(context).textTheme.bodyMedium
                                      ?.copyWith(
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.dangerText,
                                      ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  _podRejectionReason.isNotEmpty
                                      ? _podRejectionReason
                                      : 'Please upload fresh photos of the delivered cargo.',
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: AppColors.dangerText,
                                        height: 1.4,
                                      ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  _PhotoGrid(
                    media: _media,
                    remoteCount: _effectiveRemoteCount,
                    maxMedia: _maxMedia,
                    onAddFromGallery: _uploading
                        ? null
                        : () => _pickImage(ImageSource.gallery),
                    onAddFromCamera: _uploading
                        ? null
                        : () => _pickImage(ImageSource.camera),
                    onAddVideo: _uploading ? null : _pickVideo,
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: _totalMediaCount >= _effectiveMin
                              ? AppColors.brandTint
                              : AppColors.warningFill,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: _totalMediaCount >= _effectiveMin
                                ? AppColors.brandBorder
                                : AppColors.warningBorder,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _totalMediaCount >= _effectiveMin
                                  ? AppIcons.check_circle_outline_rounded
                                  : AppIcons.add_rounded,
                              size: 14,
                              color: _totalMediaCount >= _effectiveMin
                                  ? AppColors.brand
                                  : AppColors.warningText,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              '$_totalMediaCount added',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: _totalMediaCount >= _effectiveMin
                                    ? AppColors.brand
                                    : AppColors.warningText,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.fillSubtle,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          'Min $_effectiveMin · Max $_maxMedia',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 54,
                    child: ElevatedButton(
                      onPressed: canSubmit ? _submitPhotos : null,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.brand,
                        disabledBackgroundColor: AppColors.brand.withValues(
                          alpha: 0.4,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 180),
                        child: _uploading
                            ? const Row(
                                key: ValueKey('uploading'),
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.2,
                                      color: Colors.white,
                                    ),
                                  ),
                                  SizedBox(width: 10),
                                  Text(
                                    'Uploading…',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                              )
                            : const Text(
                                key: ValueKey('submit'),
                                'Submit proof',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 16,
                                ),
                              ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PhotoGrid extends StatelessWidget {
  const _PhotoGrid({
    required this.media,
    required this.remoteCount,
    required this.maxMedia,
    required this.onAddFromGallery,
    required this.onAddFromCamera,
    required this.onAddVideo,
  });

  final List<_CapturedMedia> media;
  final int remoteCount;
  final int maxMedia;
  final VoidCallback? onAddFromGallery;
  final VoidCallback? onAddFromCamera;
  final VoidCallback? onAddVideo;

  @override
  Widget build(BuildContext context) {
    final canAddMore = remoteCount + media.length < maxMedia;
    final tiles = <Widget>[
      for (var i = 0; i < remoteCount; i++) const _RemoteMediaTile(),
      for (final item in media)
        _PhotoTile(media: item, onTap: onAddFromGallery),
      if (canAddMore)
        _AddPhotoTile(
          onGalleryTap: onAddFromGallery,
          onCameraTap: onAddFromCamera,
          onVideoTap: onAddVideo,
        ),
    ];

    if (tiles.isEmpty) {
      return _AddPhotoTile(
        onGalleryTap: onAddFromGallery,
        onCameraTap: onAddFromCamera,
        onVideoTap: onAddVideo,
        isEmptyState: true,
      );
    }

    return Wrap(spacing: 12, runSpacing: 12, children: tiles);
  }
}

class _PhotoTile extends StatelessWidget {
  const _PhotoTile({required this.media, this.onTap});

  final _CapturedMedia media;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(22),
      child: SizedBox(
        width: 104,
        height: 104,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (media.type == _PodMediaType.image)
                Image.memory(media.bytes, fit: BoxFit.cover)
              else
                Container(
                  color: AppColors.textPrimary,
                  child: const Center(
                    child: Icon(
                      AppIcons.play_circle_fill_rounded,
                      color: Colors.white,
                      size: 36,
                    ),
                  ),
                ),
              Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0.0),
                      Colors.black.withValues(alpha: 0.28),
                    ],
                  ),
                ),
              ),
              Positioned(
                left: 10,
                right: 10,
                bottom: 10,
                child: Text(
                  media.fileName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    shadows: [
                      Shadow(
                        color: Colors.black54,
                        blurRadius: 8,
                        offset: Offset(0, 1),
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

class _AddPhotoTile extends StatelessWidget {
  const _AddPhotoTile({
    required this.onGalleryTap,
    required this.onCameraTap,
    required this.onVideoTap,
    this.isEmptyState = false,
  });

  final VoidCallback? onGalleryTap;
  final VoidCallback? onCameraTap;
  final VoidCallback? onVideoTap;
  final bool isEmptyState;

  void _showSourceSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: const Icon(AppIcons.photo_camera_rounded),
                  title: Text(
                    AppLocalizations.of(context)!.photoUploadTakePhoto,
                  ),
                  onTap: onCameraTap == null
                      ? null
                      : () {
                          Navigator.of(sheetContext).pop();
                          onCameraTap!();
                        },
                ),
                ListTile(
                  leading: const Icon(AppIcons.videocam_rounded),
                  title: Text(
                    AppLocalizations.of(context)!.photoUploadRecordVideo,
                  ),
                  onTap: onVideoTap == null
                      ? null
                      : () {
                          Navigator.of(sheetContext).pop();
                          onVideoTap!();
                        },
                ),
                ListTile(
                  leading: const Icon(AppIcons.photo_library_rounded),
                  title: Text(
                    AppLocalizations.of(context)!.photoUploadChoosePhoto,
                  ),
                  onTap: onGalleryTap == null
                      ? null
                      : () {
                          Navigator.of(sheetContext).pop();
                          onGalleryTap!();
                        },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: isEmptyState ? null : () => _showSourceSheet(context),
      borderRadius: BorderRadius.circular(22),
      child: SizedBox(
        width: isEmptyState ? 220 : 104,
        height: 104,
        child: Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _DashedRoundedRectPainter(
                  color: AppColors.brandBorder,
                  strokeWidth: 2,
                  dashWidth: 7,
                  dashSpace: 5,
                  radius: 22,
                ),
              ),
            ),
            Center(
              child: isEmptyState
                  ? Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _MediaPickButton(
                          icon: AppIcons.photo_camera_rounded,
                          label: AppLocalizations.of(context)!.photo,
                          onTap: onCameraTap,
                        ),
                        const SizedBox(width: 10),
                        _MediaPickButton(
                          icon: AppIcons.videocam_rounded,
                          label: AppLocalizations.of(context)!.video,
                          onTap: onVideoTap,
                        ),
                        const SizedBox(width: 10),
                        _MediaPickButton(
                          icon: AppIcons.photo_library_rounded,
                          label: AppLocalizations.of(context)!.gallery,
                          onTap: onGalleryTap,
                        ),
                      ],
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: AppColors.brandTint,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: const Icon(
                            AppIcons.add_rounded,
                            color: AppColors.brand,
                            size: 24,
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'More',
                          style: TextStyle(
                            color: AppColors.brand,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RemoteMediaTile extends StatelessWidget {
  const _RemoteMediaTile();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 104,
      height: 104,
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.brandTint,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: AppColors.brandBorder),
        ),
        child: const Center(
          child: Icon(
            AppIcons.check_circle_rounded,
            color: AppColors.brand,
            size: 34,
          ),
        ),
      ),
    );
  }
}

class _MediaPickButton extends StatelessWidget {
  const _MediaPickButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: AppColors.brand, size: 22),
            const SizedBox(height: 4),
            Text(
              label,
              style: const TextStyle(
                color: AppColors.brand,
                fontSize: 10,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DashedRoundedRectPainter extends CustomPainter {
  const _DashedRoundedRectPainter({
    required this.color,
    required this.strokeWidth,
    required this.dashWidth,
    required this.dashSpace,
    required this.radius,
  });

  final Color color;
  final double strokeWidth;
  final double dashWidth;
  final double dashSpace;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;

    final rect = Offset.zero & size;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          rect.deflate(strokeWidth / 2),
          Radius.circular(radius),
        ),
      );

    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final next = math.min(distance + dashWidth, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance += dashWidth + dashSpace;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedRoundedRectPainter oldDelegate) {
    return oldDelegate.color != color ||
        oldDelegate.strokeWidth != strokeWidth ||
        oldDelegate.dashWidth != dashWidth ||
        oldDelegate.dashSpace != dashSpace ||
        oldDelegate.radius != radius;
  }
}

enum _PodMediaType { image, video }

class _CapturedMedia {
  const _CapturedMedia({
    required this.bytes,
    required this.fileName,
    required this.type,
  });

  final Uint8List bytes;
  final String fileName;
  final _PodMediaType type;
}
