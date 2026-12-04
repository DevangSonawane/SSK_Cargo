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
import 'package:gadidost_core/features/auth/presentation/screens/signup_screen.dart';
import 'package:gadidost_core/features/booking/data/client_booking_models.dart';
import 'package:gadidost_client/screens/client_delivery_screen.dart';
import 'package:gadidost_client/screens/client_home_screen.dart';
import 'package:gadidost_client/screens/client_profile_screen.dart';
import 'package:gadidost_client/screens/client_notifications_screen.dart';
import 'package:gadidost_client/screens/client_payment_method_add_screen.dart';
import 'package:gadidost_client/screens/client_payment_methods_screen.dart';
import 'package:gadidost_client/screens/client_saved_addresses_screen.dart';
import 'package:gadidost_client/screens/client_settings_screen.dart';
import 'package:gadidost_core/features/shared/presentation/screens/help_support_screen.dart';
import 'package:gadidost_core/features/shared/presentation/screens/legal_pages_screen.dart';
import 'package:gadidost_client/screens/client_monthly_hiring_screen.dart';
import 'package:gadidost_client/screens/client_monthly_hiring_form_screen.dart';
import 'package:gadidost_client/screens/client_shell.dart';
import 'package:gadidost_client/screens/client_tracking_screen.dart';
import 'package:gadidost_client/screens/public_tracking_screen.dart';
import 'package:gadidost_client/screens/tracking_details_screen.dart';
import 'package:gadidost_client/screens/client_invoice_preview_screen.dart';
import 'package:gadidost_core/features/finance/client_finance_screens.dart';
import 'package:gadidost_client/screens/client_verification_screen.dart';
import 'package:gadidost_core/widgets/client_verification_gate.dart';
import 'package:gadidost_core/features/booking/widgets/client_flow_widgets.dart';
import 'package:gadidost_core/features/chat/data/chat_models.dart';
import 'package:gadidost_core/features/chat/presentation/screens/chat_screens.dart';
import 'package:gadidost_core/features/splash/presentation/screens/splash_screen.dart';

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
Widget _clientGated(Widget child) => ClientVerificationGate(child: child);

