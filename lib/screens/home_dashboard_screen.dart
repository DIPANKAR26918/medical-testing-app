import 'dart:ui' show FrameTiming;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import '../models/index.dart';
import '../services/index.dart';
import '../utils/app_route_observer.dart';
import '../utils/app_time.dart';
import '../widgets/home/active_booking_strip.dart';
import '../widgets/home/ambient_header.dart';
import '../widgets/home/categories_section.dart';
import '../widgets/home/dual_action_strip.dart';
import '../widgets/home/home_constants.dart';
import '../widgets/home/home_brand_footer.dart';
import '../widgets/home/home_test_catalogue_section.dart';
import '../widgets/home/promo_banner_carousel.dart';
import '../widgets/home/trust_signals_strip.dart';
import 'category_tests_screen.dart';
import 'medical_test_detail_screen.dart';

class HomeDashboardScreen extends StatefulWidget {
  const HomeDashboardScreen({
    required this.onBookTest,
    required this.onViewReports,
    required this.onUploadPrescription,
    required this.onSearch,
    required this.onViewCategories,
    this.isVisible = true,
    this.feedRefreshAfter = const Duration(seconds: 30),
    this.homeFeedLoader,
    this.profileLoader,
    this.locationWidget,
    this.now,
    super.key,
  });

  final VoidCallback onBookTest;
  final VoidCallback onViewReports;
  final VoidCallback onUploadPrescription;
  final VoidCallback onSearch;
  final VoidCallback onViewCategories;
  final bool isVisible;
  final Duration feedRefreshAfter;
  final Future<HomeMedicalTestFeed> Function()? homeFeedLoader;
  final Future<AppUser?> Function()? profileLoader;
  final Widget? locationWidget;
  final DateTime Function()? now;

  @override
  State<HomeDashboardScreen> createState() => _HomeDashboardScreenState();
}

