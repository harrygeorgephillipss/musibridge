import 'package:flutter/material.dart';

import '../../apple_music_module.dart';
import '../../auth/apple_music_auth.dart';
import '../../data/errors.dart';
import '../theme/am_theme.dart';

/// Shimmering skeleton blocks for loading states.
class Skeleton extends StatefulWidget {
  const Skeleton({super.key, this.width, this.height = 14, this.radius = 6, this.circle = false});

  final double? width;
  final double height;
  final double radius;
  final bool circle;

  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1300))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = AmTheme.of(context);
    final highlight = t.isDark ? t.skeleton.lighten(0.04) : t.skeleton.darken(0.03);
    return AnimatedBuilder(
      animation: _c,
      builder: (_, _) => Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          shape: widget.circle ? BoxShape.circle : BoxShape.rectangle,
          borderRadius: widget.circle ? null : BorderRadius.circular(widget.radius),
          gradient: LinearGradient(
            begin: Alignment(-1.5 + 3 * _c.value, 0),
            end: Alignment(-0.5 + 3 * _c.value, 0),
            colors: [t.skeleton, highlight, t.skeleton],
          ),
        ),
      ),
    );
  }
}

/// Skeleton for a page made of shelves.
class ShelvesSkeleton extends StatelessWidget {
  const ShelvesSkeleton({super.key, this.shelves = 3});

  final int shelves;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Loading',
      // Works both as a page body (bounded) and inside a sliver (unbounded).
      child: SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(AmTheme.gutter, 8, 0, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var s = 0; s < shelves; s++) ...[
              const Skeleton(width: 160, height: 20),
              const SizedBox(height: 14),
              SizedBox(
                height: 210,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    for (var i = 0; i < 3; i++)
                      const Padding(
                        padding: EdgeInsets.only(right: AmTheme.gap),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Skeleton(width: 160, height: 160, radius: AmTheme.radiusCard),
                            SizedBox(height: 10),
                            Skeleton(width: 120),
                            SizedBox(height: 6),
                            Skeleton(width: 80, height: 12),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: AmTheme.sectionGap),
            ],
          ],
        ),
      ),
    );
  }
}

class TrackListSkeleton extends StatelessWidget {
  const TrackListSkeleton({super.key, this.rows = 8});
  final int rows;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      physics: const NeverScrollableScrollPhysics(),
      child: Column(
        children: [
          for (var i = 0; i < rows; i++)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: AmTheme.gutter, vertical: 8),
              child: Row(
                children: [
                  Skeleton(width: 48, height: 48, radius: AmTheme.radiusSmall),
                  SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [Skeleton(width: 180), SizedBox(height: 6), Skeleton(width: 110, height: 12)],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Centered message with optional action, used for empty and error states.
class MessageView extends StatelessWidget {
  const MessageView({super.key, required this.icon, required this.title, this.message, this.actionLabel, this.onAction, this.compact = false});

  final IconData icon;
  final String title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final t = AmTheme.of(context);
    return Center(
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 40, vertical: compact ? 24 : 60),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: compact ? 36 : 52, color: t.textTertiary),
            const SizedBox(height: 16),
            Text(title, textAlign: TextAlign.center, style: t.title3),
            if (message != null) ...[const SizedBox(height: 8), Text(message!, textAlign: TextAlign.center, style: t.subhead)],
            if (actionLabel != null && onAction != null) ...[const SizedBox(height: 22), PillButton(label: actionLabel!, onPressed: onAction!)],
          ],
        ),
      ),
    );
  }
}

/// Error state that knows how to recover from each kind of failure.
class ErrorView extends StatelessWidget {
  const ErrorView({super.key, required this.error, this.onRetry, this.compact = false});

