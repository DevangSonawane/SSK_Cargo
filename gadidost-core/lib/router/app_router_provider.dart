import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// The router of the app that is running.
///
/// The shared code (push navigation, session handling) only needs *a* router;
/// each app supplies its own in `main.dart` with
/// `appRouterProvider.overrideWith(...)`:
/// - gadidost-client:  client screens only
/// - gadidost-driver-broker: driver + broker screens only
final appRouterProvider = Provider<GoRouter>(
  (ref) => throw UnimplementedError(
    'appRouterProvider must be overridden by the app (see gadidost-*/lib/main.dart).',
  ),
);
