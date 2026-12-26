import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/models/models.dart';
import 'hero_watchlist_button.dart';
import '../../../shared/theme/app_colors.dart';

/// Mirrors home.js's `buildHero()` / dots / `setInterval` auto-advance.
class HeroCarousel extends StatefulWidget {
  const HeroCarousel({
    super.key,
    required this.items,
    required this.onTap,
    required this.provider,
    this.autoplay = true,
  });

  /// The source the items were listed from, which saving one needs.
  final String provider;
  final bool autoplay;

  final List<Show> items;
  final void Function(Show show) onTap;

  @override
  State<HeroCarousel> createState() => _HeroCarouselState();
}

class _HeroCarouselState extends State<HeroCarousel> {
  late final PageController _controller = PageController();
  final _carouselNode = FocusNode(debugLabel: 'hero');
  // Skipped by traversal, so arriving from below lands on the banner; "down"
  // from the banner is what reaches it.
  final _saveNode =
      FocusNode(debugLabel: 'hero-watchlist', skipTraversal: true);
  Timer? _timer;
  int _index = 0;
  bool _focused = false;

  /// Whether focus is anywhere on the banner, its bookmark included.
  bool _engaged = false;

  @override
  void initState() {
    super.initState();
    _startAutoAdvance();
  }

  void _startAutoAdvance() {
    _timer?.cancel();
    // Paused while focused so a D-pad user isn't fighting the auto-advance
    // while trying to page manually (see _pageBy), and so OK on the bookmark
    // saves the title that was on screen when they got there.
    if (widget.items.length <= 1 || _engaged || !widget.autoplay) return;
    _timer = Timer.periodic(const Duration(seconds: 6), (_) {
      if (!mounted || !_controller.hasClients) return;
      final next = (_index + 1) % widget.items.length;
      _controller.animateToPage(next,
          duration: const Duration(milliseconds: 500), curve: Curves.easeInOut);
    });
  }

  void _handleFocusChange(bool focused) {
    setState(() => _focused = focused);
  }

