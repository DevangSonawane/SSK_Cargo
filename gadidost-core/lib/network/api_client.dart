import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'dart:async';
import 'dart:developer' as developer;

final dioProvider = Provider<Dio>((ref) {
  return Dio(
    BaseOptions(
      baseUrl: 'https://apigadidosti.asynk.in',
      contentType: Headers.jsonContentType,
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 30),
      sendTimeout: const Duration(seconds: 15),
      headers: const {'Accept': 'application/json'},
    ),
  )..interceptors.add(const UploadTimeoutInterceptor());
});

/// Web parity (`services/api.js` UPLOAD_TIMEOUT_MS = 60000): multipart
/// uploads — POD photos/videos, KYC documents, payment QR — get 60s to send
/// and 60s for the server to answer, instead of the 15s/30s JSON defaults
/// that a batch of POD media on a weak mobile connection can blow through.
const kUploadTimeout = Duration(seconds: 60);

class UploadTimeoutInterceptor extends Interceptor {
  const UploadTimeoutInterceptor();

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    if (options.data is FormData) {
      options.sendTimeout = _atLeast(options.sendTimeout, kUploadTimeout);
      options.receiveTimeout = _atLeast(options.receiveTimeout, kUploadTimeout);
    }
    handler.next(options);
  }

  static Duration _atLeast(Duration? current, Duration minimum) =>
      current != null && current > minimum ? current : minimum;
}

class ApiException implements Exception {
  const ApiException(this.message, {this.statusCode, this.code});

  final String message;
  final int? statusCode;

  /// The server's error code from `errors.code` (e.g.
  /// `KYC_VERIFICATION_REQUIRED`, `PINCODE_NOT_SERVICEABLE`,
  /// `CREDIT_LIMIT_REACHED`) — null when the response carries none.
  final String? code;

  @override
  String toString() => 'ApiException($statusCode): $message';
}

/// Broadcast whenever an authenticated call comes back 401 (revoked/expired
/// session — e.g. admin/broker reset). Carries the server's message so the
/// login screen can show *why*. Auth endpoints are excluded so a
/// wrong-password login never triggers it. Subscribed once in [SSKApp].
final _unauthorizedController = StreamController<String?>.broadcast();

Stream<String?> get unauthorizedStream => _unauthorizedController.stream;

bool _isAuthEndpoint(String path) => path.contains('/api/auth/');

class SskApiClient {
  SskApiClient(this._dio);

  final Dio _dio;

  Future<Map<String, dynamic>> health() async {
    return _request(() => _dio.get<Map<String, dynamic>>('/api/health'));
  }

  /// Public, admin-managed legal/support page — same endpoint the web
  /// `LegalPage.jsx` reads (`GET /api/legal-pages/:audience/:pageKey`).
  /// [audience] is `client`, `broker` or `driver`; [pageKey] is one of
  /// `privacy_policy`, `terms_conditions`, `account_deletion`,
  /// `contact_support`, `refund_policy`, `safety_policy`.
  /// Response: `{ success, data: { page: { title, content (HTML) } } }`.
  Future<Map<String, dynamic>> getLegalPage({
    required String audience,
    required String pageKey,
  }) async {
    developer.log('GET /api/legal-pages/$audience/$pageKey', name: 'SSK.API');
    return _request(
      () =>
          _dio.get<Map<String, dynamic>>('/api/legal-pages/$audience/$pageKey'),
    );
  }

  /// Public account-deletion request from the legal page — web parity with
  /// `LegalPage.jsx`'s AccountDeletionForm. At least email or phone needed.
  Future<Map<String, dynamic>> submitLegalAccountDeletionRequest({
    required String audience,
    String? name,
    String? email,
    String? phone,
    String? reason,
  }) async {
    developer.log(
      'POST /api/legal-pages/$audience/account-deletion-request',
      name: 'SSK.API',
    );
    String? clean(String? v) =>
        (v == null || v.trim().isEmpty) ? null : v.trim();
    return _request(
      () => _dio.post<Map<String, dynamic>>(
        '/api/legal-pages/$audience/account-deletion-request',
        data: {
          if (clean(name) != null) 'name': clean(name),
          if (clean(email) != null) 'email': clean(email),
          if (clean(phone) != null) 'phone': clean(phone),
          if (clean(reason) != null) 'reason': clean(reason),
        },
      ),
    );
  }

  /// Public support content shared with the broker React app.
  Future<Map<String, dynamic>> getBrokerSupportPage() =>
      getLegalPage(audience: 'broker', pageKey: 'contact_support');

  /// Public support content shared with the driver React app.
  Future<Map<String, dynamic>> getDriverSupportPage() =>
      getLegalPage(audience: 'driver', pageKey: 'contact_support');

  Future<Map<String, dynamic>> login({
    required String email,
    required String password,
  }) async {
    developer.log(
      'POST /api/auth/login baseUrl=${_dio.options.baseUrl} email=$email passwordLength=${password.length}',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.post<Map<String, dynamic>>(
        '/api/auth/login',
        data: {'email': email, 'password': password},
      ),
    );
  }

  Future<Map<String, dynamic>> googleLogin({
    required String idToken,
    required String role,
  }) async {
    developer.log(
      'POST /api/auth/google role=$role idTokenLength=${idToken.length}',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.post<Map<String, dynamic>>(
        '/api/auth/google',
        data: {'id_token': idToken, 'role': role},
      ),
    );
  }

  /// Phone + OTP sign-in: exchanges a Firebase Phone Auth ID token for a
  /// session (`POST /api/auth/firebase-login`). Login-only — 404s when no
  /// account has the verified number. Same payload shape as [login].
  Future<Map<String, dynamic>> firebaseLogin({required String idToken}) async {
    developer.log(
      'POST /api/auth/firebase-login idTokenLength=${idToken.length}',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.post<Map<String, dynamic>>(
        '/api/auth/firebase-login',
        data: {'id_token': idToken},
      ),
    );
  }

  /// Exchanges the refresh token for fresh tokens (web `AuthContext`
  /// `refreshTokens` parity: `POST /api/auth/refresh-token`). Unauthenticated
  /// call, and `/api/auth/` paths never broadcast 401s.
  Future<Map<String, dynamic>> refreshSession({
    required String refreshToken,
  }) async {
    developer.log(
      'POST /api/auth/refresh-token refreshTokenLength=${refreshToken.length}',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.post<Map<String, dynamic>>(
        '/api/auth/refresh-token',
        data: {'refresh_token': refreshToken},
      ),
    );
  }

  Future<Map<String, dynamic>> register({
    required String name,
    required String email,
    required String password,
    String? phone,
    required String role,
    String? businessName,
    String? idToken,
  }) async {
    return _request(
      () => _dio.post<Map<String, dynamic>>(
        '/api/auth/register',
        data: {
          'name': name,
          'email': email,
          'password': password,
          if (phone != null && phone.isNotEmpty) 'phone': phone,
          'role': role,
          if (businessName != null && businessName.isNotEmpty)
            'business_name': businessName,
          // Firebase ID token proving ownership of [phone] (mandatory for
          // new client/broker/driver accounts).
          if (idToken != null && idToken.isNotEmpty) 'id_token': idToken,
        },
      ),
    );
  }

  /// Self-registration for an owner-operator driver: creates the user, the
  /// driver profile and their own truck in one call (web parity:
  /// `useAuth.jsx` `registerDriver` → `POST /api/auth/register/driver`).
  Future<Map<String, dynamic>> registerDriver({
    required String name,
    required String email,
    required String phone,
    required String password,
    required String registration,
    required String category,
    required String capacity,
    String? make,
    int? year,
    String? insuranceExpiry,
    required String idToken,
  }) async {
    developer.log('POST /api/auth/register/driver', name: 'SSK.API');
    return _request(
      () => _dio.post<Map<String, dynamic>>(
        '/api/auth/register/driver',
        data: {
          'name': name,
          'phone': phone,
          'email': email,
          'password': password,
          'confirm_password': password,
          'registration': registration,
          'category': category,
          'capacity': capacity,
          if (make != null && make.isNotEmpty) 'make': make,
          'year': ?year,
          if (insuranceExpiry != null && insuranceExpiry.isNotEmpty)
            'insurance_expiry': insuranceExpiry,
          'id_token': idToken,
        },
      ),
    );
  }

  /// Sends a phone-OTP for password reset (web parity: `AuthContext.jsx`
  /// `forgotPassword` → `POST /api/auth/forgot-password`).
  Future<Map<String, dynamic>> forgotPassword({required String phone}) async {
    developer.log('POST /api/auth/forgot-password', name: 'SSK.API');
    return _request(
      () => _dio.post<Map<String, dynamic>>(
        '/api/auth/forgot-password',
        data: {'phone': phone},
      ),
    );
  }

  /// Completes the OTP password reset (web parity: `AuthContext.jsx`
  /// `resetPassword` → `POST /api/auth/reset-password`).
  Future<Map<String, dynamic>> resetPassword({
    required String phone,
    required String otp,
    required String newPassword,
  }) async {
    developer.log('POST /api/auth/reset-password', name: 'SSK.API');
    return _request(
      () => _dio.post<Map<String, dynamic>>(
        '/api/auth/reset-password',
        data: {'phone': phone, 'otp': otp, 'new_password': newPassword},
      ),
    );
  }

  Future<Map<String, dynamic>> logout({
    required String refreshToken,
    bool allDevices = false,
  }) async {
    developer.log(
      'POST /api/auth/logout allDevices=$allDevices refreshTokenLength=${refreshToken.length}',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.post<Map<String, dynamic>>(
        '/api/auth/logout',
        data: {'refresh_token': refreshToken, 'all_devices': allDevices},
      ),
    );
  }

