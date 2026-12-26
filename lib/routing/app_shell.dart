import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../shared/tv.dart';
import '../shared/widgets/app_logo.dart';
import '../state/auth_providers.dart';
import '../shared/theme/app_colors.dart';

/// Chrome around the five top-level destinations.
///
/// Mirrors the web frontend's responsive nav: a bottom bar on phones, a top
/// nav row from 900px up (the same breakpoint `home.css` switches at), and a
/// persistent D-pad-navigable side rail on Android TV (see [isTv]).
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key, required this.child});

  final Widget child;

  static const _destinations = <_Destination>[
    _Destination('/', 'Home', Icons.home_outlined, Icons.home),
    _Destination(
        '/catalog', 'Catalog', Icons.grid_view_outlined, Icons.grid_view),
    _Destination('/search', 'Search', Icons.search_outlined, Icons.search),
    _Destination(
        '/downloads', 'Downloads', Icons.download_outlined, Icons.download),
    _Destination('/account', 'Account', Icons.person_outline, Icons.person),
  ];

  /// Reachable from the top bar's [IconButton]s on touch/desktop. The TV rail
  /// replaces that bar entirely, so they have to appear there too or they
  /// become unreachable with a remote — there is no other route to them.
  static const _extras = <_Destination>[
    _Destination('/providers', 'Providers', Icons.video_library_outlined,
        Icons.video_library),
    _Destination('/rooms', 'Parties', Icons.groups_outlined, Icons.groups),
  ];

  static int _indexOf(String location) {
    // Longest match first so '/catalog' doesn't get swallowed by '/'.
    var best = 0;
    var bestLength = 0;
    for (var i = 0; i < _destinations.length; i++) {
      final path = _destinations[i].path;
      final matches = path == '/' ? location == '/' : location.startsWith(path);
      if (matches && path.length >= bestLength) {
        best = i;
        bestLength = path.length;
      }
    }
    return best;
  }

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  /// One per nav item, kept on the state so they survive the rebuild every
  /// route change causes — [_escapeToNav] has to be able to hand focus to a
  /// specific one from outside the widget that owns it.
  late final List<FocusNode> _navFocusNodes = List.generate(
    AppShell._destinations.length + AppShell._extras.length,
    (i) => FocusNode(debugLabel: 'nav $i'),
  );

  /// Wraps the page on a TV, to find its cards from the rail.
  final _pageNode = FocusNode(
      debugLabel: 'page', canRequestFocus: false, skipTraversal: true);

  /// Where Left last left the page from.
  FocusNode? _leftFrom;

  @override
  void dispose() {
    for (final node in _navFocusNodes) {
      node.dispose();
    }
    _pageNode.dispose();
    super.dispose();
  }

  /// Puts focus on the nav item for the current route.
  ///
  /// See [_DirectionalEscapeAction] for why this can't be left to ordinary
  /// directional traversal.
  void _escapeToNav(int index) {
    if (index < 0 || index >= _navFocusNodes.length) return;
    _leftFrom = primaryFocus;
    _navFocusNodes[index].requestFocus();
  }

  /// Right from the rail: back to where Left left the page, otherwise the
  /// leftmost control on screen.
  ///
  /// Default traversal can't do either. It counts cards scrolled out of their
  /// row, so it lands mid-row, or moves the row under the viewer.
  void _enterPage() {
    final width = MediaQuery.sizeOf(context).width;
    final height = MediaQuery.sizeOf(context).height;
    final rail = primaryFocus?.rect;
    if (rail == null) return;
    bool onScreen(FocusNode node) =>
        node.context != null &&
        node.rect.left >= rail.right &&
        node.rect.center.dx < width &&
        node.rect.bottom > 0 &&
        node.rect.top < height;
    final nodes = _pageNode.traversalDescendants
        .where((node) => node is! FocusScopeNode && onScreen(node))
        .toList();
    if (nodes.contains(_leftFrom)) {
      _leftFrom!.requestFocus();
      return;
    }
    if (nodes.isEmpty) return;
    // Level with the rail item first, then nearest to it.
    double gap(FocusNode node) =>
        (node.rect.center.dy - rail.center.dy).abs();
    nodes.sort((a, b) {
      final byLeft = a.rect.left.compareTo(b.rect.left);
      // Cards in one column differ by a pixel or two once scaled.
      if ((a.rect.left - b.rect.left).abs() > 24) return byLeft;
      return gap(a).compareTo(gap(b));
    });
    nodes.first.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final location = GoRouterState.of(context).uri.path;
    final index = AppShell._indexOf(location);
    final isWide = MediaQuery.sizeOf(context).width >= 900;

    void go(int i) => context.go(AppShell._destinations[i].path);

    // ── The scope wall ───────────────────────────────────────
    //
    // `ShellRoute` has its own navigatorKey, so [widget.child] is a nested
    // [Navigator] and each page inside it lives in that route's own
    // [FocusScope]. Directional traversal never crosses a focus scope
    // boundary: `inDirection` only ever considers `nearestScope`'s
    // descendants, and from inside the page that scope stops short of the
    // nav chrome. So no number of D-pad presses could ever reach the top bar
    // or the side rail — the topmost row of the page was simply the ceiling.
    //
    // (The reverse works unaided: the nav lives in the *root* scope, whose
    // descendants do include the nested one, so pressing back into the page
    // needs no help.)
    //
    // Overriding [DirectionalFocusIntent] here catches the presses that
    // traversal declined to act on and hands focus across the wall by hand.
    // This sits below Flutter's app-level default action and above the page,
    // so it wins for anything focused inside the page — but stays below
    // [EditableText]'s own action, which keeps arrow keys working as caret
    // movement inside a text field (see the shortcuts in app.dart for how a
    // remote gets *out* of one).
    Widget content(TraversalDirection escapeDirection) => Actions(
          actions: <Type, Action<Intent>>{
            DirectionalFocusIntent: _DirectionalEscapeAction(
              escapeDirection: escapeDirection,
              onEscape: () => _escapeToNav(index),
            ),
          },
          child: widget.child,
        );

    if (isTv(context)) {
      // The sections replace each other rather than stacking, so without this
      // Back on a remote would leave the app from any of them.
      return PopScope(
        canPop: index == 0,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) go(0);
        },
        child: Scaffold(
          body: Row(
            children: [
              Actions(
                actions: <Type, Action<Intent>>{
                  DirectionalFocusIntent: _RailAction(onRight: _enterPage),
                },
                child: _TvNavRail(
                  destinations: AppShell._destinations,
                  extras: AppShell._extras,
                  selectedIndex: index,
                  onSelected: go,
                  onExtraSelected: (i) =>
                      context.push(AppShell._extras[i].path),
                  focusNodes: _navFocusNodes,
                ),
              ),
              Expanded(
                child: Focus(
                  focusNode: _pageNode,
                  child: FocusTraversalGroup(
                    child: content(TraversalDirection.left),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (isWide) {
      return Scaffold(
        appBar: _WideNavBar(
          destinations: AppShell._destinations,
          selectedIndex: index,
          onSelected: go,
          focusNodes: _navFocusNodes,
        ),
        body: content(TraversalDirection.up),
      );
    }

    return Scaffold(
      // The bottom bar is a touch affordance on a phone; there's no D-pad
      // case to escape into, so the page keeps the default traversal.
      body: widget.child,
      // A floating dock rather than a full-width bar.
      bottomNavigationBar: _Dock(
        destinations: AppShell._destinations,
        selectedIndex: index,
        onSelected: go,
      ),
    );
  }
}

/// The phone's navigation: the current destination opens into a pill holding
/// its icon and name on one line, the others stay icons. Five equal columns
/// are too narrow for "Downloads" under its icon.
class _Dock extends StatelessWidget {
  const _Dock({
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
  });

  final List<_Destination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  static const _duration = Duration(milliseconds: 380);
  static const _curve = Curves.easeInOutCubicEmphasized;
  static const _openWidth = 136.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final duration =
        MediaQuery.disableAnimationsOf(context) ? Duration.zero : _duration;

    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1,
      child: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 6, 16, 10),
        // Without this the bar would take all the height it is offered.
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Material(
              color: theme.colorScheme.surfaceContainerHighest,
              shape: const StadiumBorder(),
              child: Padding(
                // The same on every side, so the pill never touches the ends.
                padding: const EdgeInsets.all(8),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final closed = (constraints.maxWidth - _openWidth) /
                        (destinations.length - 1);
                    return Row(
                      children: [
                        for (var i = 0; i < destinations.length; i++)
                          AnimatedContainer(
                            duration: duration,
                            curve: _curve,
                            width: i == selectedIndex ? _openWidth : closed,
                            height: 48,
                            child: _DockItem(
                              destination: destinations[i],
                              selected: i == selectedIndex,
                              duration: duration,
                              onTap: () => onSelected(i),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DockItem extends StatelessWidget {
  const _DockItem({
    required this.destination,
    required this.selected,
    required this.duration,
    required this.onTap,
  });

  final _Destination destination;
  final bool selected;
  final Duration duration;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      selected: selected,
      label: destination.label,
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: selected ? 1 : 0),
          duration: duration,
          curve: _Dock._curve,
          builder: (context, t, _) {
            final ink = Color.lerp(AppColors.muted, Colors.black, t);
            return DecoratedBox(
              decoration: ShapeDecoration(
                color: Colors.white.withValues(alpha: t.clamp(0, 1)),
                shape: const StadiumBorder(),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    selected ? destination.selectedIcon : destination.icon,
                    color: ink,
                  ),
                  Flexible(
                    child: ClipRect(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        widthFactor: t.clamp(0, 1),
                        child: Padding(
                          padding: const EdgeInsets.only(left: 8),
                          child: Text(
                            destination.label,
                            maxLines: 1,
                            softWrap: false,
                            overflow: TextOverflow.fade,
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: ink,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Moves focus the usual way, and when that fails *because there is nothing
/// left in this focus scope*, calls [onEscape].
///
/// A plain `Focus`/`Shortcuts` can't express this: the decision depends on
/// whether traversal actually moved, which is only known after trying.
/// [FocusNode.focusInDirection] reports exactly that.
class _DirectionalEscapeAction extends Action<DirectionalFocusIntent> {
  _DirectionalEscapeAction({
    required this.escapeDirection,
    required this.onEscape,
  });

  /// The one direction that leads to the nav chrome — up to a top bar, left
  /// to a side rail. Running out of room in any other direction is just the
  /// edge of the page and should do nothing.
  final TraversalDirection escapeDirection;
  final VoidCallback onEscape;

  @override
  void invoke(DirectionalFocusIntent intent) {
    final node = primaryFocus;
    if (node == null || node.context == null) return;
    if (!_atRowEnd(node, intent.direction) &&
        node.focusInDirection(intent.direction)) {
      return;
    }
    if (intent.direction == escapeDirection) onEscape();
  }

  /// Whether [node] is the last one that way in a sideways-scrolling row.
  ///
  /// Traversal doesn't stop there by itself: with nothing left beside it, it
  /// picks a card scrolled off screen in another row.
  static bool _atRowEnd(FocusNode node, TraversalDirection direction) {
    final left = direction == TraversalDirection.left;
    if (!left && direction != TraversalDirection.right) return false;
    final row = Scrollable.maybeOf(node.context!, axis: Axis.horizontal);
    // A tab view scrolls sideways too, but its pages are not rows of cards.
    if (row == null || row.position is PageMetrics) return false;
    final from = node.rect;
    return !(node.nearestScope?.traversalDescendants ?? const []).any((other) =>
        other != node &&
        other.rect.top < from.bottom &&
        other.rect.bottom > from.top &&
        (left
            ? other.rect.center.dx < from.center.dx
            : other.rect.center.dx > from.center.dx));
  }
}

/// The rail's arrows: up and down as usual, right into the page, and nothing
/// to the left of it.
class _RailAction extends Action<DirectionalFocusIntent> {
  _RailAction({required this.onRight});

  final VoidCallback onRight;

  @override
  void invoke(DirectionalFocusIntent intent) {
    switch (intent.direction) {
      case TraversalDirection.right:
        onRight();
      case TraversalDirection.left:
        break;
      case TraversalDirection.up:
      case TraversalDirection.down:
        primaryFocus?.focusInDirection(intent.direction);
    }
  }
}

/// Persistent left-edge nav for D-pad use: up/down cycles destinations, right
/// hands focus into the content pane. A plain [NavigationRail] doesn't expose
/// per-item autofocus, so this is a small hand-rolled equivalent instead.
class _TvNavRail extends StatelessWidget {
  const _TvNavRail({
    required this.destinations,
    required this.extras,
    required this.selectedIndex,
    required this.onSelected,
    required this.onExtraSelected,
    required this.focusNodes,
  });

  final List<_Destination> destinations;
  final List<_Destination> extras;

  /// Destinations first, then extras — the same order [AppShell] allocates
  /// them in, so index `i` here is index `i` there.
  final List<FocusNode> focusNodes;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final ValueChanged<int> onExtraSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return FocusTraversalGroup(
      child: Container(
        width: 96,
        color: theme.scaffoldBackgroundColor,
        child: SafeArea(
          // Scrollable so a 720p panel (or a large system font) can still
          // reach the last item instead of overflowing it off the bottom.
          child: SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: MediaQuery.sizeOf(context).height -
                    MediaQuery.paddingOf(context).vertical,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < destinations.length; i++)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: _TvNavRailItem(
                        destination: destinations[i],
                        selected: i == selectedIndex,
                        autofocus: i == selectedIndex,
                        focusNode: focusNodes[i],
                        onTap: () => onSelected(i),
                      ),
                    ),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                    child: Divider(height: 1),
                  ),
                  for (var i = 0; i < extras.length; i++)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: _TvNavRailItem(
                        destination: extras[i],
                        selected: false,
                        autofocus: false,
                        focusNode: focusNodes[destinations.length + i],
                        onTap: () => onExtraSelected(i),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TvNavRailItem extends StatefulWidget {
  const _TvNavRailItem({
    required this.destination,
    required this.selected,
    required this.autofocus,
    required this.focusNode,
    required this.onTap,
  });

  final _Destination destination;
  final bool selected;
  final bool autofocus;
  final FocusNode focusNode;
  final VoidCallback onTap;

  @override
  State<_TvNavRailItem> createState() => _TvNavRailItemState();
}

class _TvNavRailItemState extends State<_TvNavRailItem> {
  bool _focused = false;

  void _handleFocusChange(bool focused) {
    setState(() => _focused = focused);
    // The rail scrolls when it doesn't fit; a focused-but-offscreen item
    // would otherwise be unreachable-looking (see TvFocusable).
    if (!focused) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Scrollable.ensureVisible(context,
          alignment: 0.5, duration: const Duration(milliseconds: 200));
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = _focused || widget.selected ? Colors.black : theme.hintColor;
    return FocusableActionDetector(
      focusNode: widget.focusNode,
      autofocus: widget.autofocus,
      onFocusChange: _handleFocusChange,
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) {
          widget.onTap();
          return null;
        }),
      },
      mouseCursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: 80,
          padding: const EdgeInsets.symmetric(vertical: 8),
          // Solid while focused or current: from across a room an outline
          // is not a legible answer to "what will OK press?".
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadii.panel),
            color: _focused
                ? theme.colorScheme.primary
                : widget.selected
                    ? Colors.white
                    : null,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                widget.selected
                    ? widget.destination.selectedIcon
                    : widget.destination.icon,
                color: color,
              ),
              const SizedBox(height: 4),
              Text(
                widget.destination.label,
                style: theme.textTheme.labelSmall?.copyWith(color: color),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Destination {
  const _Destination(this.path, this.label, this.icon, this.selectedIcon);

  final String path;
  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

class _WideNavBar extends ConsumerWidget implements PreferredSizeWidget {
  const _WideNavBar({
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
    required this.focusNodes,
  });

  final List<_Destination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  /// Only the first [destinations.length] are used here; the extras are
  /// [IconButton]s in `actions` rather than nav entries.
  final List<FocusNode> focusNodes;

  @override
  Size get preferredSize => const Size.fromHeight(64);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final user = ref.watch(currentUserProvider);

    return AppBar(
      toolbarHeight: 64,
      titleSpacing: 24,
      title: Row(
        children: [
          const AppLogo(size: 28, color: Colors.white),
          const SizedBox(width: 10),
          Text('Streamio', style: theme.textTheme.titleLarge),
          Expanded(
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Container(
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(32),
                  ),
                  child: Row(
                    children: [
                      for (var i = 0; i < destinations.length; i++)
                        TextButton(
                          focusNode: focusNodes[i],
                          onPressed: () => onSelected(i),
                          style: TextButton.styleFrom(
                            foregroundColor: i == selectedIndex
                                ? Colors.black
                                : Colors.white,
                            backgroundColor:
                                i == selectedIndex ? Colors.white : null,
                          ),
                          child: Text(destinations[i].label),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      actions: [
        IconButton(
          tooltip: 'Providers',
          onPressed: () => context.push('/providers'),
          icon: const Icon(Icons.video_library_outlined),
        ),
        IconButton(
          tooltip: 'Watch parties',
          onPressed: () => context.push('/rooms'),
          icon: const Icon(Icons.groups_outlined),
        ),
        Padding(
          padding: const EdgeInsets.only(right: 16, left: 8),
          child: user == null
              ? TextButton(
                  onPressed: () => context.push('/login'),
                  child: const Text('Log in'),
                )
              : CircleAvatar(
                  radius: 16,
                  backgroundColor: theme.colorScheme.primary,
                  child: Text(
                    user.initial,
                    style: TextStyle(color: theme.colorScheme.onPrimary),
                  ),
                ),
        ),
      ],
    );
  }
}
