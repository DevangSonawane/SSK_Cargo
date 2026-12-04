// Guards the client / driver-broker split: this app must only contain
// customer screens, and must only accept client accounts.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gadidost_client/router/client_router.dart';
import 'package:gadidost_core/app/app_variant.dart';
import 'package:gadidost_core/providers/app_providers.dart';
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
    routes = _allRoutes(container.read(clientRouterProvider).configuration.routes);
    paths = routes.map((r) => r.path).toList();
  });

  test('has no driver, broker or GPS screens', () {
    final foreign = paths.where(
      (p) =>
          p.startsWith('/driver') ||
          p.startsWith('/broker') ||
          p.startsWith('/gps'),
    );
    expect(foreign, isEmpty);
  });

  test('has the client entry points', () {
    expect(
      paths,
      containsAll([
        '/splash',
        '/login',
        '/signup',
        '/client/home',
        '/client/delivery',
        '/client/tracking',
        '/client/wallet',
        '/client/profile',
        '/chats',
        '/t/:token',
        '/client/legal',
      ]),
    );
  });

  test('the role picker only exists as a redirect to the client login', () {
    final roleLogin = routes.singleWhere((r) => r.path == '/role-login');
    expect(roleLogin.redirect, isNotNull);
    expect(roleLogin.builder, isNull);
    expect(roleLogin.pageBuilder, isNull);
  });

  test('only client accounts may sign in', () {
    expect(AppVariant.client.roles, [AppRole.client]);
    expect(
      wrongRoleMessage(AppVariant.client, 'driver', AppRole.client),
      contains('Gadidost Partner app'),
    );
  });
}
