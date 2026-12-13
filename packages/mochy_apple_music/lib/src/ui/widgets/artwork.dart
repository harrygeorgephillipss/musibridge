import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../apple_music_module.dart';
import '../../domain/models.dart';
import '../../engine/playback_models.dart';
import '../theme/am_theme.dart';

/// Artwork with Apple's background colour as placeholder, cross-fade on load,
/// decoded at display size (memory) and cached on disk by cached_network_image.
class ArtworkImage extends StatelessWidget {
  const ArtworkImage({
    super.key,
    this.artwork,
    this.mochyArtwork,
    required this.size,
    this.radius = AmTheme.radiusCard,
    this.circle = false,
    this.fallbackIcon = Icons.music_note_rounded,
    this.heroTag,
  });

  final AppleArtwork? artwork;
  final MochyArtwork? mochyArtwork;
  final double size;
  final double radius;
  final bool circle;
  final IconData fallbackIcon;
  final Object? heroTag;

  @override
  Widget build(BuildContext context) {
    final t = AmTheme.of(context);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final settings = AppleMusicScope.maybeOf(context)?.settings;
    final requested = (size * dpr).round();
    final px = settings?.artworkPx(requested) ?? requested;
    final url = artwork?.url(px) ?? mochyArtwork?.urlForSize(px);
    final bg = artwork?.backgroundColor ?? mochyArtwork?.backgroundColor ?? t.skeleton;

    Widget placeholder() => ColoredBox(
          color: bg,
          child: Center(child: Icon(fallbackIcon, size: size * 0.34, color: t.textTertiary.withValues(alpha: 0.6))),
        );

    Widget image = url == null
        ? placeholder()
        : CachedNetworkImage(
            imageUrl: url,
            width: size,
            height: size,
            fit: BoxFit.cover,
            memCacheWidth: px,
            fadeInDuration: AmTheme.fast,
            placeholder: (_, _) => ColoredBox(color: bg),
            errorWidget: (_, _, _) => placeholder(),
          );

    image = SizedBox.square(
      dimension: size,
      child: circle
          ? ClipOval(child: image)
          : ClipRRect(borderRadius: BorderRadius.circular(radius), child: image),
    );
    if (!circle) {
      image = DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          boxShadow: [
            if (size >= 120)
              BoxShadow(color: Colors.black.withValues(alpha: t.isDark ? 0.35 : 0.12), blurRadius: size / 10, offset: Offset(0, size / 40)),
          ],
        ),
        child: image,
      );
    }
    return heroTag == null ? image : Hero(tag: heroTag!, child: image);
  }
}