  Future<Map<String, dynamic>> getProfile({required String accessToken}) async {
    return _request(
      () => _dio.get<Map<String, dynamic>>(
        '/api/users/profile',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> getBrokerProfile({
    required String accessToken,
  }) async {
    developer.log('GET /api/broker/profile', name: 'SSK.API');
    return _request(
      () => _dio.get<Map<String, dynamic>>(
        '/api/broker/profile',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> updateBrokerServiceCity({
    required String accessToken,
    required String city,
  }) async {
    developer.log('PATCH /api/broker/service-city city=$city', name: 'SSK.API');
    return _request(
      () => _dio.patch<Map<String, dynamic>>(
        '/api/broker/service-city',
        data: {'service_city': city},
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> getTrackingDevices({
    required String accessToken,
  }) async {
    developer.log('GET /api/tracking/devices', name: 'SSK.API');
    return _request(
      () => _dio.get<Map<String, dynamic>>(
        '/api/tracking/devices',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> getTrackingDeviceByName({
    required String accessToken,
    required String name,
  }) async {
    developer.log('GET /api/tracking/devices/name/$name', name: 'SSK.API');
    return _request(
      () => _dio.get<Map<String, dynamic>>(
        '/api/tracking/devices/name/${Uri.encodeComponent(name)}',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> getTrackingDeviceByImei({
    required String accessToken,
    required String imei,
  }) async {
    developer.log('GET /api/tracking/devices/imei/$imei', name: 'SSK.API');
    return _request(
      () => _dio.get<Map<String, dynamic>>(
        '/api/tracking/devices/imei/${Uri.encodeComponent(imei)}',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> getBookingById({
    required String accessToken,
    required String id,
  }) async {
    developer.log('GET /api/bookings/$id', name: 'SSK.API');
    return _request(
      () => _dio.get<Map<String, dynamic>>(
        '/api/bookings/$id',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> deleteBooking({
    required String accessToken,
    required String id,
  }) async {
    developer.log('DELETE /api/bookings/$id', name: 'SSK.API');
    return _request(
      () => _dio.delete<Map<String, dynamic>>(
        '/api/bookings/$id',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> getBookingTrack({
    required String accessToken,
    required String id,
  }) async {
    developer.log('GET /api/bookings/$id/track', name: 'SSK.API');
    return _request(
      () => _dio.get<Map<String, dynamic>>(
        '/api/bookings/$id/track',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> createBookingTrackingShareLink({
    required String accessToken,
    required String id,
  }) async {
    developer.log('POST /api/bookings/$id/track/share-link', name: 'SSK.API');
    return _request(
      () => _dio.post<Map<String, dynamic>>(
        '/api/bookings/$id/track/share-link',
        data: const <String, dynamic>{},
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> getPublicTracking({
    required String token,
  }) async {
    developer.log('GET /api/track/$token', name: 'SSK.API');
    return _request(
      () => _dio.get<Map<String, dynamic>>(
        '/api/track/${Uri.encodeComponent(token)}',
      ),
    );
  }

  Future<Map<String, dynamic>> getBookingAdvanceAmount({
    required String accessToken,
    required String id,
  }) async {
    developer.log('GET /api/bookings/$id/advance-amount', name: 'SSK.API');
    return _request(
      () => _dio.get<Map<String, dynamic>>(
        '/api/bookings/$id/advance-amount',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> validateBookingLocation({
    required String accessToken,
    required String pickupLocation,
    required String dropLocation,
    required String transportType,
    String? city,
    String? pickupPincode,
    String? dropPincode,
  }) async {
    developer.log(
      'POST /api/bookings/validate-location transportType=$transportType city=$city',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.post<Map<String, dynamic>>(
        '/api/bookings/validate-location',
        data: {
          'pickup_location': pickupLocation,
          'drop_location': dropLocation,
          'transport_type': transportType,
          if (city != null && city.isNotEmpty) 'city': city,
          // Geofence pincode whitelist (web parity: sent through untouched,
          // omitted when the selection had no resolvable pincode — the server
          // decides whether one is required). The same check runs again on
          // POST /api/bookings, which remains the real lock.
          if (pickupPincode != null && pickupPincode.trim().isNotEmpty)
            'pickup_pincode': pickupPincode.trim(),
          if (dropPincode != null && dropPincode.trim().isNotEmpty)
            'drop_pincode': dropPincode.trim(),
        },
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> quoteBooking({
    required String accessToken,
    required String truckCategory,
    required String transportType,
    required double distance,
    int? durationMin,
    int? durationInTrafficMin,
    bool isExpress = false,
  }) async {
    developer.log(
      'POST /api/bookings/quote truckCategory=$truckCategory transportType=$transportType distance=$distance',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.post<Map<String, dynamic>>(
        '/api/bookings/quote',
        data: {
          'truck_category': truckCategory,
          'transport_type': transportType,
          'distance': distance,
          'is_express': transportType == 'intra' ? isExpress : false,
          ...?(durationMin == null
              ? null
              : <String, dynamic>{'duration_min': durationMin}),
          ...?(durationInTrafficMin == null
              ? null
              : <String, dynamic>{
                  'duration_in_traffic_min': durationInTrafficMin,
                }),
        },
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> requestTruckForBooking({
    required String accessToken,
    required String bookingId,
    required String truckId,
  }) async {
    developer.log(
      'POST /api/bookings/$bookingId/request-truck truckId=$truckId',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.post<Map<String, dynamic>>(
        '/api/bookings/$bookingId/request-truck',
        data: {'truck_id': truckId},
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Response<List<int>>> getBookingInvoice({
    required String accessToken,
    required String id,
  }) async {
    developer.log('GET /api/bookings/$id/invoice', name: 'SSK.API');
    return _dio.get<List<int>>(
      '/api/bookings/$id/invoice',
      options: Options(
        headers: {'Authorization': 'Bearer $accessToken'},
        responseType: ResponseType.bytes,
      ),
    );
  }

  Future<Map<String, dynamic>> emailBookingInvoice({
    required String accessToken,
    required String id,
    required String to,
    required String subject,
    required String message,
  }) async {
    developer.log('POST /api/bookings/$id/invoice/email', name: 'SSK.API');
    return _request(
      () => _dio.post<Map<String, dynamic>>(
        '/api/bookings/$id/invoice/email',
        data: {'to': to, 'subject': subject, 'message': message},
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> notifyBookingInvoice({
    required String accessToken,
    required String id,
  }) async {
    developer.log('POST /api/bookings/$id/invoice/notify', name: 'SSK.API');
    return _request(
      () => _dio.post<Map<String, dynamic>>(
        '/api/bookings/$id/invoice/notify',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  /// Bilty (Lorry Receipt) PDF — a separate document from the GST invoice,
  /// available once the booking is Delivered/Completed.
  Future<Response<List<int>>> getBookingBilty({
    required String accessToken,
    required String id,
  }) async {
    developer.log('GET /api/bookings/$id/bilty', name: 'SSK.API');
    return _dio.get<List<int>>(
      '/api/bookings/$id/bilty',
      options: Options(
        headers: {'Authorization': 'Bearer $accessToken'},
        responseType: ResponseType.bytes,
      ),
    );
  }

  /// Re-emails the Bilty to the client's own address on file (no compose
  /// step). 422 when the client has no email, 502 when the provider fails.
  Future<Map<String, dynamic>> sendBookingBilty({
    required String accessToken,
    required String id,
  }) async {
    developer.log('POST /api/bookings/$id/bilty/send', name: 'SSK.API');
    return _request(
      () => _dio.post<Map<String, dynamic>>(
        '/api/bookings/$id/bilty/send',
        data: const <String, dynamic>{},
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> markBookingToBeBilled({
    required String accessToken,
    required String id,
  }) async {
    developer.log('PATCH /api/bookings/$id/mark-to-be-billed', name: 'SSK.API');
    return _request(
      () => _dio.patch<Map<String, dynamic>>(
        '/api/bookings/$id/mark-to-be-billed',
        data: const <String, dynamic>{},
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> createPaymentOrder({
    required String accessToken,
    required String bookingId,
    String payType = 'full',
  }) async {
    developer.log(
      'POST /api/bookings/$bookingId/payment/order payType=$payType',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.post<Map<String, dynamic>>(
        '/api/bookings/$bookingId/payment/order',
        data: {'pay_type': payType},
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> verifyPayment({
    required String accessToken,
    required String bookingId,
    required String orderId,
    required String payType,
    required String paymentMode,
    Map<String, dynamic>? gatewayPayload,
  }) async {
    developer.log(
      'POST /api/bookings/$bookingId/payment/verify payType=$payType paymentMode=$paymentMode',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.post<Map<String, dynamic>>(
        '/api/bookings/$bookingId/payment/verify',
        data: {
          'order_id': orderId,
          'pay_type': payType,
          'payment_mode': paymentMode,
          ...?gatewayPayload,
        },
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Wallet (client prepaid recharge wallet AND the driver/broker earnings
  // wallet — same endpoints, role-scoped server-side).
  // ---------------------------------------------------------------------------

  /// `GET /api/wallet` — the signed-in user's balance. Response
  /// `{ balance: <number> }`.
  Future<Map<String, dynamic>> getWalletBalance({
    required String accessToken,
  }) async {
    developer.log('GET /api/wallet', name: 'SSK.API');
    return _request(
      () => _dio.get<Map<String, dynamic>>(
        '/api/wallet',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  /// `GET /api/wallet/transactions?page=&limit=` — paginated ledger.
  Future<Map<String, dynamic>> getWalletTransactions({
    required String accessToken,
    int page = 1,
    int limit = 20,
  }) async {
    developer.log(
      'GET /api/wallet/transactions page=$page limit=$limit',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.get<Map<String, dynamic>>(
        '/api/wallet/transactions',
        queryParameters: {'page': page, 'limit': limit},
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  /// `POST /api/wallet/recharge/order` — Razorpay order for a recharge
  /// (client role only; a driver/broker token gets a 403 here by design).
  /// Minimum ₹100 is enforced in the UI before this is reached.
  Future<Map<String, dynamic>> createWalletRechargeOrder({
    required String accessToken,
    required double amount,
  }) async {
    developer.log(
      'POST /api/wallet/recharge/order amount=$amount',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.post<Map<String, dynamic>>(
        '/api/wallet/recharge/order',
        data: {'amount': amount},
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  /// `POST /api/wallet/recharge/verify` — the ONLY call that actually credits
  /// the balance (Razorpay server-side verification, web parity: never trust
  /// the SDK's own success event). Returns the new `{ balance }`.
  Future<Map<String, dynamic>> verifyWalletRecharge({
    required String accessToken,
    required String orderId,
    String? razorpayPaymentId,
    String? razorpaySignature,
    String? paymentMode,
  }) async {
    developer.log(
      'POST /api/wallet/recharge/verify orderId=$orderId paymentMode=$paymentMode',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.post<Map<String, dynamic>>(
        '/api/wallet/recharge/verify',
        data: {
          'order_id': orderId,
          if (paymentMode != null && paymentMode.trim().isNotEmpty)
            'payment_mode': paymentMode,
          if (razorpayPaymentId != null && razorpayPaymentId.isNotEmpty)
            'razorpay_payment_id': razorpayPaymentId,
          if (razorpaySignature != null && razorpaySignature.isNotEmpty)
            'razorpay_signature': razorpaySignature,
        },
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  /// `POST /api/bookings/:id/pay/wallet` — instant internal debit, no
  /// gateway round-trip. `payType` is `full` | `advance`. A 402 with a plain
  /// message means insufficient balance (the UI disables the button below
  /// the due amount first; this stays the server's fallback).
  Future<Map<String, dynamic>> payBookingFromWallet({
    required String accessToken,
    required String bookingId,
    required String payType,
  }) async {
    developer.log(
      'POST /api/bookings/$bookingId/pay/wallet payType=$payType',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.post<Map<String, dynamic>>(
        '/api/bookings/$bookingId/pay/wallet',
        data: {'pay_type': payType},
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Postpaid billing (My Bills) — only ever called for a client whose
  // `billing_type` is "postpaid" (checked per session via getBillsAccount).
  // ---------------------------------------------------------------------------

  /// `GET /api/bills/account` — `{ billing_type, credit_limit, outstanding }`.
  Future<Map<String, dynamic>> getBillsAccount({
    required String accessToken,
  }) async {
    developer.log('GET /api/bills/account', name: 'SSK.API');
    return _request(
      () => _dio.get<Map<String, dynamic>>(
        '/api/bills/account',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  /// `GET /api/bills?page=&limit=`.
  Future<Map<String, dynamic>> getBills({
    required String accessToken,
    int page = 1,
    int limit = 20,
  }) async {
    developer.log('GET /api/bills page=$page limit=$limit', name: 'SSK.API');
    return _request(
      () => _dio.get<Map<String, dynamic>>(
        '/api/bills',
        queryParameters: {'page': page, 'limit': limit},
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  /// `GET /api/bills/:id` — `{ bill, items[] }` line items.
  Future<Map<String, dynamic>> getBillDetail({
    required String accessToken,
    required String billId,
  }) async {
    developer.log('GET /api/bills/$billId', name: 'SSK.API');
    return _request(
      () => _dio.get<Map<String, dynamic>>(
        '/api/bills/$billId',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  /// `POST /api/bills/:id/payment/order` — bill's full amount, no payload.
  Future<Map<String, dynamic>> createBillPaymentOrder({
    required String accessToken,
    required String billId,
  }) async {
    developer.log('POST /api/bills/$billId/payment/order', name: 'SSK.API');
    return _request(
      () => _dio.post<Map<String, dynamic>>(
        '/api/bills/$billId/payment/order',
        data: const <String, dynamic>{},
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  /// `POST /api/bills/:id/payment/verify` — flips the bill + its bookings to
  /// paid; never trust the SDK's success event alone here either.
  Future<Map<String, dynamic>> verifyBillPayment({
    required String accessToken,
    required String billId,
    required String orderId,
    String? razorpayPaymentId,
    String? razorpaySignature,
    String? paymentMode,
  }) async {
    developer.log(
      'POST /api/bills/$billId/payment/verify orderId=$orderId paymentMode=$paymentMode',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.post<Map<String, dynamic>>(
        '/api/bills/$billId/payment/verify',
        data: {
          'order_id': orderId,
          if (paymentMode != null && paymentMode.trim().isNotEmpty)
            'payment_mode': paymentMode,
          if (razorpayPaymentId != null && razorpayPaymentId.isNotEmpty)
            'razorpay_payment_id': razorpayPaymentId,
          if (razorpaySignature != null && razorpaySignature.isNotEmpty)
            'razorpay_signature': razorpaySignature,
        },
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> rateBooking({
    required String accessToken,
    required String id,
    required int stars,
    String? review,
  }) async {
    developer.log('POST /api/bookings/$id/rate stars=$stars', name: 'SSK.API');
    return _request(
      () => _dio.post<Map<String, dynamic>>(
        '/api/bookings/$id/rate',
        data: {
          'stars': stars,
          if (review != null && review.isNotEmpty) 'review': review,
        },
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> raiseBookingDispute({
    required String accessToken,
    required String bookingId,
    required String issueType,
    required String description,
  }) async {
    developer.log(
      'POST /api/disputes bookingId=$bookingId issueType=$issueType',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.post<Map<String, dynamic>>(
        '/api/disputes',
        data: {
          'booking_id': bookingId,
          'issue_type': issueType,
          'description': description,
        },
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> getConfigCities() async {
    developer.log('GET /api/config/cities', name: 'SSK.API');
    return _request(() => _dio.get<Map<String, dynamic>>('/api/config/cities'));
  }

  Future<Map<String, dynamic>> getVehicleTypes() async {
    developer.log('GET /api/config/vehicle-types', name: 'SSK.API');
    return _request(
      () => _dio.get<Map<String, dynamic>>('/api/config/vehicle-types'),
    );
  }

  Future<Map<String, dynamic>> getMaterialTypes() async {
    developer.log('GET /api/config/material-types', name: 'SSK.API');
    return _request(
      () => _dio.get<Map<String, dynamic>>('/api/config/material-types'),
    );
  }

  Future<Map<String, dynamic>> registerDeviceToken({
    required String accessToken,
    required String token,
    required String platform,
  }) async {
    developer.log(
      'POST /api/users/device-token platform=$platform',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.post<Map<String, dynamic>>(
        '/api/users/device-token',
        data: {'token': token, 'platform': platform},
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> unregisterDeviceToken({
    required String accessToken,
    required String token,
  }) async {
    developer.log('DELETE /api/users/device-token', name: 'SSK.API');
    return _request(
      () => _dio.delete<Map<String, dynamic>>(
        '/api/users/device-token',
        data: {'token': token},
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  /// Authenticated account-deletion request for the signed-in user (any role).
  /// Name/email/phone/audience come from the verified account server-side —
  /// never user input — so only an optional reason is sent.
  Future<Map<String, dynamic>> requestAccountDeletion({
    required String accessToken,
    String? reason,
  }) async {
    developer.log('POST /api/account-deletion-requests/me', name: 'SSK.API');
    return _request(
      () => _dio.post<Map<String, dynamic>>(
        '/api/account-deletion-requests/me',
        data: {
          if (reason != null && reason.trim().isNotEmpty)
            'reason': reason.trim(),
        },
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> getUnreadChatCount({
    required String accessToken,
  }) async {
    developer.log('GET /api/chat/unread-count', name: 'SSK.API');
    return _request(
      () => _dio.get<Map<String, dynamic>>(
        '/api/chat/unread-count',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> getChatThreads({
    required String accessToken,
  }) async {
    developer.log('GET /api/chat/threads', name: 'SSK.API');
    return _request(
      () => _dio.get<Map<String, dynamic>>(
        '/api/chat/threads',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> getChatThread({
    required String accessToken,
    required String bookingId,
  }) async {
    developer.log('GET /api/chat/bookings/$bookingId/thread', name: 'SSK.API');
    return _request(
      () => _dio.get<Map<String, dynamic>>(
        '/api/chat/bookings/$bookingId/thread',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> getDirectDriverChatThread({
    required String accessToken,
    required String driverId,
  }) async {
    developer.log('GET /api/chat/drivers/$driverId/thread', name: 'SSK.API');
    return _request(
      () => _dio.get<Map<String, dynamic>>(
        '/api/chat/drivers/$driverId/thread',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> getBrokerDirectChatThread({
    required String accessToken,
  }) async {
    developer.log('GET /api/chat/broker/thread', name: 'SSK.API');
    return _request(
      () => _dio.get<Map<String, dynamic>>(
        '/api/chat/broker/thread',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> getChatMessages({
    required String accessToken,
    required String threadId,
    int limit = 50,
  }) async {
    developer.log(
      'GET /api/chat/threads/$threadId/messages limit=$limit',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.get<Map<String, dynamic>>(
        '/api/chat/threads/$threadId/messages',
        queryParameters: {'limit': limit},
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> markChatThreadRead({
    required String accessToken,
    required String threadId,
  }) async {
    developer.log('PATCH /api/chat/threads/$threadId/read', name: 'SSK.API');
    return _request(
      () => _dio.patch<Map<String, dynamic>>(
        '/api/chat/threads/$threadId/read',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> postChatBotAction({
    required String accessToken,
    required String threadId,
    required String actionId,
  }) async {
    developer.log(
      'POST /api/chat/threads/$threadId/bot-action',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.post<Map<String, dynamic>>(
        '/api/chat/threads/$threadId/bot-action',
        data: {'actionId': actionId},
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> getNotifications({
    required String accessToken,
    int limit = 10,
  }) async {
    developer.log('GET /api/users/notifications limit=$limit', name: 'SSK.API');
    return _request(
      () => _dio.get<Map<String, dynamic>>(
        '/api/users/notifications',
        queryParameters: {'limit': limit},
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> markNotificationRead({
    required String accessToken,
    required String id,
  }) async {
    developer.log('PATCH /api/users/notifications/$id/read', name: 'SSK.API');
    return _request(
      () => _dio.patch<Map<String, dynamic>>(
        '/api/users/notifications/$id/read',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> markAllNotificationsRead({
    required String accessToken,
  }) async {
    developer.log('PATCH /api/users/notifications/read-all', name: 'SSK.API');
    return _request(
      () => _dio.patch<Map<String, dynamic>>(
        '/api/users/notifications/read-all',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> getSavedAddresses({
    required String accessToken,
  }) async {
    developer.log('GET /api/addresses', name: 'SSK.API');
    return _request(
      () => _dio.get<Map<String, dynamic>>(
        '/api/addresses',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> createSavedAddress({
    required String accessToken,
    required String label,
    required String address,
    String? floor,
    double? latitude,
    double? longitude,
    String? city,
    String? addressType,
    String? contactName,
    String? contactPhone,
  }) async {
    developer.log('POST /api/addresses label=$label', name: 'SSK.API');
    final data = <String, dynamic>{'label': label, 'address': address};
    if (floor != null && floor.isNotEmpty) {
      data['floor'] = floor;
    }
    if (latitude != null) {
      data['lat'] = latitude;
    }
    if (longitude != null) {
      data['lng'] = longitude;
    }
    if (city != null && city.isNotEmpty) {
      data['city'] = city;
    }
    if (addressType != null && addressType.isNotEmpty) {
      data['address_type'] = addressType;
    }
    if (contactName != null && contactName.isNotEmpty) {
      data['contact_name'] = contactName;
    }
    if (contactPhone != null && contactPhone.isNotEmpty) {
      data['contact_phone'] = contactPhone;
    }
    return _request(
      () => _dio.post<Map<String, dynamic>>(
        '/api/addresses',
        data: data,
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> updateSavedAddress({
    required String accessToken,
    required String id,
    String? label,
    String? address,
    String? floor,
    double? latitude,
    double? longitude,
    String? city,
    String? addressType,
    String? contactName,
    String? contactPhone,
  }) async {
    developer.log('PATCH /api/addresses/$id', name: 'SSK.API');
    final data = <String, dynamic>{};
    if (label != null) {
      data['label'] = label;
    }
    if (address != null) {
      data['address'] = address;
    }
    if (floor != null) {
      data['floor'] = floor;
    }
    if (latitude != null) {
      data['lat'] = latitude;
    }
    if (longitude != null) {
      data['lng'] = longitude;
    }
    if (city != null) {
      data['city'] = city;
    }
    if (addressType != null) {
      data['address_type'] = addressType;
    }
    if (contactName != null) {
      data['contact_name'] = contactName;
    }
    if (contactPhone != null) {
      data['contact_phone'] = contactPhone;
    }
    return _request(
      () => _dio.patch<Map<String, dynamic>>(
        '/api/addresses/$id',
        data: data,
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> setDefaultSavedAddress({
    required String accessToken,
    required String id,
  }) async {
    developer.log('PATCH /api/addresses/$id/default', name: 'SSK.API');
    return _request(
      () => _dio.patch<Map<String, dynamic>>(
        '/api/addresses/$id/default',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> deleteSavedAddress({
    required String accessToken,
    required String id,
  }) async {
    developer.log('DELETE /api/addresses/$id', name: 'SSK.API');
    return _request(
      () => _dio.delete<Map<String, dynamic>>(
        '/api/addresses/$id',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  /// Monthly vehicle hiring enquiries (web `MonthlyHiring.jsx` parity).
  Future<Map<String, dynamic>> getMonthlyHiringEnquiries({
    required String accessToken,
  }) async {
    developer.log('GET /api/monthly-hiring/enquiries/mine', name: 'SSK.API');
    return _request(
      () => _dio.get<Map<String, dynamic>>(
        '/api/monthly-hiring/enquiries/mine',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  /// Raises a monthly-hiring enquiry (web `MonthlyHiringForm.jsx` parity).
  Future<Map<String, dynamic>> createMonthlyHiringEnquiry({
    required String accessToken,
    required String location,
    String? truckCategory,
    required String startDate,
    required String endDate,
    required String pricingType,
    double? budgetAmount,
    String? description,
  }) async {
    developer.log('POST /api/monthly-hiring/enquiries', name: 'SSK.API');
    final data = <String, dynamic>{
      'location': location,
      'start_date': startDate,
      'end_date': endDate,
      'pricing_type': pricingType,
    };
    if (truckCategory != null && truckCategory.isNotEmpty) {
      data['truck_category'] = truckCategory;
    }
    if (budgetAmount != null) {
      data['budget_amount'] = budgetAmount;
    }
    if (description != null && description.isNotEmpty) {
      data['description'] = description;
    }
    return _request(
      () => _dio.post<Map<String, dynamic>>(
        '/api/monthly-hiring/enquiries',
        data: data,
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  /// Monthly-hiring vehicle listings (broker/driver side — web
  /// `MonthlyHiring.jsx` parity). Lists the caller's own listings.
  Future<Map<String, dynamic>> getMonthlyHiringListings({
    required String accessToken,
  }) async {
    developer.log('GET /api/monthly-hiring/listings/mine', name: 'SSK.API');
    return _request(
      () => _dio.get<Map<String, dynamic>>(
        '/api/monthly-hiring/listings/mine',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  /// Lists a truck for monthly hire (web `MonthlyHiringForm.jsx` parity).
  Future<Map<String, dynamic>> createMonthlyHiringListing({
    required String accessToken,
    required String truckId,
    required String pricingType,
    required double rateAmount,
    String? availabilityNotes,
  }) async {
    developer.log('POST /api/monthly-hiring/listings', name: 'SSK.API');
    return _request(
      () => _dio.post<Map<String, dynamic>>(
        '/api/monthly-hiring/listings',
        data: {
          'truck_id': truckId,
          'pricing_type': pricingType,
          'rate_amount': rateAmount,
          if (availabilityNotes != null && availabilityNotes.isNotEmpty)
            'availability_notes': availabilityNotes,
        },
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  /// Pauses/resumes a monthly-hiring listing (web `MonthlyHiring.jsx`
  /// `toggleStatus` parity: `PATCH .../listings/:id { status }`).
  Future<Map<String, dynamic>> updateMonthlyHiringListing({
    required String accessToken,
    required String id,
    required String status,
  }) async {
    developer.log(
      'PATCH /api/monthly-hiring/listings/$id status=$status',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.patch<Map<String, dynamic>>(
        '/api/monthly-hiring/listings/$id',
        data: {'status': status},
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  /// Removes a monthly-hiring listing (web `MonthlyHiring.jsx`
  /// `removeListing` parity).
  Future<Map<String, dynamic>> deleteMonthlyHiringListing({
    required String accessToken,
    required String id,
  }) async {
    developer.log('DELETE /api/monthly-hiring/listings/$id', name: 'SSK.API');
    return _request(
      () => _dio.delete<Map<String, dynamic>>(
        '/api/monthly-hiring/listings/$id',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> getSavedPaymentMethods({
    required String accessToken,
  }) async {
    developer.log('GET /api/payment-methods', name: 'SSK.API');
    return _request(
      () => _dio.get<Map<String, dynamic>>(
        '/api/payment-methods',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> createSavedPaymentMethod({
    required String accessToken,
    required String methodType,
    required String label,
    required Map<String, dynamic> details,
  }) async {
    developer.log(
      'POST /api/payment-methods methodType=$methodType label=$label',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.post<Map<String, dynamic>>(
        '/api/payment-methods',
        data: {'method_type': methodType, 'label': label, 'details': details},
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> setDefaultSavedPaymentMethod({
    required String accessToken,
    required String id,
  }) async {
    developer.log('PATCH /api/payment-methods/$id/default', name: 'SSK.API');
    return _request(
      () => _dio.patch<Map<String, dynamic>>(
        '/api/payment-methods/$id/default',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> deleteSavedPaymentMethod({
    required String accessToken,
    required String id,
  }) async {
    developer.log('DELETE /api/payment-methods/$id', name: 'SSK.API');
    return _request(
      () => _dio.delete<Map<String, dynamic>>(
        '/api/payment-methods/$id',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> getDriverRequestById({
    required String accessToken,
    required String id,
  }) async {
    developer.log('GET /api/driver-requests/$id', name: 'SSK.API');
    return _request(
      () => _dio.get<Map<String, dynamic>>(
        '/api/driver-requests/$id',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> getDriverRequests({
    required String accessToken,
    int page = 1,
    int limit = 20,
  }) async {
    developer.log(
      'GET /api/driver-requests page=$page limit=$limit',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.get<Map<String, dynamic>>(
        '/api/driver-requests',
        queryParameters: {
          'page': page,
          'limit': limit,
          '_ts': DateTime.now().millisecondsSinceEpoch,
        },
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> getDriverRequestByBooking({
    required String accessToken,
    required String bookingId,
  }) async {
    developer.log(
      'GET /api/driver-requests/booking/$bookingId',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.get<Map<String, dynamic>>(
        '/api/driver-requests/booking/$bookingId',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> getDriverRequestsForBooking({
    required String accessToken,
    required String bookingId,
  }) async {
    developer.log(
      'GET /api/bookings/$bookingId/driver-requests',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.get<Map<String, dynamic>>(
        '/api/bookings/$bookingId/driver-requests',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> getBrokerSettlements({
    required String accessToken,
    int page = 1,
    int limit = 20,
  }) async {
    developer.log(
      'GET /api/payments/settlements page=$page limit=$limit',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.get<Map<String, dynamic>>(
        '/api/payments/settlements',
        queryParameters: {'page': page, 'limit': limit},
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> getBrokerSettlementById({
    required String accessToken,
    required String id,
  }) async {
    developer.log('GET /api/payments/settlements/$id', name: 'SSK.API');
    return _request(
      () => _dio.get<Map<String, dynamic>>(
        '/api/payments/settlements/$id',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> acceptDriverRequest({
    required String accessToken,
    required String id,
  }) async {
    developer.log(
      'PATCH /api/driver-requests/$id/client-accept',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.patch<Map<String, dynamic>>(
        '/api/driver-requests/$id/client-accept',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> rejectDriverRequest({
    required String accessToken,
    required String id,
  }) async {
    developer.log(
      'PATCH /api/driver-requests/$id/client-reject',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.patch<Map<String, dynamic>>(
        '/api/driver-requests/$id/client-reject',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> counterDriverRequest({
    required String accessToken,
    required String id,
    required num amount,
  }) async {
    developer.log(
      'PATCH /api/driver-requests/$id/client-counter amount=$amount',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.patch<Map<String, dynamic>>(
        '/api/driver-requests/$id/client-counter',
        data: {'amount': amount},
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  /// Client acts on a broker job offer — the same endpoints the web
  /// BrokerNegotiation flow uses. Offers live in the jobs/requests family
  /// (NOT driver-requests), so broker-mode negotiation must go through
  /// these, never the driver-request variants above.
  Future<Map<String, dynamic>> clientAcceptJobRequest({
    required String accessToken,
    required String id,
  }) async {
    developer.log(
      'PATCH /api/jobs/requests/$id/client-accept',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.patch<Map<String, dynamic>>(
        '/api/jobs/requests/$id/client-accept',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> clientRejectJobRequest({
    required String accessToken,
    required String id,
  }) async {
    developer.log(
      'PATCH /api/jobs/requests/$id/client-reject',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.patch<Map<String, dynamic>>(
        '/api/jobs/requests/$id/client-reject',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> clientCounterJobRequest({
    required String accessToken,
    required String id,
    required num amount,
  }) async {
    developer.log(
      'PATCH /api/jobs/requests/$id/client-counter amount=$amount',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.patch<Map<String, dynamic>>(
        '/api/jobs/requests/$id/client-counter',
        data: {'amount': amount},
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> acceptDriverRequestAsDriver({
    required String accessToken,
    required String id,
  }) async {
    developer.log('PATCH /api/driver-requests/$id/accept', name: 'SSK.API');
    return _request(
      () => _dio.patch<Map<String, dynamic>>(
        '/api/driver-requests/$id/accept',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> rejectDriverRequestAsDriver({
    required String accessToken,
    required String id,
  }) async {
    developer.log('PATCH /api/driver-requests/$id/decline', name: 'SSK.API');
    return _request(
      () => _dio.patch<Map<String, dynamic>>(
        '/api/driver-requests/$id/decline',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  /// Driver/broker counter — web parity: `{ amount, note? }` (note is the
  /// optional "reason for the counter-offer", omitted when blank).
  Future<Map<String, dynamic>> counterDriverRequestAsDriver({
    required String accessToken,
    required String id,
    required num amount,
    String? note,
  }) async {
    final trimmedNote = note?.trim() ?? '';
    developer.log(
      'PATCH /api/driver-requests/$id/counter amount=$amount noteSet=${trimmedNote.isNotEmpty}',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.patch<Map<String, dynamic>>(
        '/api/driver-requests/$id/counter',
        data: {
          'amount': amount,
          if (trimmedNote.isNotEmpty) 'note': trimmedNote,
        },
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> getTrip({
    required String accessToken,
    required String tripId,
  }) async {
    developer.log('GET /api/trips/$tripId', name: 'SSK.API');
    return _request(
      () => _dio.get<Map<String, dynamic>>(
        '/api/trips/$tripId',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  /// Loads the trip behind a booking (web `JobDetail.jsx`
  /// `GET /api/trips/booking/:id` parity) for broker take-over, on-behalf
  /// completion and payment collection.
  Future<Map<String, dynamic>> getTripForBooking({
    required String accessToken,
    required String bookingId,
  }) async {
    developer.log('GET /api/trips/booking/$bookingId', name: 'SSK.API');
    return _request(
      () => _dio.get<Map<String, dynamic>>(
        '/api/trips/booking/$bookingId',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> getActiveTrip({
    required String accessToken,
  }) async {
    developer.log('GET /api/trips/active', name: 'SSK.API');
    try {
      final response = await _request(
        () => _dio.get<Map<String, dynamic>>(
          '/api/trips/active',
          options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
        ),
      );
      developer.log(
        'GET /api/trips/active response=$response',
        name: 'SSK.API',
      );
      return response;
    } catch (error, stackTrace) {
      developer.log(
        'GET /api/trips/active failed: $error',
        name: 'SSK.API',
        error: error,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  Future<Map<String, dynamic>> getUpcomingTrip({
    required String accessToken,
  }) async {
    developer.log('GET /api/trips/upcoming', name: 'SSK.API');
    return _request(
      () => _dio.get<Map<String, dynamic>>(
        '/api/trips/upcoming',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  /// Driver lifetime totals + month-over-month trend — the same endpoint the
  /// web driver `Home.jsx` stat cards read. Response `data`:
  /// `{ trips, distance, earnings, trend: { trips, distance, earnings } }`
  /// (trend values are % change this month, or null).
  Future<Map<String, dynamic>> getDriverDashboardSummary({
    required String accessToken,
  }) async {
    developer.log('GET /api/trips/dashboard-summary', name: 'SSK.API');
    return _request(
      () => _dio.get<Map<String, dynamic>>(
        '/api/trips/dashboard-summary',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> getTrips({
    required String accessToken,
    String? status,
    String? truckId,
    String? driverId,
    int page = 1,
    int limit = 100,
  }) async {
    developer.log(
      'GET /api/trips status=$status truckId=$truckId driverId=$driverId page=$page limit=$limit',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.get<Map<String, dynamic>>(
        '/api/trips',
        queryParameters: {
          if (status != null && status.isNotEmpty) 'status': status,
          if (truckId != null && truckId.isNotEmpty) 'truckId': truckId,
          if (driverId != null && driverId.isNotEmpty) 'driverId': driverId,
          'page': page,
          'limit': limit,
        },
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> getDriverTruck({
    required String accessToken,
  }) async {
    developer.log('GET /api/vehicles/drivers/me/truck', name: 'SSK.API');
    return _request(
      () => _dio.get<Map<String, dynamic>>(
        '/api/vehicles/drivers/me/truck',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> updateDriverTruckMode({
    required String accessToken,
    required bool partTruckMode,
  }) async {
    developer.log(
      'PATCH /api/vehicles/drivers/me/truck-mode part_truck_mode=$partTruckMode',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.patch<Map<String, dynamic>>(
        '/api/vehicles/drivers/me/truck-mode',
        data: {'part_truck_mode': partTruckMode},
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> updateDriverAcceptingLoads({
    required String accessToken,
    required bool acceptingLoads,
  }) async {
    developer.log(
      'PATCH /api/vehicles/drivers/me/accepting-loads accepting_loads=$acceptingLoads',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.patch<Map<String, dynamic>>(
        '/api/vehicles/drivers/me/accepting-loads',
        data: {'accepting_loads': acceptingLoads},
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> getBookings({
    required String accessToken,
    String? status,
    int page = 1,
    int limit = 10,
  }) async {
    developer.log(
      'GET /api/bookings status=$status page=$page limit=$limit',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.get<Map<String, dynamic>>(
        '/api/bookings',
        queryParameters: {
          if (status != null && status.isNotEmpty) 'status': status,
          'page': page,
          'limit': limit,
        },
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> getBookingOffers({
    required String accessToken,
    required String bookingId,
  }) async {
    developer.log('GET /api/bookings/$bookingId/offers', name: 'SSK.API');
    return _request(
      () => _dio.get<Map<String, dynamic>>(
        '/api/bookings/$bookingId/offers',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> getEligibleBrokers({
    required String accessToken,
    String? city,
  }) async {
    developer.log(
      'GET /api/bookings/eligible-brokers city=$city',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.get<Map<String, dynamic>>(
        '/api/bookings/eligible-brokers',
        queryParameters: {if (city != null && city.isNotEmpty) 'city': city},
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> getNearbyTrucks({
    required String accessToken,
    required double pickupLat,
    required double pickupLng,
    String? truckCategory,
    String? capacity,
    String? bodyType,
    double? radiusKm,
    int page = 1,
    int limit = 20,
  }) async {
    developer.log(
      'GET /api/vehicles/trucks/nearby pickupLat=$pickupLat pickupLng=$pickupLng truckCategory=$truckCategory capacity=$capacity bodyType=$bodyType radiusKm=$radiusKm page=$page limit=$limit',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.get<Map<String, dynamic>>(
        '/api/vehicles/trucks/nearby',
        queryParameters: {
          'pickup_lat': pickupLat,
          'pickup_lng': pickupLng,
          if (truckCategory?.isNotEmpty ?? false)
            'truck_category': truckCategory,
          if (capacity?.isNotEmpty ?? false) 'capacity': capacity,
          if (bodyType?.isNotEmpty ?? false) 'body_type': bodyType,
          if (radiusKm?.isFinite ?? false) 'radius_km': radiusKm,
          'page': page,
          'limit': limit,
        },
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> createBooking({
    required String accessToken,
    required Map<String, dynamic> booking,
    String? idempotencyKey,
  }) async {
    developer.log(
      'POST /api/bookings keys=${booking.keys.join(',')} idempotencyKeySet=${idempotencyKey?.isNotEmpty ?? false}',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.post<Map<String, dynamic>>(
        '/api/bookings',
        data: booking,
        options: Options(
          headers: {
            'Authorization': 'Bearer $accessToken',
            if (idempotencyKey?.isNotEmpty ?? false)
              'Idempotency-Key': idempotencyKey,
          },
        ),
      ),
    );
  }

  /// Returns billing parties previously used by the signed-in client.
  Future<Map<String, dynamic>> getBillingParties({
    required String accessToken,
  }) async {
    developer.log('GET /api/billing-parties', name: 'SSK.API');
    return _request(
      () => _dio.get<Map<String, dynamic>>(
        '/api/billing-parties',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> getDistanceEstimate({
    required String accessToken,
    required String pickup,
    required String drop,
  }) async {
    developer.log(
      'POST /api/config/distance pickup=$pickup drop=$drop',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.post<Map<String, dynamic>>(
        '/api/config/distance',
        data: {'pickup': pickup, 'drop': drop},
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> estimatePricing({
    required String accessToken,
    required Map<String, dynamic> payload,
  }) async {
    developer.log(
      'POST /api/bookings/quote keys=${payload.keys.join(',')}',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.post<Map<String, dynamic>>(
        '/api/bookings/quote',
        data: payload,
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> createTruck({
    required String accessToken,
    required Map<String, dynamic> truck,
  }) async {
    developer.log(
      'POST /api/vehicles/trucks keys=${truck.keys.join(',')}',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.post<Map<String, dynamic>>(
        '/api/vehicles/trucks',
        data: truck,
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> createDriverRegistration({
    required String accessToken,
    required Map<String, dynamic> driver,
  }) async {
    developer.log(
      'POST /api/vehicles/drivers/register keys=${driver.keys.join(',')}',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.post<Map<String, dynamic>>(
        '/api/vehicles/drivers/register',
        data: driver,
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> createDriverProfile({
    required String accessToken,
    required Map<String, dynamic> driver,
  }) async {
    developer.log(
      'POST /api/vehicles/drivers keys=${driver.keys.join(',')}',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.post<Map<String, dynamic>>(
        '/api/vehicles/drivers',
        data: driver,
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> getDriverById({
    required String accessToken,
    required String id,
  }) async {
    developer.log('GET /api/vehicles/drivers/$id', name: 'SSK.API');
    return _request(
      () => _dio.get<Map<String, dynamic>>(
        '/api/vehicles/drivers/$id',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> deleteDriver({
    required String accessToken,
    required String id,
  }) async {
    developer.log('DELETE /api/vehicles/drivers/$id', name: 'SSK.API');
    return _request(
      () => _dio.delete<Map<String, dynamic>>(
        '/api/vehicles/drivers/$id',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> updateDriverProfile({
    required String accessToken,
    required String id,
    required Map<String, dynamic> driver,
  }) async {
    developer.log(
      'PATCH /api/vehicles/drivers/$id keys=${driver.keys.join(',')}',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.patch<Map<String, dynamic>>(
        '/api/vehicles/drivers/$id',
        data: driver,
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> getDrivers({
    required String accessToken,
    String? status,
    int page = 1,
    int limit = 10,
  }) async {
    developer.log(
      'GET /api/vehicles/drivers status=$status page=$page limit=$limit',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.get<Map<String, dynamic>>(
        '/api/vehicles/drivers',
        queryParameters: {
          if (status != null && status.isNotEmpty) 'status': status,
          'page': page,
          'limit': limit,
          '_ts': DateTime.now().millisecondsSinceEpoch,
        },
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> updateTruck({
    required String accessToken,
    required String id,
    required Map<String, dynamic> truck,
  }) async {
    developer.log(
      'PATCH /api/vehicles/trucks/$id keys=${truck.keys.join(',')}',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.patch<Map<String, dynamic>>(
        '/api/vehicles/trucks/$id',
        data: truck,
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> getTruckById({
    required String accessToken,
    required String id,
  }) async {
    developer.log('GET /api/vehicles/trucks/$id', name: 'SSK.API');
    return _request(
      () => _dio.get<Map<String, dynamic>>(
        '/api/vehicles/trucks/$id',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> deleteTruck({
    required String accessToken,
    required String id,
  }) async {
    developer.log('DELETE /api/vehicles/trucks/$id', name: 'SSK.API');
    return _request(
      () => _dio.delete<Map<String, dynamic>>(
        '/api/vehicles/trucks/$id',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> assignDriverToTruck({
    required String accessToken,
    required String truckId,
    required String driverId,
  }) async {
    developer.log(
      'POST /api/vehicles/trucks/$truckId/assign-driver driverId=$driverId',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.post<Map<String, dynamic>>(
        '/api/vehicles/trucks/$truckId/assign-driver',
        data: {'driver_id': driverId},
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  /// Ends every active session for a driver stuck unable to log in (e.g. app
  /// killed without logout — the backend allows one active driver session).
  /// Broker-scoped counterpart of the admin force-logout (web parity:
  /// `broker/Drivers.jsx` `handleResetSession`).
  Future<Map<String, dynamic>> forceLogoutDriver({
    required String accessToken,
    required String id,
  }) async {
    developer.log(
      'POST /api/vehicles/drivers/$id/force-logout',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.post<Map<String, dynamic>>(
        '/api/vehicles/drivers/$id/force-logout',
        data: const <String, dynamic>{},
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> declineJobRequest({
    required String accessToken,
    required String id,
  }) async {
    developer.log('PATCH /api/jobs/requests/$id/decline', name: 'SSK.API');
    return _request(
      () => _dio.patch<Map<String, dynamic>>(
        '/api/jobs/requests/$id/decline',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> counterJobRequest({
    required String accessToken,
    required String id,
    required num amount,
    String? note,
  }) async {
    developer.log(
      'PATCH /api/jobs/requests/$id/counter amount=$amount noteSet=${note != null && note.isNotEmpty}',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.patch<Map<String, dynamic>>(
        '/api/jobs/requests/$id/counter',
        data: {
          'amount': amount,
          if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
        },
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> acceptJobRequest({
    required String accessToken,
    required String id,
  }) async {
    developer.log('PATCH /api/jobs/requests/$id/accept', name: 'SSK.API');
    return _request(
      () => _dio.patch<Map<String, dynamic>>(
        '/api/jobs/requests/$id/accept',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> assignDriverToJob({
    required String accessToken,
    required String id,
    required String driverId,
    required String truckId,
    String? reason,
  }) async {
    developer.log(
      'POST /api/jobs/$id/assign-driver driverId=$driverId truckId=$truckId',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.post<Map<String, dynamic>>(
        '/api/jobs/$id/assign-driver',
        data: {
          'driverId': driverId,
          'truckId': truckId,
          if (reason?.trim().isNotEmpty ?? false) 'reason': reason!.trim(),
        },
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> getBookingReassignmentHistory({
    required String accessToken,
    required String bookingId,
  }) async {
    developer.log(
      'GET /api/bookings/$bookingId/reassignment-history',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.get<Map<String, dynamic>>(
        '/api/bookings/$bookingId/reassignment-history',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> getJobRequests({
    required String accessToken,
    int page = 1,
    int limit = 10,
  }) async {
    developer.log(
      'GET /api/jobs/requests page=$page limit=$limit',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.get<Map<String, dynamic>>(
        '/api/jobs/requests',
        queryParameters: {'page': page, 'limit': limit},
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> clientAcceptCounterOffer({
    required String accessToken,
    required String id,
  }) async {
    developer.log(
      'PATCH /api/jobs/requests/$id/client-accept',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.patch<Map<String, dynamic>>(
        '/api/jobs/requests/$id/client-accept',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> clientRejectCounterOffer({
    required String accessToken,
    required String id,
  }) async {
    developer.log(
      'PATCH /api/jobs/requests/$id/client-reject',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.patch<Map<String, dynamic>>(
        '/api/jobs/requests/$id/client-reject',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> clientCounterOffer({
    required String accessToken,
    required String id,
    required num amount,
    String? note,
  }) async {
    developer.log(
      'PATCH /api/jobs/requests/$id/client-counter amount=$amount noteSet=${note != null && note.isNotEmpty}',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.patch<Map<String, dynamic>>(
        '/api/jobs/requests/$id/client-counter',
        data: {
          'amount': amount,
          if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
        },
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> getTrucks({
    required String accessToken,
    String? status,
    int page = 1,
    int limit = 10,
  }) async {
    developer.log(
      'GET /api/vehicles/trucks status=$status page=$page limit=$limit',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.get<Map<String, dynamic>>(
        '/api/vehicles/trucks',
        queryParameters: {
          if (status != null && status.isNotEmpty) 'status': status,
          'page': page,
          'limit': limit,
          '_ts': DateTime.now().millisecondsSinceEpoch,
        },
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> getTruckByFilterLookup({
    required String accessToken,
    required String phone,
  }) async {
    developer.log(
      'GET /api/vehicles/drivers/lookup phone=$phone',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.get<Map<String, dynamic>>(
        '/api/vehicles/drivers/lookup',
        queryParameters: {'phone': phone},
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> cancelBooking({
    required String accessToken,
    required String id,
    required String reason,
  }) async {
    developer.log(
      'PATCH /api/bookings/$id/cancel reasonLength=${reason.trim().length}',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.patch<Map<String, dynamic>>(
        '/api/bookings/$id/cancel',
        data: {'reason': reason},
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  /// Web parity (FindTruckSearch.jsx "Search Again"): re-notifies nearby
  /// drivers server-side — a driver who declined the first round becomes a
  /// legitimate candidate again. Refresh the request list right after so a
  /// re-notified driver's fresh 'pending' row shows up immediately.
  Future<Map<String, dynamic>> rebroadcastBooking({
    required String accessToken,
    required String bookingId,
  }) async {
    developer.log(
      'PATCH /api/bookings/$bookingId/rebroadcast',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.patch<Map<String, dynamic>>(
        '/api/bookings/$bookingId/rebroadcast',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> reportTripIssue({
    required String accessToken,
    required String tripId,
    required String reason,
    required String notes,
  }) async {
    developer.log(
      'POST /api/trips/$tripId/report-issue reason=$reason notesLength=${notes.length}',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.post<Map<String, dynamic>>(
        '/api/trips/$tripId/report-issue',
        data: {'reason': reason, 'notes': notes},
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> getTripIncidents({
    required String accessToken,
    required String tripId,
  }) async {
    developer.log('GET /api/trips/$tripId/incidents', name: 'SSK.API');
    return _request(
      () => _dio.get<Map<String, dynamic>>(
        '/api/trips/$tripId/incidents',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> updateTripIncidentMechanic({
    required String accessToken,
    required String tripId,
    required String incidentId,
    String? status,
    String? mechanicName,
    String? mechanicPhone,
    String? notes,
  }) async {
    developer.log(
      'PATCH /api/trips/$tripId/incidents/$incidentId/mechanic status=$status mechanicNameSet=${mechanicName != null && mechanicName.isNotEmpty}',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.patch<Map<String, dynamic>>(
        '/api/trips/$tripId/incidents/$incidentId/mechanic',
        data: {
          if (status != null && status.isNotEmpty) 'status': status,
          if (mechanicName != null && mechanicName.isNotEmpty)
            'mechanicName': mechanicName,
          if (mechanicPhone != null && mechanicPhone.isNotEmpty)
            'mechanicPhone': mechanicPhone,
          if (notes != null && notes.isNotEmpty) 'notes': notes,
        },
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  /// Driver-only: toggle the "Under Maintenance" overlay flag on an active
  /// trip. Never changes the trip's real status; turning it on notifies the
  /// client and every admin, turning it off notifies the client only.
  Future<Map<String, dynamic>> setTripMaintenance({
    required String accessToken,
    required String tripId,
    required bool underMaintenance,
  }) async {
    developer.log(
      'PATCH /api/trips/$tripId/maintenance under_maintenance=$underMaintenance',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.patch<Map<String, dynamic>>(
        '/api/trips/$tripId/maintenance',
        data: {'under_maintenance': underMaintenance},
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  /// Google Places-backed repair workshop search around a point.
  /// Allowed for driver (and admin/staff). 503 when the server has no
  /// Places provider configured; rate-limited to 10/min per caller.
  Future<Map<String, dynamic>> getNearbyMechanics({
    required String accessToken,
    required double latitude,
    required double longitude,
    int? radiusKm,
    String? category,
  }) async {
    developer.log(
      'GET /api/mechanics/nearby radius_km=$radiusKm category=$category',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.get<Map<String, dynamic>>(
        '/api/mechanics/nearby',
        queryParameters: {
          'latitude': latitude,
          'longitude': longitude,
          'radius_km': ?radiusKm,
          if (category != null && category.isNotEmpty) 'category': category,
        },
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> resolveTripIncident({
    required String accessToken,
    required String tripId,
    required String incidentId,
  }) async {
    developer.log(
      'PATCH /api/trips/$tripId/incidents/$incidentId/resolve',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.patch<Map<String, dynamic>>(
        '/api/trips/$tripId/incidents/$incidentId/resolve',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> uploadTripPod({
    required String accessToken,
    required String tripId,
    required List<MultipartFile> files,
  }) async {
    developer.log(
      'POST /api/trips/$tripId/pod files=${files.length}',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.post<Map<String, dynamic>>(
        '/api/trips/$tripId/pod',
        data: FormData.fromMap({'files': files}),
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  /// Client approves the driver's proof of delivery. Mirrors the web client
  /// (`BookingDetail.jsx` handleVerifyPod): only meaningful while the trip's
  /// `podStatus` is `pending_verification`. The driver can only close the
  /// trip (`PATCH status=completed`) once this has happened.
  Future<Map<String, dynamic>> verifyTripPod({
    required String accessToken,
    required String tripId,
  }) async {
    developer.log('PATCH /api/trips/$tripId/pod/verify', name: 'SSK.API');
    return _request(
      () => _dio.patch<Map<String, dynamic>>(
        '/api/trips/$tripId/pod/verify',
        data: const <String, dynamic>{},
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  /// Client rejects the driver's proof of delivery and asks for a re-upload.
  /// Mirrors the web client (`BookingDetail.jsx` handleRejectPod +
  /// `RejectPodSheet.jsx`): `reason` is shown to the driver.
  Future<Map<String, dynamic>> rejectTripPod({
    required String accessToken,
    required String tripId,
    required String reason,
  }) async {
    developer.log('PATCH /api/trips/$tripId/pod/reject', name: 'SSK.API');
    return _request(
      () => _dio.patch<Map<String, dynamic>>(
        '/api/trips/$tripId/pod/reject',
        data: {'reason': reason},
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> uploadDriverPaymentQr({
    required String accessToken,
    required String filePath,
  }) async {
    final filename = filePath.split(RegExp(r'[\\/]+')).last;
    developer.log(
      'POST /api/vehicles/drivers/me/payment-qr file=$filename',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.post<Map<String, dynamic>>(
        '/api/vehicles/drivers/me/payment-qr',
        data: FormData.fromMap({
          'file': MultipartFile.fromFileSync(filePath, filename: filename),
        }),
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  /// Driver's own UPI ID for collections (web parity:
  /// `driver/Profile.jsx` — `GET /api/vehicles/drivers/me/upi-id`).
  Future<Map<String, dynamic>> getDriverUpiId({
    required String accessToken,
  }) async {
    developer.log('GET /api/vehicles/drivers/me/upi-id', name: 'SSK.API');
    return _request(
      () => _dio.get<Map<String, dynamic>>(
        '/api/vehicles/drivers/me/upi-id',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  /// Saves the driver's own UPI ID (web parity: `PATCH .../me/upi-id`).
  Future<Map<String, dynamic>> updateDriverUpiId({
    required String accessToken,
    required String upiId,
  }) async {
    developer.log('PATCH /api/vehicles/drivers/me/upi-id', name: 'SSK.API');
    return _request(
      () => _dio.patch<Map<String, dynamic>>(
        '/api/vehicles/drivers/me/upi-id',
        data: {'upi_id': upiId},
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  /// Driver's uploaded collection QR code URL (web parity:
  /// `GET /api/vehicles/drivers/me/qr-code`).
  Future<Map<String, dynamic>> getDriverQrCode({
    required String accessToken,
  }) async {
    developer.log('GET /api/vehicles/drivers/me/qr-code', name: 'SSK.API');
    return _request(
      () => _dio.get<Map<String, dynamic>>(
        '/api/vehicles/drivers/me/qr-code',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  /// Uploads the driver's collection QR code (web parity:
  /// `POST /api/vehicles/drivers/me/qr-code` with a `file` field).
  Future<Map<String, dynamic>> uploadDriverQrCode({
    required String accessToken,
    required String filePath,
  }) async {
    final filename = filePath.split(RegExp(r'[\\/]+')).last;
    developer.log(
      'POST /api/vehicles/drivers/me/qr-code file=$filename',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.post<Map<String, dynamic>>(
        '/api/vehicles/drivers/me/qr-code',
        data: FormData.fromMap({
          'file': MultipartFile.fromFileSync(filePath, filename: filename),
        }),
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  /// Removes the driver's collection QR code (web parity:
  /// `DELETE /api/vehicles/drivers/me/qr-code`).
  Future<Map<String, dynamic>> deleteDriverQrCode({
    required String accessToken,
  }) async {
    developer.log('DELETE /api/vehicles/drivers/me/qr-code', name: 'SSK.API');
    return _request(
      () => _dio.delete<Map<String, dynamic>>(
        '/api/vehicles/drivers/me/qr-code',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> collectTripPayment({
    required String accessToken,
    required String tripId,
    required String mode,
  }) async {
    developer.log(
      'PATCH /api/trips/$tripId/collect-payment mode=$mode',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.patch<Map<String, dynamic>>(
        '/api/trips/$tripId/collect-payment',
        data: {'mode': mode},
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  /// Driver backs out of an assigned trip before starting it (web
  /// `MyTrip.jsx` handleDeclineTrip parity: `POST /api/trips/:id/decline`
  /// with a null body). Only valid while the trip is still `confirmed`;
  /// frees the driver/truck for broker reassignment.
  Future<Map<String, dynamic>> declineTrip({
    required String accessToken,
    required String tripId,
  }) async {
    developer.log('POST /api/trips/$tripId/decline', name: 'SSK.API');
    return _request(
      () => _dio.post<Map<String, dynamic>>(
        '/api/trips/$tripId/decline',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> createTripPaymentQr({
    required String accessToken,
    required String tripId,
  }) async {
    developer.log(
      'POST /api/trips/$tripId/collect-payment/qr',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.post<Map<String, dynamic>>(
        '/api/trips/$tripId/collect-payment/qr',
        data: const <String, dynamic>{},
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> getTripPaymentQrStatus({
    required String accessToken,
    required String tripId,
  }) async {
    developer.log(
      'GET /api/trips/$tripId/collect-payment/qr/status',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.get<Map<String, dynamic>>(
        '/api/trips/$tripId/collect-payment/qr/status',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> updateTripStatus({
    required String accessToken,
    required String tripId,
    required String status,
    String? pickupOtp,

    /// Only for `picked_up`, and only when the trip's `ewayBillNumber` is
    /// still null (client didn't supply one at booking). Omitting it then
    /// gets a 409 with `errors.code == EWAY_BILL_REQUIRED`.
    String? ewayBillNumber,
  }) async {
    developer.log(
      'PATCH /api/trips/$tripId/status status=$status',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.patch<Map<String, dynamic>>(
        '/api/trips/$tripId/status',
        data: {
          'status': status,
          ...(pickupOtp != null
              ? {'pickup_otp': pickupOtp}
              : const <String, dynamic>{}),
          ...(ewayBillNumber != null && ewayBillNumber.trim().isNotEmpty
              ? {'eway_bill_number': ewayBillNumber.trim()}
              : const <String, dynamic>{}),
        },
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> completeTripStop({
    required String accessToken,
    required String tripId,
    required int index,
  }) async {
    developer.log(
      'PATCH /api/trips/$tripId/stops/$index/complete',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.patch<Map<String, dynamic>>(
        '/api/trips/$tripId/stops/$index/complete',
        data: const <String, dynamic>{},
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> completeTrip({
    required String accessToken,
    required String tripId,
  }) async {
    developer.log(
      'PATCH /api/trips/$tripId/status status=completed',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.patch<Map<String, dynamic>>(
        '/api/trips/$tripId/status',
        data: {'status': 'completed'},
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  /// Tells the server the driver went available/offline. Best-effort:
  /// callers must not block UI on it. Only `available`/`offline` are
  /// accepted — `on_trip` is managed by the trip flow. Returns 409 while a
  /// trip is active (status locked to the trip).
  Future<Map<String, dynamic>> updateDriverStatus({
    required String accessToken,
    required String status,
  }) async {
    developer.log(
      'PATCH /api/vehicles/drivers/me/status status=$status',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.patch<Map<String, dynamic>>(
        '/api/vehicles/drivers/me/status',
        data: {'status': status},
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> updateDriverLocation({
    required String accessToken,
    required double lat,
    required double lng,
  }) async {
    developer.log(
      'PATCH /api/vehicles/drivers/me/location lat=$lat lng=$lng',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.patch<Map<String, dynamic>>(
        '/api/vehicles/drivers/me/location',
        data: {'lat': lat, 'lng': lng},
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> updateTripLocation({
    required String accessToken,
    required String tripId,
    required double lat,
    required double lng,
  }) async {
    developer.log(
      'PATCH /api/trips/$tripId/location lat=$lat lng=$lng',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.patch<Map<String, dynamic>>(
        '/api/trips/$tripId/location',
        data: {'lat': lat, 'lng': lng},
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> updateProfile({
    required String accessToken,
    required String name,
    required String email,
    String? phone,
    String? profileImage,
    String? address,
  }) async {
    developer.log(
      'PATCH /api/users/profile name=$name email=$email phoneSet=${phone != null && phone.isNotEmpty} profileImageSet=${profileImage != null && profileImage.isNotEmpty} addressSet=${address != null && address.isNotEmpty}',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.patch<Map<String, dynamic>>(
        '/api/users/profile',
        data: {
          'name': name,
          'email': email,
          if (phone != null && phone.isNotEmpty) 'phone': phone,
          if (profileImage != null && profileImage.isNotEmpty)
            'profile_image': profileImage,
          ...address == null
              ? const <String, dynamic>{}
              : <String, dynamic>{'address': address},
        },
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> changePassword({
    required String accessToken,
    required String currentPassword,
    required String newPassword,
  }) async {
    developer.log(
      'PATCH /api/users/change-password currentPasswordLength=${currentPassword.length} newPasswordLength=${newPassword.length}',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.patch<Map<String, dynamic>>(
        '/api/users/change-password',
        data: {
          'current_password': currentPassword,
          'new_password': newPassword,
        },
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> submitBrokerKyc({
    required String accessToken,
    required Map<String, dynamic> documents,
  }) async {
    developer.log(
      'POST /api/kyc/broker documents=${documents.keys.join(',')}',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.post<Map<String, dynamic>>(
        '/api/kyc/broker',
        data: {'documents': documents},
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> submitDriverKyc({
    required String accessToken,
    required Map<String, dynamic> documents,
  }) async {
    developer.log(
      'POST /api/kyc/driver documents=${documents.keys.join(',')}',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.post<Map<String, dynamic>>(
        '/api/kyc/driver',
        data: {'documents': documents},
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> verifyPan({
    required String accessToken,
    required String pan,
    String? name,
  }) async {
    developer.log('POST /api/kyc/verify/pan', name: 'SSK.API');
    return _request(
      () => _dio.post<Map<String, dynamic>>(
        '/api/kyc/verify/pan',
        data: {
          'pan': pan,
          if (name != null && name.trim().isNotEmpty) 'name': name.trim(),
        },
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> verifyDrivingLicense({
    required String accessToken,
    required String dlNumber,
    required String dob,
  }) async {
    developer.log('POST /api/kyc/verify/driving-license', name: 'SSK.API');
    return _request(
      () => _dio.post<Map<String, dynamic>>(
        '/api/kyc/verify/driving-license',
        data: {'dl_number': dlNumber, 'dob': dob},
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  /// GST verification (Cashfree VRS) — the one check with no DigiLocker
  /// document, always a manual GSTIN lookup. `success: true` with
  /// `data.status: "failed"` is a normal outcome, not an error.
  Future<Map<String, dynamic>> verifyGst({
    required String accessToken,
    required String gstin,
  }) async {
    developer.log(
      'POST /api/kyc/verify/gst gstinLength=${gstin.length}',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.post<Map<String, dynamic>>(
        '/api/kyc/verify/gst',
        data: {'gstin': gstin},
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> startDigilockerVerification({
    required String accessToken,
    required String redirectUrl,
  }) async {
    developer.log('POST /api/kyc/verify/digilocker/start', name: 'SSK.API');
    return _request(
      () => _dio.post<Map<String, dynamic>>(
        '/api/kyc/verify/digilocker/start',
        data: {'redirect_url': redirectUrl},
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> getDigilockerStatus({
    required String accessToken,
    required String verificationId,
  }) async {
    developer.log('GET /api/kyc/verify/digilocker/status', name: 'SSK.API');
    return _request(
      () => _dio.get<Map<String, dynamic>>(
        '/api/kyc/verify/digilocker/status',
        queryParameters: {'verification_id': verificationId},
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> sendAadhaarOtp({
    required String accessToken,
    required String aadhaarNumber,
  }) async {
    developer.log('POST /api/kyc/verify/aadhaar/send-otp', name: 'SSK.API');
    return _request(
      () => _dio.post<Map<String, dynamic>>(
        '/api/kyc/verify/aadhaar/send-otp',
        data: {'aadhaar_number': aadhaarNumber},
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> verifyAadhaarOtp({
    required String accessToken,
    required String refId,
    required String otp,
  }) async {
    developer.log('POST /api/kyc/verify/aadhaar/verify-otp', name: 'SSK.API');
    return _request(
      () => _dio.post<Map<String, dynamic>>(
        '/api/kyc/verify/aadhaar/verify-otp',
        data: {'ref_id': refId, 'otp': otp},
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> uploadBrokerKycDocument({
    required String accessToken,
    required String documentKey,
    required String filePath,
  }) async {
    final filename = filePath.split(RegExp(r'[\\/]+')).last;
    developer.log(
      'POST /api/kyc/documents/upload documentKey=$documentKey file=$filename',
      name: 'SSK.API',
    );
    return _request(
      () => _dio.post<Map<String, dynamic>>(
        '/api/kyc/documents/upload',
        data: FormData.fromMap({
          'file': MultipartFile.fromFileSync(filePath, filename: filename),
          'document_key': documentKey,
        }),
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> getBrokerKycStatus({
    required String accessToken,
  }) async {
    return _request(
      () => _dio.get<Map<String, dynamic>>(
        '/api/kyc/status',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> getKycStatus({
    required String accessToken,
  }) async {
    return _request(
      () => _dio.get<Map<String, dynamic>>(
        '/api/kyc/status',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> getKycStatusForUser({
    required String accessToken,
    required String userId,
  }) async {
    developer.log('GET /api/kyc/$userId', name: 'SSK.API');
    return _request(
      () => _dio.get<Map<String, dynamic>>(
        '/api/kyc/$userId',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> getBrokerKycDocuments({
    required String accessToken,
  }) async {
    return _request(
      () => _dio.get<Map<String, dynamic>>(
        '/api/kyc/documents',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> getBrokerAnalytics({
    required String accessToken,
  }) async {
    developer.log('GET /api/analytics/broker', name: 'SSK.API');
    return _request(
      () => _dio.get<Map<String, dynamic>>(
        '/api/analytics/broker',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      ),
    );
  }

  Future<Map<String, dynamic>> _request(
    Future<Response<Map<String, dynamic>>> Function() call,
  ) async {
    try {
      final response = await call();
      developer.log(
        'Request succeeded status=${response.statusCode} path=${response.requestOptions.path}',
        name: 'SSK.API',
      );
      return response.data ?? <String, dynamic>{};
    } on DioException catch (error) {
      developer.log(
        'Request failed status=${error.response?.statusCode} path=${error.requestOptions.path} data=${error.response?.data}',
        name: 'SSK.API',
      );
      if (error.response?.statusCode == 401 &&
          !_isAuthEndpoint(error.requestOptions.path)) {
        // Fire-and-forget: a 401 here means the session died server-side
        // (reset/expired). The app subscriber force-logs-out + reroutes,
        // passing the server's message along for the login screen.
        if (!_unauthorizedController.isClosed) {
          String? message;
          try {
            message = _extractMessage(error);
          } catch (_) {
            message = null;
          }
          _unauthorizedController.add(message);
        }
      }
      throw ApiException(
        _extractMessage(error),
        statusCode: error.response?.statusCode,
        code: _extractErrorCode(error.response?.data),
      );
    }
  }

  /// The body's `errors.code` (or `data.code`) value when the server sends a
  /// single-error map shape (`{"errors": {"code": "PINCODE_REQUIRED"}}`,
  /// `{"data": {"code": "PHONE_VERIFICATION_INVALID"}}`) rather than the 422
  /// field-error list. Lets callers branch on business error codes without
  /// string-matching messages (web `response?.errors?.code` parity).
  String? _extractErrorCode(Object? responseData) {
    if (responseData is! Map<String, dynamic>) {
      return null;
    }
    for (final key in const ['errors', 'data']) {
      final container = responseData[key];
      if (container is Map<String, dynamic>) {
        final code = container['code']?.toString().trim();
        if (code != null && code.isNotEmpty && code.toLowerCase() != 'null') {
          return code;
        }
      }
    }
    return null;
  }

  String _extractMessage(DioException error) {
    final responseData = error.response?.data;
    if (responseData is Map<String, dynamic>) {
      // Validation (422): the top-level message is just "Validation failed" —
      // the useful text lives in errors[].msg, joined the way the web app
      // shows it. Prefer it whenever the top-level message is generic.
      final errors = responseData['errors'];
      if (errors is List && errors.isNotEmpty) {
        final parts = <String>[];
        for (final entry in errors) {
          if (entry is Map) {
            final text = (entry['msg'] ?? entry['message'])?.toString().trim();
            if (text != null && text.isNotEmpty) parts.add(text);
          } else if (entry != null) {
            final text = entry.toString().trim();
            if (text.isNotEmpty) parts.add(text);
          }
        }
        if (parts.isNotEmpty) {
          final message = responseData['message']?.toString().trim() ?? '';
          if (message.isEmpty || message.toLowerCase() == 'validation failed') {
            return parts.join('; ');
          }
          return message;
        }
      }
      final message = responseData['message'];
      if (message != null) {
        return message.toString();
      }
    }
    if (responseData != null) {
      return responseData.toString();
    }
    return error.message ?? 'Request failed';
  }
}

final apiClientProvider = Provider<SskApiClient>((ref) {
  return SskApiClient(ref.watch(dioProvider));
});
