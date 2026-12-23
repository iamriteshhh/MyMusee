import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../theme/mymuse_theme.dart';

class ArtworkCard extends StatelessWidget {
  const ArtworkCard({
    super.key,
    this.imagePath,
    required this.seedText,
    this.size = 48,
    this.borderRadius = 12,
    this.isLikedCollection = false,
    this.dimmed = false,
    this.iconSize,
  });

  final String? imagePath;
  final String seedText;
  final double size;
  final double borderRadius;
  final bool isLikedCollection;
  final bool dimmed;
  final double? iconSize;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(borderRadius);
    final hasFile = imagePath != null && imagePath!.isNotEmpty;

    Widget content;
    if (isLikedCollection) {
      content = DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFD94A2B), Color(0xFFFF8C61)],
          ),
        ),
        child: Center(
          child: Icon(
            Icons.favorite_rounded,
            color: Colors.white,
            size: iconSize ?? size * 0.46,
          ),
        ),
      );
    } else if (hasFile) {
      content = ClipRRect(
        borderRadius: radius,
        child: Image.file(
          File(imagePath!),
          width: size,
          height: size,
          fit: BoxFit.cover,
          // Decode near display size; twice for covers that are not square.
          cacheWidth:
              (size * 2 * MediaQuery.devicePixelRatioOf(context)).round(),
          errorBuilder: (_, _, _) => _fallback(radius),
        ),
      );
    } else {
      content = _fallback(radius);
    }

    return SizedBox(
      width: size,
      height: size,
      child: Opacity(
        opacity: dimmed ? 0.42 : 1.0,
        child: content,
      ),
    );
  }

  Widget _fallback(BorderRadius radius) {
    final hash = seedText.codeUnits.fold<int>(0, (acc, c) => acc + c);
    final palette = MyMuseColors
        .artworkGradients[hash % MyMuseColors.artworkGradients.length];
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: palette,
        ),
      ),
      child: Center(
        child: Icon(
          Icons.graphic_eq_rounded,
          color: Colors.white.withValues(alpha: 0.85),
          size: iconSize ?? size * 0.45,
        ),
      ),
    );
  }
}