  final Object error;
  final VoidCallback? onRetry;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final e = error is AppleMusicException
        ? error as AppleMusicException
        : const AppleMusicException(AppleMusicErrorKind.unknown, 'Something went wrong.');
    final module = AppleMusicScope.maybeOf(context);
    switch (e.kind) {
      case AppleMusicErrorKind.authorizationRequired:
        final reconnect = module?.auth.connection == AppleMusicConnection.reconnectRequired;
        return MessageView(
          compact: compact,
          icon: Icons.link_off_rounded,
          title: reconnect ? 'Reconnect Apple Music' : 'Connect Apple Music',
          message: e.message,
          actionLabel: reconnect ? 'Reconnect' : 'Connect',
          onAction: module == null ? null : () => module.auth.connect().catchError((_) {}),
        );
      case AppleMusicErrorKind.network:
        return MessageView(
          compact: compact,
          icon: Icons.wifi_off_rounded,
          title: 'You’re offline',
          message: e.message,
          actionLabel: 'Try Again',
          onAction: onRetry,
        );
      case AppleMusicErrorKind.notFound:
        return MessageView(compact: compact, icon: Icons.public_off_rounded, title: 'Not available', message: e.message);
      case AppleMusicErrorKind.rateLimited:
        return MessageView(
          compact: compact,
          icon: Icons.hourglass_top_rounded,
          title: 'One moment',
          message: e.message,
          actionLabel: 'Try Again',
          onAction: onRetry,
        );
      default:
        return MessageView(
          compact: compact,
          icon: Icons.error_outline_rounded,
          title: 'Couldn’t load',
          message: e.message,
          actionLabel: onRetry == null ? null : 'Try Again',
          onAction: onRetry,
        );
    }
  }
}

/// Primary rounded button.
class PillButton extends StatelessWidget {
  const PillButton({super.key, required this.label, required this.onPressed, this.icon, this.filled = true, this.expand = false});

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool filled;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final t = AmTheme.of(context);
    final fg = filled ? t.onAccent : t.accent;
    final child = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (icon != null) ...[Icon(icon, size: 20, color: fg), const SizedBox(width: 8)],
        Text(label, style: t.headline.copyWith(color: fg)),
      ],
    );
    return Material(
      color: filled ? t.accent : t.surface,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onPressed,
        child: Padding(padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 13), child: child),
      ),
    );
  }
}

/// Builds a future-backed view with loading, error (with retry) and data states,
/// and pull-to-refresh when [refresh] is provided.
class AsyncView<T> extends StatefulWidget {
  const AsyncView({super.key, required this.load, required this.builder, this.loading, this.isEmpty, this.empty});

  final Future<T> Function(bool refresh) load;
  final Widget Function(BuildContext context, T data, Future<void> Function() refresh) builder;
  final Widget? loading;
  final bool Function(T data)? isEmpty;
  final Widget? empty;

  @override
  State<AsyncView<T>> createState() => _AsyncViewState<T>();
}

class _AsyncViewState<T> extends State<AsyncView<T>> {
  late Future<T> _future = widget.load(false);

  Future<void> _refresh() async {
    final f = widget.load(true);
    setState(() => _future = f);
    try {
      await f;
    } catch (_) {
      // Shown by the builder.
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<T>(
      future: _future,
      builder: (context, snap) {
        if (snap.hasError) return ErrorView(error: snap.error!, onRetry: _refresh);
        if (!snap.hasData) return widget.loading ?? const ShelvesSkeleton();
        final data = snap.data as T;
        if (widget.isEmpty?.call(data) == true && widget.empty != null) return widget.empty!;
        return widget.builder(context, data, _refresh);
      },
    );
  }
}

/// Small rounded "E" badge for explicit content.
class ExplicitBadge extends StatelessWidget {
  const ExplicitBadge({super.key});

  @override
  Widget build(BuildContext context) {
    final t = AmTheme.of(context);
    return Semantics(
      label: 'Explicit',
      child: Container(
        margin: const EdgeInsets.only(left: 6),
        padding: const EdgeInsets.symmetric(horizontal: 3.5, vertical: 0.5),
        decoration: BoxDecoration(color: t.textTertiary, borderRadius: BorderRadius.circular(3)),
        child: ExcludeSemantics(
          child: Text(
            'E',
            style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: t.background, height: 1.2),
          ),
        ),
      ),
    );
  }
}

void showAmSnack(BuildContext context, String message) {
  ScaffoldMessenger.maybeOf(context)
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message), behavior: SnackBarBehavior.floating, duration: const Duration(seconds: 3)));
}
