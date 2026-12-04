// Guards the client / driver-broker split: this app must only contain driver
// and broker screens, and must only accept driver and broker accounts.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gadidost_core/app/app_variant.dart';
import 'package:gadidost_core/features/auth/presentation/screens/role_login_screen.dart';
import 'package:gadidost_core/providers/app_providers.dart';
import 'package:gadidost_driver_broker/router/driver_broker_router.dart';
import 'package:go_router/go_router.dart';

List<GoRoute> _allRoutes(List<RouteBase> routes) => [
  for (final route in routes) ...[
    if (route is GoRoute) route,
    ..._allRoutes(route.routes),
  ],
];

void main() {
  late List<GoRoute> routes;
  late List<String> paths;

  setUp(() {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    routes = _allRoutes(
      container.read(driverBrokerRouterProvider).configuration.routes,
    );
    paths = routes.map((r) => r.path).toList();
  });

  test('has no client screens', () {
    final foreign = paths.where(
      (p) =>
          p.startsWith('/client') ||
          p.startsWith('/chats') ||
          p.startsWith('/t/') ||
          p.startsWith('/track/'),
    );
    expect(foreign, isEmpty);
  });

  test('has the driver and broker entry points', () {
    expect(
      paths,
      containsAll([
        '/splash',
        '/role-login',
        '/driver/login',
        '/broker/login',
        '/driver/signup',
        '/broker/signup',
        '/driver/home',
        '/driver/active',
        '/driver/earnings',
        '/broker/home',
        '/broker/active-jobs',
        '/broker/vehicles',
        '/broker/tracking',
        '/broker/history',
        '/driver/chats',
        '/broker/chats',
        '/driver/legal',
        '/broker/legal',
      ]),
    );
  });

  test('client login and signup only exist as redirects to the role picker', () {
    for (final path in ['/login', '/signup']) {
      final route = routes.singleWhere((r) => r.path == path);
      expect(route.redirect, isNotNull, reason: path);
      expect(route.builder, isNull, reason: path);
      expect(route.pageBuilder, isNull, reason: path);
    }
  });

  test('only driver and broker accounts may sign in', () {
    expect(AppVariant.driverBroker.roles, [AppRole.broker, AppRole.driver]);
    expect(
      wrongRoleMessage(AppVariant.driverBroker, 'client', AppRole.driver),
      contains('Gadidost app'),
    );
  });

  testWidgets('role picker offers Broker and Lorry Owner, not Client', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appVariantProvider.overrideWithValue(AppVariant.driverBroker),
        ],
        child: const MaterialApp(home: RoleLoginScreen()),
      ),
    );
    expect(find.text('Broker'), findsOneWidget);
    expect(find.text('Lorry Owner'), findsOneWidget);
    expect(find.text('Client'), findsNothing);
  });
}
