import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/preferences.dart';
import 'routing/app_router.dart';
import 'shared/theme/app_theme.dart';
import 'shared/tv.dart';
import 'shared/widgets/accessibility.dart';
import 'shared/widgets/tv_scale.dart';
import 'shared/widgets/update_gate.dart';
import 'state/preferences_provider.dart';
import 'state/server_config_provider.dart';
import 'state/startup.dart';
import 'state/update_providers.dart';

class StreamioApp extends ConsumerWidget {
  const StreamioApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Resume/flush work that needs a configured server. Watched (not read)
    // so it re-runs if the user points the app at a different server.
    if (ref.watch(currentServerUrlProvider) != null) {
      ref.watch(startupTasksProvider);
      // Starts listening for 426s immediately, so one raised mid-session is
      // caught even if the launch check said this build was fine.
      ref.watch(clientOutdatedProvider);
    }

    // Signed out (and before a server is set) this is all defaults.
    final prefs = ref.watch(currentServerUrlProvider) == null
        ? const Preferences()
        : ref.watch(appPreferencesProvider);
    final theme = AppTheme.forPreferences(prefs);

    return MaterialApp.router(
      title: 'Streamio',
      debugShowCheckedModeBanner: false,
      theme: theme,
      darkTheme: theme,
      themeMode: ThemeMode.dark,
      routerConfig: ref.watch(appRouterProvider),
      // Wraps every route: the version policy applies app-wide, and the
      // blocked case has to be able to replace whatever is on screen.
      builder: (context, child) => TvScale(
        child: AccessibilityScope(
          preferences: prefs,
          child: _TvTextFieldEscape(
            child: UpdateGate(child: child ?? const SizedBox.shrink()),
          ),
        ),
      ),
    );
  }
}

/// Lets a D-pad leave a focused text field.
///
/// [EditableText] installs its own `DirectionalFocusIntent` handler
/// ([DirectionalFocusAction.forTextField]) which, by design, *ignores*
/// intents whose `ignoreTextFields` is true — and that's what Flutter's
/// app-level arrow-key bindings send, because on a keyboard the arrows
/// belong to the caret and Tab moves focus. A remote has no Tab: once
/// focus landed in the search box or a login field, every direction was
/// swallowed and the only way on was the Back button. Sign-in, with two
/// fields and a button, was not completable at all.
///
/// Rebinding the vertical arrows to the same intent with
/// `ignoreTextFields: false` makes that same handler move focus instead.
/// This `Shortcuts` sits inside `WidgetsApp`'s [DefaultTextEditingShortcuts]
/// and so is consulted first. Left and right stay caret movement, which is how
/// you edit what you typed.
///
/// The keyboard also stays shut until OK is pressed. It covers half a
/// television and takes the D-pad for itself, so opening it just because focus
/// passed over a search box stops the way down the page. One that is already
/// open stays open, which is how the keyboard's own "next" key fills a form.
///
/// Sideways, the caret keeps the arrows until it can't go further right; the
/// next press leaves, which is the only way to a button beside the field.
///
/// TV-only: on a keyboard the existing behaviour is correct and Tab works.
class _TvTextFieldEscape extends StatefulWidget {
  const _TvTextFieldEscape({required this.child});

  final Widget child;

  @override
  State<_TvTextFieldEscape> createState() => _TvTextFieldEscapeState();
}

class _TvTextFieldEscapeState extends State<_TvTextFieldEscape> {
  FocusNode? _last;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_onFocusChange);
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_onFocusChange);
    super.dispose();
  }

  static EditableTextState? _field(FocusNode? node) =>
      node?.context?.findAncestorStateOfType<EditableTextState>();

  void _onFocusChange() {
    final node = FocusManager.instance.primaryFocus;
    if (node == _last || !mounted) return;
    _last = node;
    if (!isTv(context) || _field(node) == null) return;

    final view = View.of(context);
    if (view.viewInsets.bottom > 0) return;
    // After the frame: the field asks for the keyboard as it gains focus.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (FocusManager.instance.primaryFocus == node) {
        SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final child = widget.child;
    if (!isTv(context)) return child;
    final keyboard = _ShowKeyboardAction();
    return Actions(
      actions: {
        _ShowKeyboardIntent: keyboard,
        _LeaveTextFieldIntent: _LeaveTextFieldAction(),
      },
      child: Shortcuts(
      shortcuts: const <ShortcutActivator, Intent>{
        SingleActivator(LogicalKeyboardKey.select): _ShowKeyboardIntent(),
        SingleActivator(LogicalKeyboardKey.arrowRight):
            _LeaveTextFieldIntent(),
        SingleActivator(LogicalKeyboardKey.arrowUp):
            DirectionalFocusIntent(TraversalDirection.up,
                ignoreTextFields: false),
        SingleActivator(LogicalKeyboardKey.arrowDown):
            DirectionalFocusIntent(TraversalDirection.down,
                ignoreTextFields: false),
      },
        child: child,
      ),
    );
  }
}

class _ShowKeyboardIntent extends Intent {
  const _ShowKeyboardIntent();
}

/// Disabled away from a text field, so OK still reaches buttons.
class _ShowKeyboardAction extends Action<_ShowKeyboardIntent> {
  @override
  bool isEnabled(_ShowKeyboardIntent intent) =>
      _TvTextFieldEscapeState._field(primaryFocus) != null;

  @override
  void invoke(_ShowKeyboardIntent intent) =>
      _TvTextFieldEscapeState._field(primaryFocus)?.requestKeyboard();
}

class _LeaveTextFieldIntent extends Intent {
  const _LeaveTextFieldIntent();
}

/// Disabled unless the caret is at the end of a field, so the key otherwise
/// moves the caret, or focus, as usual.
class _LeaveTextFieldAction extends Action<_LeaveTextFieldIntent> {
  @override
  bool isEnabled(_LeaveTextFieldIntent intent) {
    final value =
        _TvTextFieldEscapeState._field(primaryFocus)?.textEditingValue;
    return value != null &&
        value.selection.isCollapsed &&
        value.selection.end >= value.text.length;
  }

  @override
  void invoke(_LeaveTextFieldIntent intent) =>
      primaryFocus?.focusInDirection(TraversalDirection.right);
}
