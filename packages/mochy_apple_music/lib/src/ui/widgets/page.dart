import 'package:flutter/material.dart';

import '../apple_music_home.dart';
import '../theme/am_theme.dart';

/// Tab root page with a collapsing large title, pull-to-refresh and room for
/// the mini player.
class AmPage extends StatelessWidget {
  const AmPage({super.key, required this.title, required this.slivers, this.actions = const [], this.onRefresh, this.bottom});

  final String title;
  final List<Widget> slivers;
  final List<Widget> actions;
  final Future<void> Function()? onRefresh;
  final PreferredSizeWidget? bottom;

  @override
  Widget build(BuildContext context) {
    final t = AmTheme.of(context);
    final scroll = CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
      slivers: [
        SliverAppBar.large(
          backgroundColor: t.background,
          surfaceTintColor: Colors.transparent,
          scrolledUnderElevation: 0,
          title: Text(title, style: t.title3),
          expandedHeight: 120,
          flexibleSpace: FlexibleSpaceBar(
            titlePadding: const EdgeInsetsDirectional.only(start: AmTheme.gutter, bottom: 12),
            expandedTitleScale: 1.7,
            title: Text(title, style: t.title3),
          ),
          actions: [...actions, const SizedBox(width: 8)],
          bottom: bottom,
        ),
        ...slivers,
        SliverToBoxAdapter(child: SizedBox(height: amBottomPadding(context))),
      ],
    );
    return Material(
      color: t.background,
      child: onRefresh == null ? scroll : RefreshIndicator(onRefresh: onRefresh!, edgeOffset: 120, child: scroll),
    );
  }
}

/// Plain pushed page (detail screens use their own headers).
class AmScaffold extends StatelessWidget {
  const AmScaffold({super.key, required this.body, this.title, this.actions = const []});

  final Widget body;
  final String? title;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final t = AmTheme.of(context);
    return Scaffold(
      backgroundColor: t.background,
      appBar: AppBar(
        backgroundColor: t.background,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0.5,
        foregroundColor: t.accent,
        title: title == null ? null : Text(title!, style: t.headline),
        actions: actions,
      ),
      body: body,
    );
  }
}