  void _pageBy(int delta) {
    if (!_controller.hasClients || widget.items.length <= 1) return;
    final next = (_index + delta) % widget.items.length;
    _controller.animateToPage(next < 0 ? next + widget.items.length : next,
        duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
  }

  @override
  void didUpdateWidget(covariant HeroCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.items != widget.items) _index = 0;
    if (oldWidget.items != widget.items ||
        oldWidget.autoplay != widget.autoplay) {
      _startAutoAdvance();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    _carouselNode.dispose();
    _saveNode.dispose();
    super.dispose();
  }

  /// Traversal remembers the way it came and would take "up" straight back to
  /// the bookmark; forgetting that lands on the banner, like any other arrival.
  void _leaveSaveDownwards() {
    final scope = _saveNode.nearestScope;
    _saveNode.focusInDirection(TraversalDirection.down);
    if (scope != null) {
      FocusTraversalGroup.maybeOfNode(_saveNode)?.invalidateScopeData(scope);
    }
  }

  // Bound via Shortcuts/Actions, not a raw key listener, so these win over
  // Flutter's default arrow-key focus traversal once this widget has focus —
  // same reasoning as the watch screen's transport shortcuts.
  Map<ShortcutActivator, Intent> get _carouselShortcuts => {
        const SingleActivator(LogicalKeyboardKey.arrowLeft):
            const _PageIntent(-1),
        const SingleActivator(LogicalKeyboardKey.arrowRight):
            const _PageIntent(1),
        const SingleActivator(LogicalKeyboardKey.arrowDown):
            const _ToSaveIntent(),
      };

  Map<Type, Action<Intent>> get _carouselActions => {
        _PageIntent: CallbackAction<_PageIntent>(
          onInvoke: (intent) => _pageBy(intent.delta),
        ),
        // The button lies inside the banner's rectangle, where directional
        // traversal never looks, so "down" has to hand focus to it.
        _ToSaveIntent: CallbackAction<_ToSaveIntent>(
          onInvoke: (_) => _saveNode.context != null
              ? _saveNode.requestFocus()
              : _carouselNode.focusInDirection(TraversalDirection.down),
        ),
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) => widget.onTap(widget.items[_index]),
        ),
      };

  @override
  Widget build(BuildContext context) {
    if (widget.items.isEmpty) return const SizedBox.shrink();

    final size = MediaQuery.sizeOf(context);
    final wide = size.width >= 700;
    final height = (size.height * (wide ? 0.74 : 0.68)).clamp(340.0, 640.0);
    final current = widget.items[_index.clamp(0, widget.items.length - 1)];

    // Coming back up with a remote, traversal scrolls only far enough to show
    // the focused control, which leaves the title above the screen.
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: (focused) {
        _engaged = focused;
        _startAutoAdvance();
        if (!focused) return;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          Scrollable.ensureVisible(this.context,
              duration: const Duration(milliseconds: 200));
        });
      },
      child: SizedBox(
      height: height,
      child: Stack(
        children: [
          _carousel(context, wide),
          Positioned(
            left: wide ? 48 : 20,
            right: wide ? null : 20,
            bottom: wide ? 28 : 30,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Lit while the banner holds focus; OK on the banner is what
                // presses it, so it takes no focus of its own.
                ExcludeFocus(
                  child: FilledButton.icon(
                    style: _focused
                        ? FilledButton.styleFrom(
                            backgroundColor:
                                Theme.of(context).colorScheme.primary)
                        : null,
                    onPressed: () => widget.onTap(current),
                    icon: const Icon(Icons.arrow_forward_rounded),
                    iconAlignment: IconAlignment.end,
                    label: const Text('View title'),
                  ),
                ),
                const SizedBox(width: 10),
                CallbackShortcuts(
                  bindings: {
                    for (final key in [
                      LogicalKeyboardKey.arrowUp,
                      LogicalKeyboardKey.arrowLeft,
                    ])
                      SingleActivator(key): _carouselNode.requestFocus,
                    const SingleActivator(LogicalKeyboardKey.arrowDown):
                        _leaveSaveDownwards,
                  },
                  child: HeroWatchlistButton(
                    focusNode: _saveNode,
                    provider: widget.provider,
                    showId: current.id,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      ),
    );
  }

  Widget _carousel(BuildContext context, bool wide) {
    return Shortcuts(
      shortcuts: _carouselShortcuts,
      child: Actions(
        actions: _carouselActions,
        child: Focus(
          focusNode: _carouselNode,
          onFocusChange: _handleFocusChange,
          child: Stack(
            fit: StackFit.expand,
            children: [
              PageView.builder(
                controller: _controller,
                itemCount: widget.items.length,
                onPageChanged: (i) => setState(() => _index = i),
                itemBuilder: (context, i) {
                  final show = widget.items[i];
                  return GestureDetector(
                    onTap: () => widget.onTap(show),
                    child: _HeroSlide(show: show, wide: wide),
                  );
                },
              ),
              Positioned(
                bottom: wide ? 40 : 10,
                left: wide ? null : 0,
                right: wide ? 32 : 0,
                width: wide ? 260 : null,
                // `items` is a whole provider category, so the marks can be
                // wider than the space: scaleDown only acts when they are.
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: wide ? Alignment.centerRight : Alignment.center,
                  child: Row(
                    children: List.generate(widget.items.length, (i) {
                      final active = i == _index;
                      return AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        width: active ? 22 : 8,
                        height: 3,
                        color: active ? Colors.white : Colors.white30,
                      );
                    }),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One banner. A phone is close to a poster's shape, so the poster fills it.
/// A wide screen is not: it takes the title's banner, and without one shows
/// the whole poster to the side of an enlargement of itself.
class _HeroSlide extends StatelessWidget {
  const _HeroSlide({required this.show, required this.wide});

  final Show show;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ground = theme.scaffoldBackgroundColor;
    final banner = switch (show) {
      Movie(:final banner) => banner,
      TvShow(:final banner) => banner,
      _ => null,
    };
    final poster = show.poster;
    final beside = wide && banner == null && poster != null;
    final url = wide ? banner ?? poster : poster ?? banner;

    Widget art(String source, {int? cacheWidth}) => CachedNetworkImage(
          imageUrl: source,
          fit: BoxFit.cover,
          alignment: Alignment.topCenter,
          memCacheWidth: cacheWidth,
          errorWidget: (_, __, ___) =>
              const ColoredBox(color: AppColors.raised),
        );

    Widget fade(Alignment from, Alignment to, List<Color> colors,
            List<double> stops) =>
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
                begin: from, end: to, colors: colors, stops: stops),
          ),
        );

    return Stack(
      fit: StackFit.expand,
      children: [
        if (url == null)
          const ColoredBox(color: AppColors.raised)
        else if (beside)
          RepaintBoundary(
            child: ClipRect(
              child: ImageFiltered(
                imageFilter: ImageFilter.blur(
                    sigmaX: 40, sigmaY: 40, tileMode: TileMode.clamp),
                child: art(url, cacheWidth: 64),
              ),
            ),
          )
        else
          art(url),
        fade(
            Alignment.topCenter,
            Alignment.bottomCenter,
            [Colors.transparent, ground.withValues(alpha: 0.72), ground],
            const [0.4, 0.74, 1]),
        if (wide)
          fade(
              Alignment.centerLeft,
              Alignment.centerRight,
              [ground.withValues(alpha: 0.85), Colors.transparent],
              const [0, 0.65]),
        if (beside)
          Positioned(
            right: 48,
            top: 32,
            bottom: 76,
            child: AspectRatio(
              aspectRatio: 2 / 3,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppRadii.panel),
                child: art(poster),
              ),
            ),
          ),
        Positioned(
          left: wide ? 48 : 24,
          right: wide ? MediaQuery.sizeOf(context).width * 0.4 : 24,
          bottom: wide ? 92 : 92,
          child: Text(
            show.title,
            textAlign: wide ? TextAlign.left : TextAlign.center,
            style: wide
                ? theme.textTheme.displayLarge
                : theme.textTheme.displaySmall,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

class _PageIntent extends Intent {
  const _PageIntent(this.delta);

  final int delta;
}

class _ToSaveIntent extends Intent {
  const _ToSaveIntent();
}