class _HomeDashboardScreenState extends State<HomeDashboardScreen>
    with WidgetsBindingObserver, RouteAware {
  AuthService? _authService;
  MedicalTestCatalogService? _catalogService;
  FirestoreService? _firestoreService;

  late Future<AppUser?> _profileFuture;
  bool _isMedicalTestFeedRequestInFlight = false;

  // Network updates should rebuild only the section that consumes the data,
  // not every widget in the vertically scrolling home feed.
  late final ValueNotifier<_HomeCatalogueViewState> _catalogueViewState;
  late final ValueNotifier<List<Order>> _activeOrders;
  bool _isCoveredByRoute = false;
  DateTime? _appHiddenAt;
  DateTime? _routeHiddenAt;
  DateTime? _tabHiddenAt;
  PageRoute<dynamic>? _pageRoute;
  int _feedRequestGeneration = 0;
  int _loggedSlowFrameSamples = 0;
  DateTime? _homeScrollSampleUntil;

  static const bool _frameDiagnosticsEnabled = kDebugMode || kProfileMode;
  static const Duration _slowFrameThreshold = Duration(milliseconds: 16);
  static const Duration _homeScrollSamplingWindow = Duration(seconds: 8);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (_frameDiagnosticsEnabled) {
      SchedulerBinding.instance.addTimingsCallback(_logHomeFrameTimings);
    }
    _catalogueViewState = ValueNotifier(const _HomeCatalogueViewState());
    _activeOrders = ValueNotifier(const <Order>[]);
    _profileFuture = _loadProfile();

    if (!widget.isVisible) {
      _tabHiddenAt = _now();
    }

    _loadMedicalTestFeed();
    _loadActiveOrders();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    final route = ModalRoute.of(context);
    if (route is! PageRoute<dynamic> || route == _pageRoute) return;

    final previousRoute = _pageRoute;
    if (previousRoute != null) {
      appRouteObserver.unsubscribe(this);
    }

    _pageRoute = route;
    appRouteObserver.subscribe(this, route);
  }

  @override
  void didUpdateWidget(covariant HomeDashboardScreen oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.isVisible && !widget.isVisible) {
      _tabHiddenAt = _now();
      return;
    }

    if (!oldWidget.isVisible && widget.isVisible) {
      final hiddenAt = _tabHiddenAt;
      _tabHiddenAt = null;

      if (_refreshIsDue(hiddenAt)) {
        _loadMedicalTestFeed(showRefreshError: false, );
        _loadActiveOrders();
      }
    }
  }

  @override
  void dispose() {
    _catalogueViewState.dispose();
    _activeOrders.dispose();
    appRouteObserver.unsubscribe(this);
    if (_frameDiagnosticsEnabled) {
      SchedulerBinding.instance.removeTimingsCallback(_logHomeFrameTimings);
    }
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      final hiddenAt = _appHiddenAt;
      _appHiddenAt = null;

      if (_refreshIsDue(hiddenAt) && widget.isVisible && !_isCoveredByRoute) {
        _loadMedicalTestFeed(showRefreshError: false);
        _loadActiveOrders();
      }
      return;
    }

    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _appHiddenAt ??= _now();
    }
  }

  @override
  void didPushNext() {
    _isCoveredByRoute = true;
    _routeHiddenAt = _now();
  }

  @override
  void didPopNext() {
    final hiddenAt = _routeHiddenAt;
    _isCoveredByRoute = false;
    _routeHiddenAt = null;

    if (_refreshIsDue(hiddenAt) && widget.isVisible) {
      _loadMedicalTestFeed(showRefreshError: false);
      _loadActiveOrders();
    }
  }

  bool _onHomeScrollNotification(ScrollNotification notification) {
    if (_frameDiagnosticsEnabled &&
        notification is ScrollStartNotification &&
        notification.metrics.axis == Axis.vertical &&
        notification.depth == 0) {
      final now = DateTime.now();
      final activeWindow = _homeScrollSampleUntil;
      if (activeWindow == null || now.isAfter(activeWindow)) {
        // Start one bounded sampling window after the first real vertical
        // gesture. Ignore startup frames and avoid resetting on every drag.
        _loggedSlowFrameSamples = 0;
        _homeScrollSampleUntil = now.add(_homeScrollSamplingWindow);
        debugPrint(
          '[TESTIFIED_FRAME] home vertical scroll sampling started '
          '(8-second window)',
        );
      }
    }
    return false;
  }

  void _logHomeFrameTimings(List<FrameTiming> timings) {
    final sampleUntil = _homeScrollSampleUntil;
    if (!mounted ||
        !widget.isVisible ||
        sampleUntil == null ||
        DateTime.now().isAfter(sampleUntil) ||
        _loggedSlowFrameSamples >= 30) {
      return;
    }

    for (final timing in timings) {
      final build = timing.buildDuration;
      final raster = timing.rasterDuration;
      final total = timing.totalSpan;

      if (build < _slowFrameThreshold &&
          raster < _slowFrameThreshold &&
          total < _slowFrameThreshold) {
        continue;
      }

      debugPrint(
        '[TESTIFIED_FRAME] UI/build=${_milliseconds(build)}ms '
        'raster/GPU=${_milliseconds(raster)}ms '
        'total=${_milliseconds(total)}ms',
      );
      _loggedSlowFrameSamples++;
      if (_loggedSlowFrameSamples >= 30) return;
    }
  }

  String _milliseconds(Duration duration) =>
      (duration.inMicroseconds / 1000).toStringAsFixed(1);

  DateTime _now() => widget.now?.call() ?? DateTime.now();

  int _displayHour() {
    final customNow = widget.now;
    return customNow == null ? AppTime.currentKolkataHour() : customNow().hour;
  }

  bool _refreshIsDue(DateTime? hiddenAt) {
    return hiddenAt != null &&
        !_now().isBefore(hiddenAt.add(widget.feedRefreshAfter));
  }

  Future<AppUser?> _loadProfile() async {
    final customLoader = widget.profileLoader;
    if (customLoader != null) return customLoader();

    final authService = _authService ??= AuthService();
    final userId = authService.getCurrentUserId();
    if (userId == null) return null;

    return authService.getUserProfile(userId);
  }

  Future<void> _loadActiveOrders() async {
    try {
      final authService = _authService ??= AuthService();
      final userId = authService.getCurrentUserId();
      if (userId == null) return;

      final service = _firestoreService ??= FirestoreService();
      // The home strip only needs a handful of active orders. Filter and limit
      // on the server, and avoid downloading full timelines and old history.
      final activeOrders = await service.getActiveUserOrdersSnapshot(userId);

      if (!mounted) return;

      _activeOrders.value = activeOrders;
    } catch (_) {
      // Silently fail — active orders are a nice-to-have, not critical
    }
  }

  Future<void> _loadMedicalTestFeed({
    bool showRefreshError = true,
  }) async {
    if (_isMedicalTestFeedRequestInFlight) return;

    _isMedicalTestFeedRequestInFlight = true;
    final requestGeneration = ++_feedRequestGeneration;
    final previousFeed = _catalogueViewState.value.feed;

    // Keep the last successful feed visible during refreshes. This updates
    // only the catalogue section, leaving the rest of the feed untouched.
    if (mounted) {
      _catalogueViewState.value = _HomeCatalogueViewState(
        feed: previousFeed,
        isLoading: true,
      );
    }

    try {
      final customLoader = widget.homeFeedLoader;
      final feed = customLoader != null
          ? await customLoader()
          : await (_catalogService ??= MedicalTestCatalogService())
                .fetchHomeFeed();

      if (!mounted || requestGeneration != _feedRequestGeneration) return;

      _catalogueViewState.value = _HomeCatalogueViewState(
        feed: feed,
        isLoading: false,
      );
    } catch (error) {
      if (!mounted || requestGeneration != _feedRequestGeneration) return;

      _catalogueViewState.value = _HomeCatalogueViewState(
        feed: previousFeed,
        error: error,
        isLoading: false,
      );

      if (previousFeed != null && showRefreshError) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not refresh tests. Showing the last list.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (requestGeneration == _feedRequestGeneration) {
        _isMedicalTestFeedRequestInFlight = false;
      }
    }
  }

  Future<void> _refreshHome() async {
    setState(() => _profileFuture = _loadProfile());
    await Future.wait([_loadMedicalTestFeed(), _loadActiveOrders()]);
  }

  void _openMedicalTest(MedicalTest test) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MedicalTestDetailScreen(test: test),
      ),
    );
  }

  void _openMedicalTestCategory(String category) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CategoryTestsScreen(category: category),
      ),
    );
  }

  void _openOrderDetails(Order order) {
    // The route factory expects the complete Order object, not just its ID.
    // Passing the ID caused a runtime cast failure when an active card was tapped.
    Navigator.of(context).pushNamed('/order-details', arguments: order);
  }

  String _firstName(AppUser? profile) {
    final name = profile?.name.trim();

    if (name == null ||
        name.isEmpty ||
        name.toLowerCase() == 'testified user') {
      return '';
    }

    return name.split(RegExp(r'\s+')).first;
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: HomeColors.background,
      child: RefreshIndicator(
        onRefresh: _refreshHome,
        color: HomeColors.primary,
        backgroundColor: Colors.white,
        // The home shell is independent of the catalogue request. Show
        // navigation, search and booking actions immediately, then fill in
        // catalogue-dependent content when the request completes.
        child: NotificationListener<ScrollNotification>(
          onNotification: _onHomeScrollNotification,
          child: _buildHomeContent(),
        ),
      ),
    );
  }

  Widget _buildHomeContent() {
    // Keep all extendable home modules in this list. The brand sign-off is
    // appended separately below so it remains the final home-only element.
    final homeSections = <Widget>[
      // ─── Zone 1: Ambient Header ──────────────────────────────────
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
        child: FutureBuilder<AppUser?>(
          future: _profileFuture,
          builder: (context, snapshot) {
            return AmbientHeader(
              firstName: _firstName(snapshot.data),
              hour: _displayHour(),
              locationWidget: widget.locationWidget,
              onSearch: widget.onSearch,
            );
          },
        ),
      ),

      const SizedBox(height: 22),

      // ─── Zone 2: Primary Booking Actions ─────────────────────────
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: DualActionStrip(
          onUploadPrescription: widget.onUploadPrescription,
          onBookTest: widget.onBookTest,
        ),
      ),

      const SizedBox(height: 28),

      // ─── Zone 3: Active Booking Pulse (conditional) ──────────────
      ValueListenableBuilder<List<Order>>(
        valueListenable: _activeOrders,
        builder: (context, orders, child) {
          if (orders.isEmpty) return const SizedBox.shrink();

          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ActiveBookingStrip(
                orders: orders,
                onOrderTap: _openOrderDetails,
              ),
              const SizedBox(height: 28),
            ],
          );
        },
      ),

      // ─── Zone 4: Promo Banner Carousel ───────────────────────────
      PromoBannerCarousel(
        onBannerTap: (index) {
          // The reports creative is the second slide after removing the
          // retired, commented-out 2D banner asset.
          if (index == 1) {
            widget.onViewReports();
          } else {
            widget.onViewCategories();
          }
        },
      ),

      const SizedBox(height: 28),

      // ─── Zone 5: Category Discovery ──────────────────────────────
      Padding(
        padding: const EdgeInsets.only(left: 20),
        child: CategoriesSection(
          onViewAll: widget.onViewCategories,
          onCategoryTap: _openMedicalTestCategory,
        ),
      ),

      const SizedBox(height: 24),

      // ─── Zone 6: Expanded Test Catalogue ─────────────────────────
      ValueListenableBuilder<_HomeCatalogueViewState>(
        valueListenable: _catalogueViewState,
        builder: (context, catalogueState, child) {
          return HomeTestCatalogueSection(
            feed: catalogueState.feed,
            isLoading: catalogueState.isLoading,
            error: catalogueState.error,
            onRetry: () => _loadMedicalTestFeed(showRefreshError: false),
            onTestTap: _openMedicalTest,
            onCategoryTap: _openMedicalTestCategory,
            onAllCategoriesTap: widget.onViewCategories,
          );
        },
      ),

      const SizedBox(height: 28),

      // ─── Zone 7: Service Highlights ───────────────────────────────
      const TrustSignalsStrip(),
    ];

    return ListView(
      key: const ValueKey('home-content'),
      physics: const AlwaysScrollableScrollPhysics(
        parent: BouncingScrollPhysics(),
      ),
      padding: EdgeInsets.zero,
      children: [
        ...homeSections,
        const HomeBrandFooter(),
      ],
    );
  }
}
 
class _HomeCatalogueViewState {
  const _HomeCatalogueViewState({
    this.feed,
    this.error,
    this.isLoading = true,
  });

  final HomeMedicalTestFeed? feed;
  final Object? error;
  final bool isLoading;
}
