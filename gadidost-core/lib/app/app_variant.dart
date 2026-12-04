import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/app_providers.dart';

/// Which of the two Gadidost apps is running.
enum AppVariant {
  /// gadidost-client: customers who book trucks.
  client(roles: [AppRole.client]),

  /// gadidost-driver-broker: drivers / lorry owners and brokers.
  driverBroker(roles: [AppRole.broker, AppRole.driver]);

  const AppVariant({required this.roles});

  /// Account roles that may sign in to this app.
  final List<AppRole> roles;

  bool allows(AppRole role) => roles.contains(role);
}

/// Overridden in each app's `main.dart`.
final appVariantProvider = Provider<AppVariant>(
  (ref) => throw UnimplementedError(
    'appVariantProvider must be overridden by the app (see gadidost-*/lib/main.dart).',
  ),
);

/// Snackbar text when an account signs in through the wrong login.
///
/// If the role belongs to the *other* app, point the user to that app;
/// otherwise keep the original "use the X login" hint.
String wrongRoleMessage(
  AppVariant variant,
  String apiRole,
  AppRole expected, {
  String subject = 'account',
}) {
  final role = appRoleFromApiRoleName(apiRole);
  if (role != null && !variant.allows(role)) {
    return switch (variant) {
      AppVariant.client =>
        'This $subject is registered as $apiRole. Please sign in with the Gadidost Partner app.',
      AppVariant.driverBroker =>
        'This $subject is registered as a customer. Please sign in with the Gadidost app.',
    };
  }
  return 'This $subject is registered as $apiRole. Please use the ${expected.name} login.';
}

AppRole? appRoleFromApiRoleName(String apiRole) {
  final value = apiRole.trim().toLowerCase();
  for (final role in AppRole.values) {
    if (role.name == value) return role;
  }
  return null;
}
