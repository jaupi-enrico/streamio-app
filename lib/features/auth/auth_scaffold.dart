import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../shared/tv.dart';
import '../../shared/widgets/app_logo.dart';

/// Shared chrome for the auth screens: centered, width-capped column with the
/// wordmark, a heading, an optional inline error banner, and the form. A TV is
/// wide and short, so there the heading sits beside the form instead of above
/// it.
class AuthScaffold extends StatelessWidget {
  const AuthScaffold({
    super.key,
    required this.title,
    required this.child,
    this.subtitle,
    this.error,
    this.showBack = true,
  });

  final String title;
  final String? subtitle;
  final String? error;
  final Widget child;
  final bool showBack;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tv = isTv(context);

    final heading = <Widget>[
      const Align(
        alignment: Alignment.centerLeft,
        child: AppLogo(size: 44),
      ),
      const SizedBox(height: 28),
      Text(title, style: theme.textTheme.displaySmall),
      if (subtitle != null) ...[
        const SizedBox(height: 6),
        Text(
          subtitle!,
          style: theme.textTheme.bodyMedium?.copyWith(color: theme.hintColor),
        ),
      ],
      if (error != null) ...[
        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: theme.colorScheme.error.withValues(alpha: 0.12),
            border: Border.all(
                color: theme.colorScheme.error.withValues(alpha: 0.4)),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              Icon(Icons.error_outline,
                  size: 18, color: theme.colorScheme.error),
              const SizedBox(width: 10),
              Expanded(
                  child: Text(error!, style: theme.textTheme.bodySmall)),
            ],
          ),
        ),
      ],
    ];

    final Widget content = tv
        ? ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 840),
            child: Row(
              // Tops aligned: centring the heading on a taller form drops it
              // below the middle of the screen.
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: heading,
                  ),
                ),
                const SizedBox(width: 48),
                Expanded(child: child),
              ],
            ),
          )
        : ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [...heading, const SizedBox(height: 24), child],
            ),
          );

    return Scaffold(
      appBar: AppBar(
        leading: showBack
            ? IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => context.canPop() ? context.pop() : context.go('/'),
              )
            : null,
        backgroundColor: Colors.transparent,
      ),
      extendBodyBehindAppBar: true,
      body: SafeArea(
        // The close button sits beside the two columns, so a TV needn't give
        // up the app bar's height above them.
        top: !tv,
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.symmetric(horizontal: 24, vertical: tv ? 16 : 24),
            child: content,
          ),
        ),
      ),
    );
  }
}
