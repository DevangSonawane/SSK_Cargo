import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:gadidost_core/app/app_variant.dart';
import 'package:gadidost_core/app/gadidost_app.dart';
import 'package:gadidost_core/providers/locale_provider.dart';
import 'package:gadidost_core/router/app_router_provider.dart';
import 'package:gadidost_core/theme/client_map_theme.dart';

import 'firebase_options.dart';
import 'router/client_router.dart';

/// Gadidost (client app): customers book trucks and track shipments.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarDividerColor: Colors.transparent,
      systemNavigationBarIconBrightness: Brightness.dark,
      systemNavigationBarContrastEnforced: false,
    ),
  );
  GoogleFonts.config.allowRuntimeFetching = false;
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  await ClientMapTheme.ensureLoaded();
  final preferences = await SharedPreferences.getInstance();
  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(preferences),
        appVariantProvider.overrideWithValue(AppVariant.client),
        appRouterProvider.overrideWith(
          (ref) => ref.watch(clientRouterProvider),
        ),
      ],
      child: const SSKApp(),
    ),
  );
}
