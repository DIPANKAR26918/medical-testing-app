import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/medical_test.dart';
import '../models/recent_test_search.dart';
import '../services/medical_test_catalog_service.dart';
import '../widgets/home/home_constants.dart';
import '../widgets/medical_test_catalog/medical_test_catalog_widgets.dart';
import '../widgets/testified_glyph.dart';
import 'medical_test_detail_screen.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({this.catalogService, super.key});

  final MedicalTestSearchRepository? catalogService;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  // v3 stores selected test records. The old key contained raw typed fragments,
  // so it is intentionally not migrated.
  static const _recentKey = medicalTestRecentSearchesStorageKey;

  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  late final MedicalTestSearchRepository _catalogService;

  Timer? _debounce;
  List<MedicalTestSearchResult> _results = const [];
  List<MedicalTestCategorySummary> _categories = const [];
  List<RecentTestSearch> _recentSearches = const [];
  String? _selectedCategory;
  Object? _error;
  bool _loading = true;
  int _requestGeneration = 0;

  bool get _hasQuery => _controller.text.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    _catalogService = widget.catalogService ?? MedicalTestCatalogService();
    _bootstrap();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNode.requestFocus();
    });
  }

  Future<void> _bootstrap() async {
    final prefs = await SharedPreferences.getInstance();
    final recent = decodeRecentTestSearches(
      prefs.getStringList(_recentKey) ?? const <String>[],
    );
    await prefs.remove(legacyMedicalTestRecentSearchesStorageKey);
    if (mounted && recent.isNotEmpty) {
      setState(() => _recentSearches = recent);
    }

    try {
      final values = await Future.wait<dynamic>([
        _catalogService.fetchCategories(),
        _catalogService.searchTests('', limit: 12),
      ]);
      if (!mounted) return;
      setState(() {
        _recentSearches = recent;
        _categories = values[0] as List<MedicalTestCategorySummary>;
        _results = values[1] as List<MedicalTestSearchResult>;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _recentSearches = recent;
        _error = error;
        _loading = false;
      });
    }
  }

  void _onQueryChanged(String value) {
    _requestGeneration++;
    setState(() {
      if (value.trim().isNotEmpty) _selectedCategory = null;
      _loading = true;
      _error = null;
    });
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 280), _search);
  }

  Future<void> _search() async {
    final generation = ++_requestGeneration;
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final results = await _catalogService.searchTests(
        _controller.text,
        category: _selectedCategory,
        limit: _hasQuery ? 40 : 12,
      );
      if (!mounted || generation != _requestGeneration) return;
      setState(() {
        _results = results;
        _loading = false;
      });
    } catch (error) {
      if (!mounted || generation != _requestGeneration) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  void _selectCategory(String? category) {
    if (_selectedCategory == category) return;
    setState(() => _selectedCategory = category);
    _search();
  }

  void _useSearchPhrase(String value) {
    _controller
      ..text = value
      ..selection = TextSelection.collapsed(offset: value.length);
    _onQueryChanged(value);
  }

  Future<void> _openTest(MedicalTestSearchResult result) async {
    final next = recordRecentTestSelection(_recentSearches, result.test);

    setState(() => _recentSearches = next);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      _recentKey,
      next.map((item) => item.toStorageValue()).toList(growable: false),
    );

    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MedicalTestDetailScreen(test: result.test),
      ),
    );
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemNavigationBarColor: _SearchPalette.surface,
        systemNavigationBarIconBrightness: Brightness.dark,
        systemNavigationBarContrastEnforced: false,
      ),
      child: Scaffold(
        backgroundColor: _SearchPalette.background,
        body: Column(
          children: [
            _SearchHeader(
              controller: _controller,
              focusNode: _focusNode,
              onChanged: _onQueryChanged,
            ),
            Expanded(
              child: SafeArea(
                top: false,
                child: _buildBody(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      if (_hasQuery) return const _SuggestionListSkeleton();
      if (_categories.isEmpty) {
        return _IdleSearchSkeleton(
          hasRecentSearches: _recentSearches.isNotEmpty,
        );
      }
    }
    if (_error != null && _results.isEmpty && (_hasQuery || _categories.isEmpty)) {
      return _SearchError(onRetry: _search);
    }

    if (!_loading && _results.isEmpty && _hasQuery) {
      return _EmptySearchState(
        query: _controller.text.trim(),
        onUpload: () => Navigator.pushNamed(context, '/upload'),
      );
    }

    if (_hasQuery) {
      return ColoredBox(
        color: _SearchPalette.surface,
        child: ListView.separated(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          physics: const ClampingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 28),
          itemCount: _results.length,
          separatorBuilder: (_, _) => const Divider(
            height: 1,
            indent: 68,
            endIndent: 8,
            color: _SearchPalette.borderLight,
          ),
          itemBuilder: (context, index) {
            final result = _results[index];
            return _SearchSuggestionRow(
              result: result,
              onTap: () => _openTest(result),
              onUseSuggestion: () => _useSearchPhrase(result.test.displayName),
            );
          },
        ),
      );
    }

    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      physics: const ClampingScrollPhysics(),
      padding: EdgeInsets.zero,
      children: [
        if (_recentSearches.isNotEmpty) ...[
          _SearchSection(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _SectionHeading(title: 'Recent searches'),
                const SizedBox(height: 12),
                _RecentSearchStrip(
                  searches: _recentSearches,
                  onTap: (item) => _useSearchPhrase(item.name),
                ),
              ],
            ),
          ),
          const _SearchSectionDivider(),
        ],
        if (_categories.isNotEmpty) ...[
          _SearchSection(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _SectionHeading(
                  title: 'Browse by category',
                  subtitle: 'Pick a focus area to filter available tests',
                ),
                const SizedBox(height: 14),
                _CategoryGrid(
                  categories: _categories,
                  selected: _selectedCategory,
                  onSelected: _selectCategory,
                ),
              ],
            ),
          ),
          const _SearchSectionDivider(),
        ],
        _SearchSection(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _SectionHeading(
                title: _selectedCategory ?? 'Popular tests',
                subtitle: _selectedCategory == null
                    ? 'Frequently booked tests with home collection'
                    : 'Available tests in this category',
                actionLabel: _selectedCategory == null ? null : 'Show all',
                onAction: _selectedCategory == null
                    ? null
                    : () => _selectCategory(null),
              ),
              const SizedBox(height: 14),
              if (_loading)
                const _SearchShimmerScope(child: _PopularTestGridSkeleton())
              else if (_error != null && _results.isEmpty)
                _SearchError(onRetry: _search)
              else if (_results.isEmpty)
                _EmptySearchState(
                  query: '',
                  onUpload: () => Navigator.pushNamed(context, '/upload'),
                )
              else
                _PopularTestGrid(
                  results: _results,
                  onTap: _openTest,
                ),
              const SizedBox(height: 20),
              _PrescriptionSearchCard(
                onTap: () => Navigator.pushNamed(context, '/upload'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SearchHeader extends StatelessWidget {
  const _SearchHeader({
    required this.controller,
    required this.focusNode,
    required this.onChanged,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final safePadding = MediaQuery.paddingOf(context);

    return Container(
      key: const ValueKey('medical-test-search-header'),
      padding: EdgeInsets.fromLTRB(
        safePadding.left + 6,
        safePadding.top + 8,
        safePadding.right + 16,
        12,
      ),
      decoration: const BoxDecoration(
        color: _SearchPalette.header,
        border: Border(bottom: BorderSide(color: _SearchPalette.headerBorder)),
      ),
      child: Row(
        children: [
          IconButton(
            onPressed: () => Navigator.maybePop(context),
            tooltip: 'Back',
            color: _SearchPalette.ink,
            iconSize: 24,
            icon: const Icon(Icons.arrow_back_rounded),
          ),
          const SizedBox(width: 2),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: focusNode.requestFocus,
              child: Container(
                key: const ValueKey('medical-test-search-surface'),
                height: 50,
                padding: const EdgeInsets.only(left: 15, right: 16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: _SearchPalette.searchBorder,
                    width: 1.2,
                  ),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x1C2862B8),
                      blurRadius: 8,
                      spreadRadius: 0.5,
                      offset: Offset.zero,
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.search_rounded,
                      color: _SearchPalette.primary,
                      size: 21,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        key: const ValueKey('medical-test-search-field'),
                        controller: controller,
                        focusNode: focusNode,
                        onChanged: onChanged,
                        textInputAction: TextInputAction.search,
                        onSubmitted: (_) => FocusScope.of(context).unfocus(),
                        cursorColor: _SearchPalette.primary,
                        autocorrect: false,
                        textCapitalization: TextCapitalization.none,
                        style: const TextStyle(
                          color: _SearchPalette.ink,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                        decoration: const InputDecoration(
                          hintText: 'Search tests or test codes',
                          hintStyle: TextStyle(
                            color: _SearchPalette.muted,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w500,
                          ),
                          filled: false,
                          fillColor: Colors.transparent,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          disabledBorder: InputBorder.none,
                          errorBorder: InputBorder.none,
                          focusedErrorBorder: InputBorder.none,
                          contentPadding: EdgeInsets.zero,
                          isDense: true,
                          isCollapsed: true,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SearchSection extends StatelessWidget {
  const _SearchSection({
    required this.child,
    required this.padding,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: _SearchPalette.surface,
      child: Padding(padding: padding, child: child),
    );
  }
}

class _SearchSectionDivider extends StatelessWidget {
  const _SearchSectionDivider();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 8,
      decoration: const BoxDecoration(
        color: _SearchPalette.background,
        border: Border.symmetric(
          horizontal: BorderSide(color: _SearchPalette.borderLight),
        ),
      ),
    );
  }
}

class _CategoryGrid extends StatelessWidget {
  const _CategoryGrid({
    required this.categories,
    required this.selected,
    required this.onSelected,
  });

  final List<MedicalTestCategorySummary> categories;
  final String? selected;
  final ValueChanged<String?> onSelected;

  @override
  Widget build(BuildContext context) {
    final visibleCategories = categories.take(5).toList(growable: false);

    return LayoutBuilder(
      builder: (context, constraints) {
        const spacing = 10.0;
        final tileWidth = (constraints.maxWidth - spacing) / 2;

        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            for (var index = 0; index <= visibleCategories.length; index++)
              SizedBox(
                width: tileWidth,
                child: _CategoryTile(
                  category: index == 0
                      ? null
                      : visibleCategories[index - 1].name,
                  selected:
                      selected ==
                      (index == 0
                          ? null
                          : visibleCategories[index - 1].name),
                  onTap: onSelected,
                ),
              ),
          ],
        );
      },
    );
  }
}

class _CategoryTile extends StatelessWidget {
  const _CategoryTile({
    required this.category,
    required this.selected,
    required this.onTap,
  });

  final String? category;
  final bool selected;
  final ValueChanged<String?> onTap;

  @override
  Widget build(BuildContext context) {
    final iconData = category == null
        ? Icons.grid_view_rounded
        : medicalTestCategoryStyle(category!).icon;

    return Semantics(
      selected: selected,
      button: true,
      label: category ?? 'All tests',
      child: Material(
        color: selected ? _SearchPalette.primarySoft : _SearchPalette.tile,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: () => onTap(category),
          borderRadius: BorderRadius.circular(14),
          child: AnimatedContainer(
            duration: HomeAnimations.fast,
            curve: HomeAnimations.standard,
            height: 60,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: selected
                    ? _SearchPalette.primary.withValues(alpha: .42)
                    : _SearchPalette.border,
                width: selected ? 1.2 : 1,
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: selected ? Colors.white : _SearchPalette.primarySoft,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    iconData,
                    color: selected
                        ? _SearchPalette.primaryDark
                        : _SearchPalette.primary,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    category ?? 'All tests',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: selected
                          ? _SearchPalette.primaryDark
                          : _SearchPalette.ink,
                      fontSize: 12.2,
                      height: 1.18,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                    ),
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

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: _SearchPalette.ink,
                  fontSize: 17.5,
                  height: 1.18,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -.22,
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 3),
                Text(
                  subtitle!,
                  style: const TextStyle(
                    color: _SearchPalette.text,
                    fontSize: 12.2,
                    height: 1.32,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (actionLabel != null && onAction != null) ...[
          const SizedBox(width: 10),
          TextButton(
            onPressed: onAction,
            style: TextButton.styleFrom(
              foregroundColor: _SearchPalette.primaryDark,
              backgroundColor: _SearchPalette.primarySoft,
              minimumSize: const Size(0, 32),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(99),
              ),
            ),
            child: Text(
              actionLabel!,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _RecentSearchStrip extends StatelessWidget {
  const _RecentSearchStrip({
    required this.searches,
    required this.onTap,
  });

  final List<RecentTestSearch> searches;
  final ValueChanged<RecentTestSearch> onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 112,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: searches.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          final search = searches[index];
          final iconData = medicalTestCategoryStyle(search.category).icon;

          return SizedBox(
            width: 82,
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () => onTap(search),
                borderRadius: BorderRadius.circular(14),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 2,
                    vertical: 4,
                  ),
                  child: Column(
                    children: [
                      Container(
                        width: 54,
                        height: 54,
                        decoration: BoxDecoration(
                          color: _SearchPalette.primarySoft,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: _SearchPalette.borderLight,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          iconData,
                          color: _SearchPalette.primary,
                          size: 24,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        search.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: _SearchPalette.ink,
                          fontSize: 11.2,
                          height: 1.2,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _SearchSuggestionRow extends StatelessWidget {
  const _SearchSuggestionRow({
    required this.result,
    required this.onTap,
    this.onUseSuggestion,
  });

  final MedicalTestSearchResult result;
  final VoidCallback onTap;
  final VoidCallback? onUseSuggestion;

  @override
  Widget build(BuildContext context) {
    final test = result.test;
    final iconData = medicalTestCategoryStyle(test.category).icon;
    final subtitle = test.sellingPrice == null
        ? test.category
        : '${test.category} · ${test.priceLabel}';

    return Material(
      color: _SearchPalette.surface,
      child: InkWell(
        key: ValueKey('search-result-${test.id}'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 70),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: _SearchPalette.primarySoft,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    iconData,
                    color: _SearchPalette.primary,
                    size: 21,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        test.displayName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: _SearchPalette.ink,
                          fontSize: 14.5,
                          height: 1.22,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: _SearchPalette.primary,
                          fontSize: 11.6,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                if (onUseSuggestion != null)
                  IconButton(
                    onPressed: onUseSuggestion,
                    tooltip: 'Use ${test.displayName}',
                    color: _SearchPalette.muted,
                    icon: const Icon(Icons.north_west_rounded, size: 22),
                  )
                else
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 10),
                    child: Icon(
                      Icons.chevron_right_rounded,
                      color: _SearchPalette.muted,
                      size: 22,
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

class _PopularTestGrid extends StatelessWidget {
  const _PopularTestGrid({
    required this.results,
    required this.onTap,
  });

  final List<MedicalTestSearchResult> results;
  final ValueChanged<MedicalTestSearchResult> onTap;

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: results.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        mainAxisExtent: 184,
      ),
      itemBuilder: (context, index) {
        final result = results[index];
        return _PopularTestCard(
          result: result,
          onTap: () => onTap(result),
        );
      },
    );
  }
}

class _PopularTestCard extends StatelessWidget {
  const _PopularTestCard({
    required this.result,
    required this.onTap,
  });

  final MedicalTestSearchResult result;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final test = result.test;
    final iconData = medicalTestCategoryStyle(test.category).icon;

    return Semantics(
      button: true,
      label: 'Open ${test.displayName} details',
      child: Material(
        color: _SearchPalette.surface,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          key: ValueKey('popular-test-${test.id}'),
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Ink(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: _SearchPalette.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: _SearchPalette.border),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x0A0F2D59),
                  blurRadius: 12,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: _SearchPalette.primarySoft,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        iconData,
                        color: _SearchPalette.primary,
                        size: 20,
                      ),
                    ),
                    const Spacer(),
                    Tooltip(
                      message: test.labVisitRequired
                          ? 'Lab visit required'
                          : 'Home collection',
                      child: Container(
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(
                          color: _SearchPalette.tile,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: _SearchPalette.borderLight,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          test.labVisitRequired
                              ? Icons.apartment_rounded
                              : Icons.home_outlined,
                          color: _SearchPalette.text,
                          size: 14,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 9),
                Text(
                  test.displayName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _SearchPalette.ink,
                    fontSize: 13.2,
                    height: 1.22,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -.12,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  test.category,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _SearchPalette.primary,
                    fontSize: 10.8,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Spacer(),
                Row(
                  children: [
                    Expanded(
                      child: MedicalTestPrice(
                        test: test,
                        showMrpLabel: false,
                        mrpFontSize: 9.2,
                        priceFontSize: 13.8,
                        priceColor: _SearchPalette.ink,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: _SearchPalette.primarySoft,
                        borderRadius: BorderRadius.circular(9),
                      ),
                      alignment: Alignment.center,
                      child: const Icon(
                        Icons.arrow_forward_rounded,
                        color: _SearchPalette.primaryDark,
                        size: 14,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PrescriptionSearchCard extends StatelessWidget {
  const _PrescriptionSearchCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: HomeColors.accentSoft,
      borderRadius: BorderRadius.circular(17),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(17),
        splashColor: HomeColors.accent.withValues(alpha: .10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(17),
            border: Border.all(color: const Color(0xFFF0DDE1)),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                child: const TestifiedGlyph(
                  type: TestifiedGlyphType.prescription,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Not sure which test?',
                      style: TextStyle(
                        color: _SearchPalette.ink,
                        fontSize: 13.8,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    SizedBox(height: 3),
                    Text(
                      'Upload a prescription for a verified test list.',
                      style: TextStyle(
                        color: _SearchPalette.text,
                        fontSize: 11.6,
                        height: 1.32,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Icon(
                Icons.arrow_forward_rounded,
                color: HomeColors.accentDark,
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SearchShimmerScope extends StatefulWidget {
  const _SearchShimmerScope({required this.child});

  final Widget child;

  @override
  State<_SearchShimmerScope> createState() => _SearchShimmerScopeState();
}

class _SearchShimmerScopeState extends State<_SearchShimmerScope>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1250),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _SearchShimmerInherited(
      animation: _controller,
      child: widget.child,
    );
  }
}

class _SearchShimmerInherited extends InheritedNotifier<Animation<double>> {
  const _SearchShimmerInherited({
    required Animation<double> animation,
    required super.child,
  }) : super(notifier: animation);

  static Animation<double>? of(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<_SearchShimmerInherited>()
        ?.notifier;
  }
}

class _ShimmerBar extends StatelessWidget {
  const _ShimmerBar({
    required this.height,
    this.width,
    this.radius = 6,
  });

  final double? width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final animation = _SearchShimmerInherited.of(context);
    final box = Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: _SearchPalette.shimmerBase,
        borderRadius: BorderRadius.circular(radius),
      ),
    );

    if (animation == null) return box;

    return AnimatedBuilder(
      animation: animation,
      child: box,
      builder: (context, child) {
        final shift = -1.2 + (animation.value * 2.4);
        return ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (bounds) {
            return LinearGradient(
              begin: Alignment(shift - 0.85, 0),
              end: Alignment(shift + 0.85, 0),
              colors: const [
                _SearchPalette.shimmerBase,
                _SearchPalette.shimmerHighlight,
                _SearchPalette.shimmerBase,
              ],
              stops: const [0.0, 0.5, 1.0],
            ).createShader(bounds);
          },
          child: child,
        );
      },
    );
  }
}

class _IdleSearchSkeleton extends StatelessWidget {
  const _IdleSearchSkeleton({required this.hasRecentSearches});

  final bool hasRecentSearches;

  @override
  Widget build(BuildContext context) {
    return _SearchShimmerScope(
      child: ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: EdgeInsets.zero,
        children: [
          if (hasRecentSearches) ...[
            const _SearchSection(
              padding: EdgeInsets.fromLTRB(16, 18, 16, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _ShimmerBar(width: 132, height: 18, radius: 6),
                  SizedBox(height: 12),
                  _RecentSearchStripSkeleton(),
                ],
              ),
            ),
            const _SearchSectionDivider(),
          ],
          const _SearchSection(
            padding: EdgeInsets.fromLTRB(16, 18, 16, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _ShimmerBar(width: 158, height: 18, radius: 6),
                SizedBox(height: 6),
                _ShimmerBar(width: 224, height: 12, radius: 5),
                SizedBox(height: 14),
                _CategoryGridSkeleton(),
              ],
            ),
          ),
          const _SearchSectionDivider(),
          const _SearchSection(
            padding: EdgeInsets.fromLTRB(16, 20, 16, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _ShimmerBar(width: 118, height: 18, radius: 6),
                SizedBox(height: 6),
                _ShimmerBar(width: 242, height: 12, radius: 5),
                SizedBox(height: 14),
                _PopularTestGridSkeleton(),
                SizedBox(height: 20),
                _PrescriptionCardSkeleton(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RecentSearchStripSkeleton extends StatelessWidget {
  const _RecentSearchStripSkeleton();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 112,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: 4,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (_, _) => const SizedBox(
          width: 82,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 2, vertical: 4),
            child: Column(
              children: [
                _ShimmerBar(width: 54, height: 54, radius: 16),
                SizedBox(height: 8),
                _ShimmerBar(width: 60, height: 10, radius: 4),
                SizedBox(height: 5),
                _ShimmerBar(width: 42, height: 10, radius: 4),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CategoryGridSkeleton extends StatelessWidget {
  const _CategoryGridSkeleton();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const spacing = 10.0;
        final tileWidth = (constraints.maxWidth - spacing) / 2;

        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            for (var index = 0; index < 6; index++)
              SizedBox(
                width: tileWidth,
                child: const _CategoryTileSkeleton(),
              ),
          ],
        );
      },
    );
  }
}

class _CategoryTileSkeleton extends StatelessWidget {
  const _CategoryTileSkeleton();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 60,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: _SearchPalette.tile,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _SearchPalette.border),
      ),
      child: const Row(
        children: [
          _ShimmerBar(width: 34, height: 34, radius: 10),
          SizedBox(width: 9),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _ShimmerBar(height: 11, radius: 4),
                SizedBox(height: 5),
                FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: 0.62,
                  child: _ShimmerBar(height: 10, radius: 4),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PopularTestGridSkeleton extends StatelessWidget {
  const _PopularTestGridSkeleton();

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: 4,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        mainAxisExtent: 184,
      ),
      itemBuilder: (_, _) => const _PopularTestCardSkeleton(),
    );
  }
}

class _PopularTestCardSkeleton extends StatelessWidget {
  const _PopularTestCardSkeleton();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _SearchPalette.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _SearchPalette.border),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _ShimmerBar(width: 38, height: 38, radius: 12),
              Spacer(),
              _ShimmerBar(width: 26, height: 26, radius: 8),
            ],
          ),
          SizedBox(height: 11),
          _ShimmerBar(height: 13, radius: 4),
          SizedBox(height: 6),
          FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: 0.68,
            child: _ShimmerBar(height: 13, radius: 4),
          ),
          SizedBox(height: 8),
          FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: 0.52,
            child: _ShimmerBar(height: 10, radius: 4),
          ),
          Spacer(),
          Row(
            children: [
              _ShimmerBar(width: 44, height: 14, radius: 5),
              SizedBox(width: 6),
              _ShimmerBar(width: 30, height: 11, radius: 4),
              Spacer(),
              _ShimmerBar(width: 26, height: 26, radius: 9),
            ],
          ),
        ],
      ),
    );
  }
}

class _PrescriptionCardSkeleton extends StatelessWidget {
  const _PrescriptionCardSkeleton();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: HomeColors.accentSoft.withValues(alpha: .55),
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: const Color(0xFFF0DDE1)),
      ),
      child: const Row(
        children: [
          _ShimmerBar(width: 40, height: 40, radius: 12),
          SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: 0.58,
                  child: _ShimmerBar(height: 13, radius: 4),
                ),
                SizedBox(height: 6),
                FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: 0.88,
                  child: _ShimmerBar(height: 10, radius: 4),
                ),
              ],
            ),
          ),
          SizedBox(width: 8),
          _ShimmerBar(width: 20, height: 20, radius: 6),
        ],
      ),
    );
  }
}

class _SuggestionListSkeleton extends StatelessWidget {
  const _SuggestionListSkeleton();

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: _SearchPalette.surface,
      child: _SearchShimmerScope(
        child: ListView.separated(
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 28),
          itemCount: 6,
          separatorBuilder: (_, _) => const Divider(
            height: 1,
            indent: 68,
            endIndent: 8,
            color: _SearchPalette.borderLight,
          ),
          itemBuilder: (_, index) {
            final titleFactor = index.isEven ? 0.72 : 0.56;
            final subFactor = index.isEven ? 0.44 : 0.36;
            return ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 70),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
                child: Row(
                  children: [
                    const _ShimmerBar(width: 44, height: 44, radius: 12),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          FractionallySizedBox(
                            alignment: Alignment.centerLeft,
                            widthFactor: titleFactor,
                            child: const _ShimmerBar(height: 14, radius: 5),
                          ),
                          const SizedBox(height: 7),
                          FractionallySizedBox(
                            alignment: Alignment.centerLeft,
                            widthFactor: subFactor,
                            child: const _ShimmerBar(height: 11, radius: 4),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 14),
                    const _ShimmerBar(width: 22, height: 22, radius: 6),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _SearchError extends StatelessWidget {
  const _SearchError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: _SearchPalette.surface,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.cloud_off_rounded,
                color: _SearchPalette.muted,
                size: 46,
              ),
              const SizedBox(height: 14),
              const Text(
                'Search is temporarily unavailable',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: _SearchPalette.ink,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: onRetry,
                style: FilledButton.styleFrom(
                  backgroundColor: _SearchPalette.primary,
                ),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Try again'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptySearchState extends StatelessWidget {
  const _EmptySearchState({required this.query, required this.onUpload});

  final String query;
  final VoidCallback onUpload;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: _SearchPalette.surface,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 68,
                height: 68,
                decoration: const BoxDecoration(
                  color: _SearchPalette.primarySoft,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.search_off_rounded,
                  color: _SearchPalette.primary,
                  size: 32,
                ),
              ),
              const SizedBox(height: 18),
              Text(
                query.isEmpty
                    ? 'No tests in this category'
                    : 'No test found for “$query”',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: _SearchPalette.ink,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 7),
              const Text(
                'Try the test’s full name or code, or upload your prescription.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: _SearchPalette.text,
                  fontSize: 13,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 18),
              OutlinedButton.icon(
                onPressed: onUpload,
                style: OutlinedButton.styleFrom(
                  foregroundColor: _SearchPalette.primary,
                  side: const BorderSide(color: _SearchPalette.border),
                ),
                icon: const TestifiedGlyph(
                  type: TestifiedGlyphType.prescription,
                  size: 19,
                ),
                label: const Text('Upload prescription'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SearchPalette {
  const _SearchPalette._();

  static const background = HomeColors.background;
  static const surface = HomeColors.cardWhite;
  static const tile = HomeColors.surfaceSoft;
  static const header = HomeColors.cardWhite;
  static const headerBorder = HomeColors.border;
  static const ink = HomeColors.navy;
  static const text = HomeColors.textSecondary;
  static const muted = HomeColors.textMuted;
  static const border = HomeColors.border;
  static const borderLight = HomeColors.borderLight;
  static const primary = HomeColors.primary;
  static const primaryDark = HomeColors.primaryDark;
  static const primarySoft = HomeColors.primarySoft;
  static const searchBorder = Color(0xFFB7CBE6);
  static const shimmerBase = Color(0xFFE7ECF3);
  static const shimmerHighlight = Color(0xFFF6F8FC);
}
