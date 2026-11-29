import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_widget/home_widget.dart';
import 'services/notification_service.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'theme/app_theme.dart';
import 'app.dart';
import 'screens/login_screen.dart';
import 'services/supabase_service.dart';
import 'services/connectivity_service.dart';
import 'services/sync_service.dart';
import 'database/database_helper.dart';

/// Startup must never leave a black screen: every step is guarded, and if something
/// still fails the app shows the error on screen (so it can be reported) instead of nothing.
void main() {
  runZonedGuarded(_start, (error, stack) {
    debugPrint('[main] uncaught: $error\n$stack');
  });
}

Future<void> _start() async {
  WidgetsFlutterBinding.ensureInitialized();

  // In release a broken widget shows this readable box instead of an empty grey area.
  ErrorWidget.builder = (details) => _ErrorBox(message: details.exceptionAsString());

  final startupErrors = <String>[];
  Future<void> step(String name, Future<void> Function() run) async {
    try {
      await run().timeout(const Duration(seconds: 8));
    } catch (e, st) {
      debugPrint('[startup] $name failed: $e\n$st');
      startupErrors.add('$name: $e');
    }
  }

  await step('datas', () => initializeDateFormatting('pt_BR', null));
  await step('config', () => dotenv.load(fileName: '.env'));
  await step('nuvem', () async {
    await SupabaseService.initialize();
    ConnectivityService.instance.start();
    DatabaseHelper.instance.onLocalChange = SyncService.scheduleSync;
  });
  await step('widget', () async => HomeWidget.setAppGroupId('group.com.focusbudget.app'));
  await step('lembretes', () => NotificationService.init());

  try {
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: AppColors.surface,
      systemNavigationBarIconBrightness: Brightness.light,
    ));
  } catch (_) {}

  String? loggedUser;
  await step('login', () async => loggedUser = await LoginScreen.loggedUser());

  if (startupErrors.isNotEmpty) {
    debugPrint('[startup] finished with errors: $startupErrors');
  }

  runApp(
    ProviderScope(
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'MultiSynk',
        theme: buildTheme(),
        home: loggedUser != null ? const MultiSynkApp() : const LoginScreen(),
      ),
    ),
  );
}

class _ErrorBox extends StatelessWidget {
  final String message;
  const _ErrorBox({required this.message});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFF1A1020),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Text(
          'Algo deu errado nesta tela. Tire um print e envie:\n\n$message',
          style: const TextStyle(color: Color(0xFFFCA5A5), fontSize: 13),
        ),
      ),
    );
  }
}