/// Routes of the Gadidost client app (customers). Driver and broker
/// screens are not part of this app.
final clientRouterProvider = Provider<GoRouter>((ref) {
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
        path: '/login',
        pageBuilder: (context, state) => const NoTransitionPage(
          child: LoginScreen(expectedRole: AppRole.client),
        ),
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
                  ? const LoginScreen(expectedRole: AppRole.client)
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
        path: '/t/:token',
        pageBuilder: (context, state) {
          final token = state.pathParameters['token'] ?? '';
          return NoTransitionPage(child: PublicTrackingScreen(token: token));
        },
      ),
      GoRoute(
        path: '/track/:token',
        pageBuilder: (context, state) {
          final token = state.pathParameters['token'] ?? '';
          return NoTransitionPage(child: PublicTrackingScreen(token: token));
        },
      ),
      GoRoute(
        path: '/signup',
        pageBuilder: (context, state) =>
            NoTransitionPage(child: _lightFlow(const SignupScreen())),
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
        path: '/client/verification',
        pageBuilder: (context, state) =>
            const NoTransitionPage(child: ClientVerificationScreen()),
      ),
      GoRoute(
        path: '/client/bills',
        pageBuilder: (context, state) =>
            NoTransitionPage(child: _clientGated(const ClientBillsScreen())),
      ),
      GoRoute(
        path: '/client/settings',
        pageBuilder: (context, state) =>
            NoTransitionPage(child: _clientGated(const ClientSettingsScreen())),
      ),
      GoRoute(
        path: '/client/monthly-hiring',
        pageBuilder: (context, state) => NoTransitionPage(
          child: _clientGated(const ClientMonthlyHiringScreen()),
        ),
      ),
      GoRoute(
        path: '/client/monthly-hiring/new',
        pageBuilder: (context, state) => NoTransitionPage(
          child: _clientGated(const ClientMonthlyHiringFormScreen()),
        ),
      ),
      GoRoute(
        path: '/client/saved-addresses',
        pageBuilder: (context, state) => NoTransitionPage(
          child: _clientGated(const ClientSavedAddressesScreen()),
        ),
      ),
      GoRoute(
        path: '/client/saved-addresses/new',
        pageBuilder: (context, state) => NoTransitionPage(
          child: _clientGated(
            ClientSavedAddressEditorScreen(initialAddress: state.extra),
          ),
        ),
      ),
      GoRoute(
        path: '/client/saved-addresses/:id/edit',
        pageBuilder: (context, state) => NoTransitionPage(
          child: _clientGated(
            ClientSavedAddressEditorScreen(
              addressId: state.pathParameters['id'],
              initialAddress: state.extra,
            ),
          ),
        ),
      ),
      GoRoute(
        path: '/client/payment-methods',
        pageBuilder: (context, state) => NoTransitionPage(
          child: _clientGated(const ClientPaymentMethodsScreen()),
        ),
      ),
      GoRoute(
        path: '/client/payment-methods/add',
        pageBuilder: (context, state) => NoTransitionPage(
          child: _clientGated(const ClientPaymentMethodAddScreen()),
        ),
      ),
      GoRoute(
        path: '/client/notifications',
        pageBuilder: (context, state) => NoTransitionPage(
          child: _clientGated(const ClientNotificationsScreen()),
        ),
      ),
      GoRoute(
        path: '/client/help-support',
        pageBuilder: (context, state) => const NoTransitionPage(
          child: HelpSupportScreen(audience: SupportAudience.client),
        ),
      ),
      // Web parity: admin-managed legal pages for every role
      // (`/legal` + `/legal/:pageKey` in both web apps).
      for (final audience in const [SupportAudience.client]) ...[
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
        path: '/chats',
        pageBuilder: (context, state) => const NoTransitionPage(
          child: ChatListScreen(audience: ChatAudience.client),
        ),
      ),
      GoRoute(
        path: '/chats/direct/:threadId',
        pageBuilder: (context, state) => NoTransitionPage(
          child: ChatDetailScreen(
            bookingId: '',
            threadId: state.pathParameters['threadId'] ?? '',
            audience: ChatAudience.client,
          ),
        ),
      ),
      GoRoute(
        path: '/chats/:bookingId',
        pageBuilder: (context, state) => NoTransitionPage(
          child: ChatDetailScreen(
            bookingId: state.pathParameters['bookingId'] ?? '',
            audience: ChatAudience.client,
          ),
        ),
      ),
      GoRoute(
        path: '/client/tracking/details',
        pageBuilder: (context, state) {
          final extra = state.extra;
          final shipment = extra is TrackingDemoShipment
              ? extra
              : extra is ClientBooking
              ? trackingShipmentFromBooking(extra)
              : null;
          return NoTransitionPage(
            child: shipment == null
                ? const ClientDeliveryScreen()
                : TrackingDetailsScreen(
                    shipment: shipment,
                    booking: extra is ClientBooking ? extra : null,
                  ),
          );
        },
      ),
      GoRoute(
        path: '/client/tracking/invoice',
        pageBuilder: (context, state) {
          final extra = state.extra;
          final shipment = extra is TrackingDemoShipment
              ? extra
              : extra is ClientBooking
              ? trackingShipmentFromBooking(extra)
              : null;
          return NoTransitionPage(
            child: shipment == null
                ? const ClientDeliveryScreen()
                : ClientInvoicePreviewScreen(shipment: shipment),
          );
        },
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return ClientShell(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/client/home',
                pageBuilder: (context, state) =>
                    const NoTransitionPage(child: ClientHomeScreen()),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/client/delivery',
                pageBuilder: (context, state) =>
                    const NoTransitionPage(child: ClientDeliveryScreen()),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/client/tracking',
                pageBuilder: (context, state) =>
                    const NoTransitionPage(child: ClientTrackingScreen()),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/client/wallet',
                pageBuilder: (context, state) =>
                    const NoTransitionPage(child: ClientWalletScreen()),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/client/profile',
                pageBuilder: (context, state) =>
                    const NoTransitionPage(child: ClientProfileScreen()),
              ),
            ],
          ),
        ],
      ),
      // The partner app's role picker does not exist here: anything that
      // still points at it lands on the client login.
      GoRoute(path: '/role-login', redirect: (context, state) => '/login'),
    ],
  );
});
