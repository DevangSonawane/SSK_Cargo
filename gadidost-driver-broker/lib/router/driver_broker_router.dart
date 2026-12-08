import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:gadidost_core/providers/app_providers.dart';
import 'package:gadidost_core/theme/app_theme.dart';
import 'package:gadidost_core/kyc/digilocker_return.dart';
import 'package:gadidost_core/features/auth/presentation/screens/change_password_screen.dart';
import 'package:gadidost_core/features/auth/presentation/screens/delete_account_screen.dart';
import 'package:gadidost_core/features/auth/presentation/screens/manage_account_screen.dart';
import 'package:gadidost_core/features/auth/presentation/screens/login_screen.dart';
import 'package:gadidost_core/features/auth/presentation/screens/phone_otp_login_screen.dart';
import 'package:gadidost_core/features/auth/presentation/screens/role_login_screen.dart';
import 'package:gadidost_core/features/auth/presentation/screens/signup_screen.dart';
import 'package:gadidost_driver_broker/features/gps_tracking/presentation/screens/gps_dashboard_screen.dart';
import 'package:gadidost_driver_broker/features/gps_tracking/presentation/screens/gps_geofences_screen.dart';
import 'package:gadidost_driver_broker/features/gps_tracking/presentation/screens/gps_fleet_map_screen.dart';
import 'package:gadidost_driver_broker/features/gps_tracking/presentation/screens/gps_vehicle_map_screen.dart';
import 'package:gadidost_driver_broker/features/gps_tracking/presentation/screens/gps_reports_screen.dart';
import 'package:gadidost_driver_broker/features/gps_tracking/presentation/screens/gps_profile_screen.dart';
import 'package:gadidost_driver_broker/features/gps_tracking/presentation/screens/gps_wallet_billing_screen.dart';
import 'package:gadidost_driver_broker/features/gps_tracking/presentation/screens/gps_vehicles_screen.dart';
import 'package:gadidost_driver_broker/features/broker/presentation/screens/add_driver_screen.dart';
import 'package:gadidost_driver_broker/features/broker/presentation/screens/add_truck_screen.dart';
import 'package:gadidost_driver_broker/features/broker/presentation/screens/broker_active_jobs_screen.dart';
import 'package:gadidost_driver_broker/features/broker/presentation/screens/broker_history_detail_screen.dart';
import 'package:gadidost_driver_broker/features/broker/presentation/screens/broker_history_screen.dart';
import 'package:gadidost_driver_broker/features/broker/presentation/screens/broker_notifications_screen.dart';
import 'package:gadidost_driver_broker/features/broker/presentation/screens/broker_home_screen.dart';
import 'package:gadidost_driver_broker/features/broker/presentation/screens/broker_help_support_screen.dart';
import 'package:gadidost_driver_broker/features/broker/presentation/screens/broker_driver_requests_screen.dart';
import 'package:gadidost_driver_broker/features/broker/presentation/screens/broker_earnings_screen.dart';
import 'package:gadidost_driver_broker/features/broker/presentation/screens/broker_request_detail_screen.dart';
import 'package:gadidost_driver_broker/features/broker/presentation/screens/broker_settings_screen.dart';
import 'package:gadidost_driver_broker/features/broker/presentation/screens/broker_invoices_screen.dart';
import 'package:gadidost_driver_broker/features/broker/presentation/screens/broker_settlements_screen.dart';
import 'package:gadidost_driver_broker/features/broker/presentation/screens/broker_analytics_screen.dart';
import 'package:gadidost_driver_broker/features/broker/presentation/screens/broker_profile_screen.dart';
import 'package:gadidost_driver_broker/features/broker/presentation/screens/broker_kyc_registration_screen.dart';
import 'package:gadidost_driver_broker/features/broker/presentation/screens/broker_shell.dart';
import 'package:gadidost_driver_broker/features/broker/presentation/screens/broker_tracking_screen.dart';
import 'package:gadidost_driver_broker/features/broker/presentation/screens/broker_track_live_screen.dart';
import 'package:gadidost_driver_broker/features/broker/presentation/screens/broker_truck_assign_screen.dart';
import 'package:gadidost_driver_broker/features/broker/presentation/screens/broker_truck_history_screen.dart';
import 'package:gadidost_driver_broker/features/broker/presentation/screens/broker_truck_location_screen.dart';
import 'package:gadidost_driver_broker/features/broker/presentation/screens/broker_vehicles_screen.dart';
import 'package:gadidost_driver_broker/features/broker/presentation/screens/driver_detail_screen.dart';
import 'package:gadidost_driver_broker/features/broker/presentation/screens/broker_monthly_hiring_screen.dart';
import 'package:gadidost_driver_broker/features/driver/mechanics/driver_mechanics_screen.dart';
import 'package:gadidost_driver_broker/features/broker/presentation/screens/broker_monthly_hiring_form_screen.dart';
import 'package:gadidost_core/features/fleet/broker_flow_widgets.dart';
import 'package:gadidost_core/features/booking/data/client_booking_models.dart';
import 'package:gadidost_driver_broker/features/driver/presentation/screens/driver_home_screen.dart';
import 'package:gadidost_driver_broker/features/driver/presentation/screens/driver_earnings_screen.dart';
import 'package:gadidost_driver_broker/features/driver/presentation/screens/driver_all_earnings_screen.dart';
import 'package:gadidost_driver_broker/features/driver/presentation/screens/driver_delivery_details_screen.dart';
import 'package:gadidost_driver_broker/features/driver/presentation/screens/driver_delivery_history_details_screen.dart';
import 'package:gadidost_driver_broker/features/driver/presentation/screens/driver_payment_screen.dart';
import 'package:gadidost_driver_broker/features/driver/presentation/screens/driver_delivery_photo_upload_screen.dart';
import 'package:gadidost_driver_broker/features/driver/presentation/screens/driver_delivery_completion_flow_screen.dart';
import 'package:gadidost_driver_broker/features/driver/presentation/screens/driver_pod_waiting_screen.dart';
import 'package:gadidost_driver_broker/features/driver/presentation/screens/driver_thank_you_screen.dart';
import 'package:gadidost_driver_broker/features/driver/presentation/screens/driver_kyc_registration_screen.dart';
import 'package:gadidost_driver_broker/features/driver/presentation/screens/driver_notifications_screen.dart';
import 'package:gadidost_driver_broker/features/driver/presentation/screens/driver_profile_screen.dart';
import 'package:gadidost_driver_broker/features/driver/presentation/screens/driver_help_support_screen.dart';
import 'package:gadidost_driver_broker/features/driver/presentation/screens/driver_order_accepted_screen.dart';
import 'package:gadidost_driver_broker/features/driver/presentation/screens/driver_rider_screen.dart';
import 'package:gadidost_driver_broker/features/driver/presentation/screens/driver_shell.dart';
import 'package:gadidost_core/features/shared/presentation/screens/help_support_screen.dart';
import 'package:gadidost_core/features/shared/presentation/screens/legal_pages_screen.dart';
import 'package:gadidost_core/features/finance/client_finance_screens.dart';
import 'package:gadidost_core/features/booking/widgets/client_flow_widgets.dart';
import 'package:gadidost_core/features/chat/data/chat_models.dart';
import 'package:gadidost_core/features/chat/presentation/screens/chat_screens.dart';
import 'package:gadidost_core/features/splash/presentation/screens/splash_screen.dart';

