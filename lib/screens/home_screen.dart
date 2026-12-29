import 'dart:async';
import 'package:flutter/services.dart';

import 'package:flutter/material.dart';

import 'bookings_screen.dart';
import 'complete_profile_screen.dart';
import 'home_dashboard_screen.dart';
import 'profile_screen.dart';
import 'reports_screen.dart';
import '../services/index.dart';
import '../widgets/testified_glyph.dart';

class MainNavigationScreen extends StatefulWidget {
  const MainNavigationScreen({this.initialIndex = 0, super.key});

  final int initialIndex;

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen> {
  final AuthService _authService = AuthService();

  late final PageController _pageController;
  int _currentIndex = 0;

  static const SystemUiOverlayStyle _systemUiOverlayStyle =
      SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemNavigationBarColor: Colors.white,
        systemNavigationBarIconBrightness: Brightness.dark,
        systemNavigationBarDividerColor: Colors.transparent,
        systemNavigationBarContrastEnforced: false,
      );

  @override
  void initState() {
    super.initState();
    SystemChrome.setSystemUIOverlayStyle(_systemUiOverlayStyle);
    _currentIndex = widget.initialIndex.clamp(0, 3).toInt();
    _pageController = PageController(initialPage: _currentIndex);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _redirectIfProfileMissing();
    });
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _onNavTap(int index) {
    unawaited(DeviceFeedbackService.navigationSelection());
    if (_currentIndex == index) return;

    setState(() => _currentIndex = index);

    _pageController.animateToPage(
      index,
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
    );
  }

  void _openAllCategories() {
    Navigator.pushNamed(context, '/all-categories');
  }

  void _openSearch() {
    Navigator.pushNamed(context, '/search');
  }

  void _openUploadPrescription() {
    Navigator.pushNamed(context, '/upload');
  }

  Future<void> _logout() async {
    await _authService.signOut();

    if (!mounted) return;
    Navigator.pushReplacementNamed(context, '/auth');
  }

  Future<void> _redirectIfProfileMissing() async {
    final user = _authService.currentUser;

    if (user == null) {
      if (!mounted) return;
      Navigator.pushReplacementNamed(context, '/auth');
      return;
    }

    final profile = await _authService.getUserProfile(user.id);

    if (!mounted || profile != null) return;

    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => CompleteProfileScreen(
          phoneNumber: user.phone,
          email: user.email,
          initialName: _nameFromUserMetadata(),
        ),
      ),
    );
  }

  Widget _pageForIndex(int index) {
    switch (index) {
      case 0:
        return HomeDashboardScreen(
          isVisible: _currentIndex == 0,
          onBookTest: _openAllCategories,
          onViewReports: () => _onNavTap(2),
          onUploadPrescription: _openUploadPrescription,
          onSearch: _openSearch,
          onViewCategories: _openAllCategories,
        );
      case 1:
        return BookingsScreen(
          onBookNewTest: _openAllCategories,
          onUploadPrescription: _openUploadPrescription,
        );
      case 2:
        return ReportsScreen(
          onUploadPrescription: _openUploadPrescription,
          onBookTest: _openAllCategories,
        );
      case 3:
        return ProfileScreen(onLogout: _logout);
      default:
        return const SizedBox.shrink();
    }
  }

  String? _nameFromUserMetadata() {
    final metadata = _authService.currentUser?.userMetadata ?? {};
    final name =
        metadata['full_name'] ?? metadata['name'] ?? metadata['given_name'];
    final text = name?.toString().trim();

    return text == null || text.isEmpty ? null : text;
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: _systemUiOverlayStyle,
      child: Scaffold(
        backgroundColor: Colors.white,
        extendBodyBehindAppBar: true,
        body: SafeArea(
          bottom: false,
          child: PageView.builder(
            controller: _pageController,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: 4,
            onPageChanged: (index) {
              if (_currentIndex != index) {
                setState(() => _currentIndex = index);
              }
            },
            itemBuilder: (context, index) {
              return _KeepAlivePage(child: _pageForIndex(index));
            },
          ),
        ),
        bottomNavigationBar: _MedicalBottomNav(
          currentIndex: _currentIndex,
          onTap: _onNavTap,
        ),
      ),
    );
  }
}

/// Keeps a page alive after it has first been opened, without eagerly
/// constructing every tab during the initial navigation build.
class _KeepAlivePage extends StatefulWidget {
  const _KeepAlivePage({required this.child});

  final Widget child;

  @override
  State<_KeepAlivePage> createState() => _KeepAlivePageState();
}

class _KeepAlivePageState extends State<_KeepAlivePage>
    with AutomaticKeepAliveClientMixin<_KeepAlivePage> {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

class _MedicalBottomNav extends StatelessWidget {
  const _MedicalBottomNav({required this.currentIndex, required this.onTap});

  final int currentIndex;
  final ValueChanged<int> onTap;

  static const _items = [
    _NavItem(glyph: TestifiedGlyphType.home, label: 'Home'),
    _NavItem(glyph: TestifiedGlyphType.calendar, label: 'Bookings'),
    _NavItem(glyph: TestifiedGlyphType.cases, label: 'Reports'),
    _NavItem(glyph: TestifiedGlyphType.profile, label: 'Profile'),
  ];

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      key: const ValueKey('medical-bottom-nav'),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Color(0xFFE5E7EB))),
        boxShadow: [
          BoxShadow(
            color: Color(0x0A000000),
            blurRadius: 16,
            offset: Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 62,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(
              children: [
                for (var i = 0; i < _items.length; i++)
                  Expanded(
                    child: _NavButton(
                      item: _items[i],
                      selected: currentIndex == i,
                      onTap: () => onTap(i),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NavButton extends StatelessWidget {
  const _NavButton({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final _NavItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      button: true,
      label: item.label,
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          splashColor: _NavPalette.primary.withValues(alpha: 0.06),
          highlightColor: Colors.transparent,
          child: SizedBox.expand(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SizedBox(
                  height: 30,
                  child: Center(
                    child: TestifiedGlyph(
                      type: item.glyph,
                      size: 24,
                      muted: !selected,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  item.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _NavPalette.muted,
                    fontSize: 11,
                    height: 1.1,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItem {
  const _NavItem({required this.glyph, required this.label});

  final TestifiedGlyphType glyph;
  final String label;
}

class _NavPalette {
  const _NavPalette._();
  static const Color primary = Color(0xFF2563EB);
  static const Color muted = Color(0xFF9AA0A6);
}
