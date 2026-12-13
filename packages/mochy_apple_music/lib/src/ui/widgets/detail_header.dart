import 'package:flutter/material.dart';

import '../../domain/models.dart';
import '../theme/am_theme.dart';
import 'artwork.dart';
import 'states.dart';

/// Artwork-led header for album and playlist pages: Apple's artwork colour
/// washes down into the page background.
class DetailHeader extends StatelessWidget {
  const DetailHeader({
    super.key,
    required this.artwork,
    required this.title,
    this.subtitle,
    this.onSubtitle,
    this.meta,
    this.badges = const [],
    this.description,
    this.onPlay,
    this.onShuffle,
    this.trailingAction,
    this.heroTag,
  });

  final AppleArtwork? artwork;
  final String title;
  final String? subtitle;
  final VoidCallback? onSubtitle;
  final String? meta;
  final List<String> badges;
  final String? description;
  final VoidCallback? onPlay;
  final VoidCallback? onShuffle;
  final Widget? trailingAction;
  final Object? heroTag;

  @override
  Widget build(BuildContext context) {
    final t = AmTheme.of(context);
    final wash = artwork?.backgroundColor ?? t.surface;
    final size = (MediaQuery.sizeOf(context).width * 0.66).clamp(180.0, 320.0);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [wash.withValues(alpha: t.isDark ? 0.55 : 0.35), t.background],
          stops: const [0, 0.75],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(AmTheme.gutter, 12, AmTheme.gutter, 8),
        child: Column(children: [
          ArtworkImage(artwork: artwork, size: size, radius: AmTheme.radiusLarge, heroTag: heroTag),
          const SizedBox(height: 20),
          Text(title, textAlign: TextAlign.center, style: t.title2),
          if (subtitle != null)
            GestureDetector(
              onTap: onSubtitle,
              child: Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(subtitle!, textAlign: TextAlign.center, style: t.title3.copyWith(color: t.accent, fontWeight: FontWeight.w500)),
              ),
            ),
          if (meta != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(meta!, textAlign: TextAlign.center, style: t.footnote)),
          if (badges.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Wrap(spacing: 6, alignment: WrapAlignment.center, children: [
                for (final b in badges)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(border: Border.all(color: t.textTertiary), borderRadius: BorderRadius.circular(4)),
                    child: Text(b, style: t.caption.copyWith(color: t.textSecondary)),
                  ),
              ]),
            ),
          const SizedBox(height: 18),
          Row(children: [
            Expanded(child: PillButton(label: 'Play', icon: Icons.play_arrow_rounded, filled: false, onPressed: onPlay)),
            const SizedBox(width: 12),
            Expanded(child: PillButton(label: 'Shuffle', icon: Icons.shuffle_rounded, filled: false, onPressed: onShuffle)),
          ]),
          if (description != null) ...[
            const SizedBox(height: 16),
            ExpandableText(description!),
          ],
          if (trailingAction != null) Padding(padding: const EdgeInsets.only(top: 8), child: trailingAction),
        ]),
      ),
    );
  }
}

class ExpandableText extends StatefulWidget {
  const ExpandableText(this.text, {super.key, this.lines = 3});

  final String text;
  final int lines;

  @override
  State<ExpandableText> createState() => _ExpandableTextState();
}

class _ExpandableTextState extends State<ExpandableText> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final t = AmTheme.of(context);
    return GestureDetector(
      onTap: () => setState(() => _open = !_open),
      child: AnimatedSize(
        duration: AmTheme.medium,
        alignment: Alignment.topCenter,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(widget.text, maxLines: _open ? null : widget.lines, overflow: _open ? null : TextOverflow.ellipsis, style: t.subhead),
          if (!_open) Text('MORE', style: t.caption.copyWith(color: t.accent, fontWeight: FontWeight.w700)),
        ]),
      ),
    );
  }
}