BrokerDriver? _findBrokerDriver(List<BrokerDriver> drivers, String? id) {
  if (id == null || id.isEmpty) return null;
  for (final driver in drivers) {
    if (driver.id == id) return driver;
  }
  return null;
}

Widget _slideFadeTransition(
  BuildContext context,
  Animation<double> animation,
  Animation<double> secondaryAnimation,
  Widget child,
) {
  final curved = CurvedAnimation(
    parent: animation,
    curve: Curves.easeOutCubic,
    reverseCurve: Curves.easeInCubic,
  );
  return FadeTransition(
    opacity: curved,
    child: SlideTransition(
      position: Tween(
        begin: const Offset(0.12, 0),
        end: Offset.zero,
      ).animate(curved),
      child: child,
    ),
  );
}

Widget _lightFlow(Widget child) =>
    Theme(data: AppTheme.clientLight, child: child);

/// Driver screens use the client app's theme (Porter type scale, 8 radius
/// 48 high buttons) so both apps look the same.
Widget _driverFlow(Widget child) =>
    Theme(data: AppTheme.clientLight, child: child);

/// Routes of the Gadidost Partner app (drivers / lorry owners and brokers).
/// Client screens are not part of this app.
final driverBrokerRouterProvider = Provider<GoRouter>((ref) {
  final rootNavigatorKey = ref.read(rootNavigatorKeyProvider);
  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: '/splash',
    // DigiLocker's redirect (an App Link) reopens the app on
    // /kyc/digilocker/return?verification_id=… — not a screen. Swallow it so
    // the KYC screen underneath keeps its state, and let the DigiLocker card
    // resolve the session. On a cold start this falls back to /splash; the
    // card then picks the persisted session up when KYC is reopened.
    onEnter: (context, currentState, nextState, goRouter) {
      if (nextState.uri.path == kDigilockerReturnPath) {
        ref
            .read(digilockerReturnProvider.notifier)
            .state = DigilockerReturnEvent(
          verificationId: nextState.uri.queryParameters['verification_id'],
          at: DateTime.now(),
        );
        return const Block.stop();
      }
      return const Allow();
    },
    routes: [
      GoRoute(
        path: '/splash',
        pageBuilder: (context, state) =>
            const NoTransitionPage(child: SplashScreen()),
      ),
      GoRoute(
        path: '/login/otp',
        pageBuilder: (context, state) {
          final args = state.extra as PhoneOtpLoginArgs?;
          return CustomTransitionPage(
            key: state.pageKey,
            transitionDuration: const Duration(milliseconds: 380),
            child: _lightFlow(
              args == null
                  ? const RoleLoginScreen()
                  : PhoneOtpLoginScreen(
                      phone: args.phone,
                      expectedRole: args.role,
                    ),
            ),
            transitionsBuilder: _slideFadeTransition,
          );
        },
      ),
      GoRoute(
        path: '/role-login',
        pageBuilder: (context, state) =>
            const NoTransitionPage(child: RoleLoginScreen()),
      ),
      GoRoute(
        path: '/broker/login',
        pageBuilder: (context, state) => const NoTransitionPage(
          child: LoginScreen(expectedRole: AppRole.broker),
        ),
      ),
      GoRoute(
        path: '/driver/login',
        pageBuilder: (context, state) => const NoTransitionPage(
          child: LoginScreen(expectedRole: AppRole.driver),
        ),
      ),
      GoRoute(
        path: '/gps/dashboard',
        pageBuilder: (context, state) =>
            const NoTransitionPage(child: GpsDashboardScreen()),
      ),
      GoRoute(
        path: '/gps/maps',
        pageBuilder: (context, state) =>
            const NoTransitionPage(child: GpsFleetMapScreen()),
      ),
      GoRoute(
        path: '/gps/maps/:vehicleId',
        pageBuilder: (context, state) {
          final vehicleId = state.pathParameters['vehicleId'] ?? '';
          return NoTransitionPage(
            child: GpsVehicleMapScreen(vehicleId: vehicleId),
          );
        },
      ),
      GoRoute(
        path: '/gps/vehicles',
        pageBuilder: (context, state) =>
            const NoTransitionPage(child: GpsVehiclesScreen()),
      ),
      GoRoute(
        path: '/gps/reports',
        pageBuilder: (context, state) =>
            const NoTransitionPage(child: GpsReportsScreen()),
      ),
      GoRoute(
        path: '/gps/geofences',
        pageBuilder: (context, state) =>
            const NoTransitionPage(child: GpsGeofencesScreen()),
      ),
      GoRoute(
        path: '/gps/profile',
        pageBuilder: (context, state) =>
            const NoTransitionPage(child: GpsProfileScreen()),
      ),
      GoRoute(
        path: '/gps/wallet-billing',
        pageBuilder: (context, state) =>
            const NoTransitionPage(child: GpsWalletBillingScreen()),
      ),
      GoRoute(
        path: '/driver/help-support',
        pageBuilder: (context, state) => NoTransitionPage(
          child: _driverFlow(const DriverHelpSupportScreen()),
        ),
      ),
      GoRoute(
        path: '/driver/kyc-registration',
        pageBuilder: (context, state) => NoTransitionPage(
          child: _driverFlow(const DriverKycRegistrationScreen()),
        ),
      ),
      GoRoute(
        path: '/driver/request',
        pageBuilder: (context, state) => NoTransitionPage(
          child: _driverFlow(
            DriverOrderAcceptedScreen(initialRequest: state.extra),
          ),
        ),
      ),
      GoRoute(
        path: '/broker/driver-requests',
        pageBuilder: (context, state) => NoTransitionPage(
          child: _lightFlow(const BrokerDriverRequestsScreen()),
        ),
      ),
      GoRoute(
        path: '/driver/order-accepted',
        pageBuilder: (context, state) => NoTransitionPage(
          child: _driverFlow(
            DriverOrderAcceptedScreen(initialRequest: state.extra),
          ),
        ),
      ),
      GoRoute(
        path: '/driver/delivery-details/:tripId',
        pageBuilder: (context, state) {
          final tripId = state.pathParameters['tripId'] ?? '';
          return NoTransitionPage(
            child: _driverFlow(DriverDeliveryDetailsScreen(tripId: tripId)),
          );
        },
      ),
      GoRoute(
        path: '/driver/deliveries/:bookingId',
        pageBuilder: (context, state) {
          final bookingId = state.pathParameters['bookingId'] ?? '';
          final settlement = state.extra is BrokerSettlement
              ? state.extra as BrokerSettlement
              : null;
          return NoTransitionPage(
            child: _driverFlow(
              DriverDeliveryHistoryDetailsScreen(
                bookingId: bookingId,
                initialSettlement: settlement,
              ),
            ),
          );
        },
      ),
      GoRoute(
        path: '/driver/delivery-proof/:tripId',
        pageBuilder: (context, state) {
          final tripId = state.pathParameters['tripId'] ?? '';
          final paymentMode = state.uri.queryParameters['payment'];
          final requiresPayment = paymentMode != 'paid';
          return NoTransitionPage(
            child: _driverFlow(
              DriverDeliveryPhotoUploadScreen(
                tripId: tripId,
                requiresPayment: requiresPayment,
              ),
            ),
          );
        },
      ),
      GoRoute(
        path: '/driver/payment/:tripId',
        pageBuilder: (context, state) {
          final tripId = state.pathParameters['tripId'] ?? '';
          return NoTransitionPage(
            child: _driverFlow(DriverPaymentScreen(tripId: tripId)),
          );
        },
      ),
      GoRoute(
        path: '/driver/complete/:tripId',
        pageBuilder: (context, state) {
          final tripId = state.pathParameters['tripId'] ?? '';
          return NoTransitionPage(
            child: _driverFlow(
              DriverDeliveryCompletionFlowScreen(tripId: tripId),
            ),
          );
        },
      ),
      GoRoute(
        path: '/driver/pod-waiting/:tripId',
        pageBuilder: (context, state) {
          final tripId = state.pathParameters['tripId'] ?? '';
          return NoTransitionPage(
            child: _driverFlow(DriverPodWaitingScreen(tripId: tripId)),
          );
        },
      ),
      GoRoute(
        path: '/driver/thank-you/:tripId',
        pageBuilder: (context, state) {
          final tripId = state.pathParameters['tripId'] ?? '';
          return NoTransitionPage(
            child: _driverFlow(DriverThankYouScreen(tripId: tripId)),
          );
        },
      ),
      GoRoute(
        path: '/driver/all-earnings',
        pageBuilder: (context, state) => NoTransitionPage(
          child: _driverFlow(const DriverAllEarningsScreen()),
        ),
      ),
      GoRoute(
        path: '/driver/all-trips',
        pageBuilder: (context, state) =>
            NoTransitionPage(child: _driverFlow(const DriverAllTripsScreen())),
      ),
      GoRoute(
        path: '/driver/monthly-hiring',
        pageBuilder: (context, state) => NoTransitionPage(
          child: _driverFlow(const BrokerMonthlyHiringScreen()),
        ),
      ),
      GoRoute(
        path: '/driver/monthly-hiring/new',
        pageBuilder: (context, state) => NoTransitionPage(
          child: _driverFlow(const BrokerMonthlyHiringFormScreen()),
        ),
      ),
      GoRoute(
        path: '/driver/mechanics',
        pageBuilder: (context, state) => NoTransitionPage(
          child: _driverFlow(
            DriverMechanicsScreen(
              initialCategory: state.uri.queryParameters['category'],
            ),
          ),
        ),
      ),
      GoRoute(
        path: '/driver/notifications',
        pageBuilder: (context, state) => NoTransitionPage(
          child: _driverFlow(const DriverNotificationsScreen()),
        ),
      ),
      GoRoute(
        path: '/broker/signup',
        pageBuilder: (context, state) => NoTransitionPage(
          child: _lightFlow(const SignupScreen(role: AppRole.broker)),
        ),
      ),
      GoRoute(
        path: '/driver/signup',
        pageBuilder: (context, state) => NoTransitionPage(
          child: _driverFlow(const SignupScreen(role: AppRole.driver)),
        ),
      ),
      GoRoute(
        path: '/change-password',
        pageBuilder: (context, state) =>
            const NoTransitionPage(child: ChangePasswordScreen()),
      ),
      GoRoute(
        path: '/manage-account',
        pageBuilder: (context, state) =>
            NoTransitionPage(child: _lightFlow(const ManageAccountScreen())),
      ),
      GoRoute(
        path: '/delete-account',
        pageBuilder: (context, state) =>
            NoTransitionPage(child: _lightFlow(const DeleteAccountScreen())),
      ),
      GoRoute(
        path: '/broker/kyc-registration',
        pageBuilder: (context, state) => NoTransitionPage(
          child: _lightFlow(const BrokerKycRegistrationScreen()),
        ),
      ),
      GoRoute(
        path: '/broker/notifications',
        pageBuilder: (context, state) => NoTransitionPage(
          child: _lightFlow(const BrokerNotificationsScreen()),
        ),
      ),
      GoRoute(
        path: '/broker/help-support',
        pageBuilder: (context, state) => NoTransitionPage(
          child: _lightFlow(const BrokerHelpSupportScreen()),
        ),
      ),
      GoRoute(
        path: '/broker/settings',
        pageBuilder: (context, state) =>
            NoTransitionPage(child: _lightFlow(const BrokerSettingsScreen())),
      ),
      GoRoute(
        path: '/broker/request',
        pageBuilder: (context, state) => NoTransitionPage(
          child: _lightFlow(
            BrokerRequestDetailScreen(initialRequest: state.extra),
          ),
        ),
      ),
      GoRoute(
        path: '/broker/settings/invoices',
        pageBuilder: (context, state) =>
            NoTransitionPage(child: _lightFlow(const BrokerInvoicesScreen())),
      ),
      GoRoute(
        path: '/broker/settings/settlements',
        pageBuilder: (context, state) => NoTransitionPage(
          child: _lightFlow(const BrokerSettlementsScreen()),
        ),
      ),
      GoRoute(
        path: '/broker/settings/analytics',
        pageBuilder: (context, state) =>
            NoTransitionPage(child: _lightFlow(const BrokerAnalyticsScreen())),
      ),
      GoRoute(
        path: '/driver/wallet',
        pageBuilder: (context, state) =>
            NoTransitionPage(child: _driverFlow(const EarningsWalletScreen())),
      ),
      GoRoute(
        path: '/broker/wallet',
        pageBuilder: (context, state) =>
            NoTransitionPage(child: _lightFlow(const EarningsWalletScreen())),
      ),
      // Web parity: admin-managed legal pages for every role
      // (`/legal` + `/legal/:pageKey` in both web apps).
      for (final audience in const [
        SupportAudience.broker,
        SupportAudience.driver,
      ]) ...[
        GoRoute(
          path: '/${audience.name}/legal',
          pageBuilder: (context, state) => NoTransitionPage(
            child: audience == SupportAudience.client
                ? LegalIndexScreen(audience: audience)
                : _lightFlow(LegalIndexScreen(audience: audience)),
          ),
        ),
        GoRoute(
          path: '/${audience.name}/legal/:pageKey',
          pageBuilder: (context, state) {
            final screen = LegalPageScreen(
              audience: audience,
              pageKey: state.pathParameters['pageKey'] ?? '',
            );
            return NoTransitionPage(
              child: audience == SupportAudience.client
                  ? screen
                  : _lightFlow(screen),
            );
          },
        ),
      ],
      GoRoute(
        path: '/broker/chats',
        pageBuilder: (context, state) => const NoTransitionPage(
          child: ChatListScreen(audience: ChatAudience.broker),
        ),
      ),
      GoRoute(
        path: '/broker/chats/:bookingId',
        pageBuilder: (context, state) => NoTransitionPage(
          child: ChatDetailScreen(
            bookingId: state.pathParameters['bookingId'] ?? '',
            audience: ChatAudience.broker,
          ),
        ),
      ),
      GoRoute(
        path: '/broker/chats/direct/:threadId',
        pageBuilder: (context, state) => NoTransitionPage(
          child: ChatDetailScreen(
            bookingId: '',
            threadId: state.pathParameters['threadId'] ?? '',
            audience: ChatAudience.broker,
          ),
        ),
      ),
      GoRoute(
        path: '/driver/chats',
        pageBuilder: (context, state) => const NoTransitionPage(
          child: ChatListScreen(audience: ChatAudience.driver),
        ),
      ),
      GoRoute(
        path: '/driver/chats/:bookingId',
        pageBuilder: (context, state) => NoTransitionPage(
          child: ChatDetailScreen(
            bookingId: state.pathParameters['bookingId'] ?? '',
            audience: ChatAudience.driver,
          ),
        ),
      ),
      GoRoute(
        path: '/driver/chats/direct/:threadId',
        pageBuilder: (context, state) => NoTransitionPage(
          child: ChatDetailScreen(
            bookingId: '',
            threadId: state.pathParameters['threadId'] ?? '',
            audience: ChatAudience.driver,
          ),
        ),
      ),
      GoRoute(
        path: '/broker/tracking/details',
        pageBuilder: (context, state) {
          final extra = state.extra;
          final shipment = extra is TrackingDemoShipment
              ? extra
              : extra is ClientBooking
              ? trackingShipmentFromBooking(extra)
              : null;
          // Broker gets its own tracking view (live map + route + driver
          // contact). Never the client TrackingDetailsScreen, which carries
          // Pay now / rate / cancel actions that make no sense for a broker.
          return NoTransitionPage(
            child: _lightFlow(
              shipment == null
                  ? const BrokerTrackingScreen()
                  : BrokerTrackLiveScreen(shipment: shipment),
            ),
          );
        },
      ),
      GoRoute(
        path: '/broker/vehicles/add',
        pageBuilder: (context, state) {
          final existingTruck = state.extra as BrokerVehicle?;
          return NoTransitionPage(
            child: _lightFlow(AddTruckScreen(existingTruck: existingTruck)),
          );
        },
      ),
      GoRoute(
        path: '/broker/vehicles/:id/assign',
        pageBuilder: (context, state) => NoTransitionPage(
          child: _lightFlow(
            BrokerTruckAssignScreen(truckId: state.pathParameters['id'] ?? ''),
          ),
        ),
      ),
      GoRoute(
        path: '/broker/vehicles/:id/location',
        pageBuilder: (context, state) => NoTransitionPage(
          child: _lightFlow(
            BrokerTruckLocationScreen(
              truckId: state.pathParameters['id'] ?? '',
            ),
          ),
        ),
      ),
      GoRoute(
        path: '/broker/vehicles/:id/history',
        pageBuilder: (context, state) => NoTransitionPage(
          child: _lightFlow(
            BrokerTruckHistoryScreen(truckId: state.pathParameters['id'] ?? ''),
          ),
        ),
      ),
      GoRoute(
        path: '/broker/vehicles/:id',
        redirect: (context, state) => '/broker/vehicles',
      ),
      GoRoute(
        path: '/broker/drivers/add',
        pageBuilder: (context, state) {
          final existingDriver = state.extra as BrokerDriver?;
          return NoTransitionPage(
            child: _lightFlow(AddDriverScreen(existingDriver: existingDriver)),
          );
        },
      ),
      GoRoute(
        path: '/broker/drivers/:id',
        pageBuilder: (context, state) {
          final extraDriver = state.extra as BrokerDriver?;
          final driverId = state.pathParameters['id'];
          final driversAsync = ref.read(
            brokerDriversApiProvider((status: null, page: 1, limit: 50)),
          );
          final driver =
              extraDriver ??
              _findBrokerDriver(
                driversAsync.valueOrNull ?? const <BrokerDriver>[],
                driverId,
              ) ??
              (throw StateError('Driver not found'));
          return NoTransitionPage(
            child: _lightFlow(DriverDetailScreen(driver: driver)),
          );
        },
      ),
      GoRoute(
        path: '/broker/monthly-hiring',
        pageBuilder: (context, state) => NoTransitionPage(
          child: _lightFlow(const BrokerMonthlyHiringScreen()),
        ),
      ),
      GoRoute(
        path: '/broker/monthly-hiring/new',
        pageBuilder: (context, state) => NoTransitionPage(
          child: _lightFlow(const BrokerMonthlyHiringFormScreen()),
        ),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return DriverShell(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/driver/home',
                pageBuilder: (context, state) =>
                    const NoTransitionPage(child: DriverHomeScreen()),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/driver/active',
                pageBuilder: (context, state) =>
                    const NoTransitionPage(child: DriverRiderScreen()),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/driver/earnings',
                pageBuilder: (context, state) =>
                    const NoTransitionPage(child: DriverEarningsScreen()),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/driver/profile',
                pageBuilder: (context, state) =>
                    const NoTransitionPage(child: DriverProfileScreen()),
              ),
            ],
          ),
        ],
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return BrokerShell(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/broker/home',
                pageBuilder: (context, state) =>
                    const NoTransitionPage(child: BrokerHomeScreen()),
              ),
              GoRoute(
                path: '/broker/profile',
                pageBuilder: (context, state) =>
                    const NoTransitionPage(child: BrokerProfileScreen()),
              ),
              GoRoute(
                path: '/broker/earnings',
                pageBuilder: (context, state) =>
                    const NoTransitionPage(child: BrokerEarningsScreen()),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/broker/active-jobs',
                pageBuilder: (context, state) =>
                    const NoTransitionPage(child: BrokerActiveJobsScreen()),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/broker/vehicles',
                pageBuilder: (context, state) =>
                    const NoTransitionPage(child: BrokerVehiclesScreen()),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/broker/tracking',
                pageBuilder: (context, state) =>
                    const NoTransitionPage(child: BrokerTrackingScreen()),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/broker/history',
                pageBuilder: (context, state) =>
                    const NoTransitionPage(child: BrokerHistoryScreen()),
              ),
              GoRoute(
                path: '/broker/history/:id',
                pageBuilder: (context, state) => NoTransitionPage(
                  child: BrokerHistoryDetailScreen(
                    bookingId: state.pathParameters['id'] ?? '',
                    initialBooking: state.extra is ClientBooking
                        ? state.extra! as ClientBooking
                        : null,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
      // Client-only entry points do not exist here: shared screens that go
      // to them (change password, logout) land on the role picker instead.
      GoRoute(path: '/login', redirect: (context, state) => '/role-login'),
      GoRoute(path: '/signup', redirect: (context, state) => '/role-login'),
    ],
  );
});
