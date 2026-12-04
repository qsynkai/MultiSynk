import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_widget/home_widget.dart';
import 'providers/finance_provider.dart';
import 'providers/fiorino_provider.dart';
import 'providers/fixed_expense_provider.dart';
import 'providers/payment_card_provider.dart';
import 'providers/shopping_provider.dart';
import 'providers/studio_provider.dart';
import 'providers/store_provider.dart';
import 'providers/settings_provider.dart';
import 'providers/week_provider.dart';
import 'services/notification_service.dart';
import 'providers/savings_provider.dart';
import 'providers/task_provider.dart';
import 'providers/vehicle_provider.dart';
import 'services/sync_service.dart';
import 'theme/app_theme.dart';
import 'screens/fiorino_screen.dart';
import 'screens/home_screen.dart';
import 'screens/finance_screen.dart';
import 'screens/vehicles_screen.dart';
import 'screens/tasks_screen.dart';
import 'screens/studio_screen.dart';
import 'screens/cards_screen.dart';
import 'screens/planning_screen.dart';

class MultiSynkApp extends ConsumerStatefulWidget {
  const MultiSynkApp({super.key});

  @override
  ConsumerState<MultiSynkApp> createState() => _MultiSynkAppState();
}

class _MultiSynkAppState extends ConsumerState<MultiSynkApp> with WidgetsBindingObserver {
  int _currentIndex = 0;
  StreamSubscription<Uri?>? _widgetSub;
  Timer? _syncTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    SyncService.dataVersion.addListener(_reloadAll);
    _startSyncTimer();
    SyncService.syncAll();
    if (kIsWeb) return;
    // Ask for the notification permission once the app is on screen (not during startup).
    WidgetsBinding.instance.addPostFrameCallback((_) => NotificationService.requestPermission());
    HomeWidget.initiallyLaunchedFromHomeWidget().then(_handleWidgetUri);
    _widgetSub = HomeWidget.widgetClicked.listen(_handleWidgetUri);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    SyncService.dataVersion.removeListener(_reloadAll);
    _syncTimer?.cancel();
    _widgetSub?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      SyncService.syncAll();
      _startSyncTimer();
    } else if (state == AppLifecycleState.paused) {
      _syncTimer?.cancel();
    }
  }

  // Pulls the partner's changes while the app is open.
  void _startSyncTimer() {
    _syncTimer?.cancel();
    _syncTimer = Timer.periodic(const Duration(seconds: 60), (_) => SyncService.syncAll());
  }

  void _reloadAll() {
    ref.read(financeProvider.notifier).load();
    ref.read(taskProvider.notifier).load();
    ref.read(fiorinoProvider.notifier).load();
    ref.read(studioProvider.notifier).load();
    ref.read(fixedExpenseProvider.notifier).load();
    ref.read(paymentCardProvider.notifier).load();
    ref.read(vehicleProvider.notifier).load();
    ref.read(shoppingProvider.notifier).load();
    ref.read(storeProvider.notifier).load();
    ref.read(reservePercentProvider.notifier).load();
    ref.read(dailyMinProvider.notifier).load();
    ref.read(weekProvider.notifier).load();
    ref.read(savingsProvider.notifier).load();
  }

  // multisynk://tab/<index> switches tab; multisynk://fiorino opens the Fiorino entry screen.
  void _handleWidgetUri(Uri? uri) {
    if (uri == null || !mounted) return;
    if (uri.host == 'tab') {
      final index = int.tryParse(uri.pathSegments.firstOrNull ?? '');
      if (index != null && index >= 0 && index < 7) {
        Navigator.of(context).popUntil((r) => r.isFirst);
        setState(() => _currentIndex = index);
      }
    } else if (uri.host == 'week') {
      // multisynk://week/add/2026-12-01 → Tarefas › Semana, add sheet on that day.
      Navigator.of(context).popUntil((r) => r.isFirst);
      setState(() => _currentIndex = 5);
      final segs = uri.pathSegments;
      final day = segs.length >= 2 ? DateTime.tryParse(segs[1]) : null;
      ref.read(weekAddRequestProvider.notifier).state = day ?? DateTime.now();
    } else if (uri.host == 'fiorino') {
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => const FiorinoScreen()));
    }
  }

  final _screens = const [
    HomeScreen(),
    FinanceScreen(),
    CardsScreen(),
    PlanningScreen(),
    VehiclesScreen(),
    TasksScreen(),
    StudioScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: _screens,
      ),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: AppColors.surface,
          border: Border(top: BorderSide(color: AppColors.surfaceBorder, width: 1)),
        ),
        child: Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).padding.bottom,
            top: 4,
          ),
          child: Row(
            children: [
              _NavItem(icon: Icons.home_rounded, label: 'Início', index: 0, current: _currentIndex, onTap: _onTap),
              _NavItem(icon: Icons.account_balance_wallet_rounded, label: 'Finanças', index: 1, current: _currentIndex, onTap: _onTap),
              _NavItem(icon: Icons.credit_card_rounded, label: 'Cartões', index: 2, current: _currentIndex, onTap: _onTap),
              _NavItem(icon: Icons.calendar_month_rounded, label: 'Planejar', index: 3, current: _currentIndex, onTap: _onTap),
              _NavItem(icon: Icons.directions_car_rounded, label: 'Garagem', index: 4, current: _currentIndex, onTap: _onTap),
              _NavItem(icon: Icons.checklist_rounded, label: 'Tarefas', index: 5, current: _currentIndex, onTap: _onTap),
              _NavItem(icon: Icons.spa_rounded, label: 'Studio', index: 6, current: _currentIndex, onTap: _onTap),
            ],
          ),
        ),
      ),
    );
  }

  void _onTap(int index) {
    HapticFeedback.selectionClick();
    setState(() => _currentIndex = index);
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final int index;
  final int current;
  final ValueChanged<int> onTap;

  const _NavItem({required this.icon, required this.label, required this.index, required this.current, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final selected = index == current;
    return Expanded(
      child: Semantics(
        selected: selected,
        button: true,
        label: label,
        child: InkResponse(
          onTap: () => onTap(index),
          radius: 32,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Selected tab: icon sits in a tinted pill — position + color + weight, never color alone.
                AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOut,
                  width: selected ? 44 : 32,
                  height: 28,
                  decoration: BoxDecoration(
                    color: selected ? AppColors.primary.withOpacity(0.18) : Colors.transparent,
                    borderRadius: BorderRadius.circular(AppRadius.chip),
                  ),
                  child: Icon(icon, size: 20, color: selected ? AppColors.primaryLight : AppColors.textMuted),
                ),
                const SizedBox(height: 3),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.fade,
                  softWrap: false,
                  style: AppText.label(
                    size: 9.5,
                    color: selected ? AppColors.textPrimary : AppColors.textMuted,
                  ).copyWith(letterSpacing: 0.2, fontWeight: selected ? FontWeight.w800 : FontWeight.w600),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
