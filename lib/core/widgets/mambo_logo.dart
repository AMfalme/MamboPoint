import 'package:flutter/material.dart';
import '../theme/app_colors.dart';

/// MamboPoint POS logo and wordmark.
class MamboLogo extends StatelessWidget {
  const MamboLogo({
    super.key,
    this.markSize = 40,
    this.showWordmark = true,
    this.onDark = false,
  });

  final double markSize;
  final bool showWordmark;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final Color wordmarkColor =
        onDark ? Colors.white : AppColors.brandTeal;

    final Color subColor = onDark
        ? Colors.white.withValues(alpha: 0.72)
        : const Color(0xFF5B7C8C);

    final Widget mark = MamboLogoMark(size: markSize);

    if (!showWordmark) return mark;

    return Semantics(
      label: 'MamboPoint POS',
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            mark,
            SizedBox(width: markSize * 0.28),
            Flexible(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'MamboPoint',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: wordmarkColor,
                      fontSize: markSize * 0.44,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.6,
                      height: 1.05,
                    ),
                  ),
                  Text(
                    'POS',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: subColor,
                      fontSize: markSize * 0.3,
                      fontWeight: FontWeight.w400,
                      letterSpacing: markSize * 0.13,
                      height: 1.15,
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
}

/// MamboPoint symbol using the new branded image.
class MamboLogoMark extends StatelessWidget {
  const MamboLogoMark({
    super.key,
    this.size = 32,
  });

  final double size;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Image.asset(
        'assets/images/logo icon.png',
        width: size,
        height: size,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.high,
      ),
    );
  }
}