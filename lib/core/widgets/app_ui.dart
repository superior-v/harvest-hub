import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:harvest/core/constants/app_constants.dart';

/// HarvestHub shared UI kit.
///
/// Every screen builds from these pieces so headers, cards, pills, loading
/// states and motion look and behave the same everywhere:
///
///   Motion      FadeSlideIn · Pressable · AnimatedCount
///   Chrome      AppHeroHeader · HeaderIconButton · AppBottomNav · SheetHandle
///   Content     AppCard · SectionHeader · StatTile · StatusPill · IconBadge
///               AppFilterChip · InfoRow · AppAvatar · AppNetworkImage · BrandLogo
///   Actions     GradientButton
///   States      Skeleton · SkeletonCard · SkeletonList · AppEmptyState
///   Feedback    AppSnack

bool _reduceMotion(BuildContext context) =>
    MediaQuery.maybeOf(context)?.disableAnimations ?? false;

// ═════════════════════════════════════════════════════════════════════════════
// MOTION
// ═════════════════════════════════════════════════════════════════════════════

/// Fades a child in while it rises a few pixels. Give siblings increasing
/// [index] values to stagger a list or a column of sections.
class FadeSlideIn extends StatefulWidget {
  final Widget child;

  /// Position in a staggered group. Delay = index × [AppDurations.stagger],
  /// capped so long lists never wait more than ~half a second.
  final int index;
  final Duration? delay;
  final Duration duration;

  /// Starting offset in logical pixels. Positive dy rises, positive dx
  /// slides in from the right.
  final Offset offset;

  const FadeSlideIn({
    super.key,
    required this.child,
    this.index = 0,
    this.delay,
    this.duration = const Duration(milliseconds: 420),
    this.offset = const Offset(0, 18),
  });

  @override
  State<FadeSlideIn> createState() => _FadeSlideInState();
}

class _FadeSlideInState extends State<FadeSlideIn>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: widget.duration);
  late final Animation<double> _t =
      CurvedAnimation(parent: _c, curve: AppMotion.enter);
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (_reduceMotion(context)) {
      _c.value = 1;
      return;
    }
    final delay = widget.delay ??
        AppDurations.stagger * math.min(widget.index, 9);
    if (delay == Duration.zero) {
      _c.forward();
    } else {
      Future.delayed(delay, () {
        if (mounted) _c.forward();
      });
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _t,
      child: widget.child,
      builder: (context, child) => Opacity(
        opacity: _t.value,
        child: Transform.translate(
          offset: widget.offset * (1 - _t.value),
          child: child,
        ),
      ),
    );
  }
}

/// Wraps anything tappable so it dips slightly under the finger.
class Pressable extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double pressedScale;
  final bool haptic;

  const Pressable({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.pressedScale = 0.97,
    this.haptic = false,
  });

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  void _set(bool v) {
    if (_down != v && mounted) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null || widget.onLongPress != null;
    return Semantics(
      button: widget.onTap != null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: enabled ? (_) => _set(true) : null,
        onTapUp: enabled ? (_) => _set(false) : null,
        onTapCancel: enabled ? () => _set(false) : null,
        onTap: widget.onTap == null
            ? null
            : () {
                if (widget.haptic) HapticFeedback.selectionClick();
                widget.onTap!();
              },
        onLongPress: widget.onLongPress,
        child: AnimatedScale(
          scale: _down ? widget.pressedScale : 1,
          duration: const Duration(milliseconds: 110),
          curve: Curves.easeOut,
          child: widget.child,
        ),
      ),
    );
  }
}

/// A number that counts up to its value the first time it appears and
/// whenever the value changes.
class AnimatedCount extends StatelessWidget {
  final num value;
  final TextStyle? style;
  final String prefix;
  final String suffix;
  final int decimals;
  final Duration duration;

  const AnimatedCount({
    super.key,
    required this.value,
    this.style,
    this.prefix = '',
    this.suffix = '',
    this.decimals = 0,
    this.duration = const Duration(milliseconds: 900),
  });

  @override
  Widget build(BuildContext context) {
    final target = value.toDouble();
    if (_reduceMotion(context)) {
      return Text('$prefix${target.toStringAsFixed(decimals)}$suffix', style: style);
    }
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: target),
      duration: duration,
      curve: AppMotion.emphasized,
      builder: (context, v, _) =>
          Text('$prefix${v.toStringAsFixed(decimals)}$suffix', style: style),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// CHROME
// ═════════════════════════════════════════════════════════════════════════════

/// Curved plough-lines, like a field seen from above. The one decorative
/// motif in the app; it sits behind every hero header.
class FurrowPainter extends CustomPainter {
  final Color color;
  const FurrowPainter({this.color = Colors.white});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1
      ..strokeCap = StrokeCap.round;
    // Concentric arcs swept from beyond the top-right corner.
    final origin = Offset(size.width * 1.05, -size.height * 0.25);
    const rows = 9;
    for (var i = 0; i < rows; i++) {
      final t = i / (rows - 1);
      paint.color = color.withValues(alpha: 0.11 * (1 - t * 0.75));
      final r = size.width * (0.22 + t * 0.95);
      canvas.drawCircle(origin, r, paint);
    }
  }

  @override
  bool shouldRepaint(FurrowPainter oldDelegate) => oldDelegate.color != color;
}

/// The coloured band at the top of a screen: gradient, furrow pattern,
/// rounded lower corners. Handles the status-bar inset itself.
///
/// Use [child] for fully custom content, or [title]/[subtitle]/[leading]/
/// [actions]/[bottom] for the standard layout.
class AppHeroHeader extends StatelessWidget {
  final Gradient gradient;
  final Widget? child;
  final String? title;
  final String? subtitle;
  final String? eyebrow;
  final Widget? leading;
  final List<Widget> actions;
  final Widget? bottom;
  final EdgeInsetsGeometry padding;
  final double bottomRadius;
  final bool showBack;

  const AppHeroHeader({
    super.key,
    this.gradient = AppColors.heroForestGradient,
    this.child,
    this.title,
    this.subtitle,
    this.eyebrow,
    this.leading,
    this.actions = const [],
    this.bottom,
    this.padding = const EdgeInsets.fromLTRB(20, 12, 20, 22),
    this.bottomRadius = 28,
    this.showBack = false,
  });

  @override
  Widget build(BuildContext context) {
    final lead = leading ??
        (showBack
            ? HeaderIconButton(
                icon: Icons.arrow_back_rounded,
                tooltip: 'Back',
                onTap: () => Navigator.maybePop(context),
              )
            : null);

    final content = child ??
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                if (lead != null) ...[lead, const SizedBox(width: 12)],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (eyebrow != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 2),
                          child: Text(
                            eyebrow!.toUpperCase(),
                            style: GoogleFonts.inter(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.1,
                              color: Colors.white.withValues(alpha: 0.65),
                            ),
                          ),
                        ),
                      if (title != null)
                        Text(
                          title!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.outfit(
                            fontSize: 24,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.4,
                            color: Colors.white,
                            height: 1.15,
                          ),
                        ),
                      if (subtitle != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child: Text(
                            subtitle!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.inter(
                              fontSize: 13,
                              color: Colors.white.withValues(alpha: 0.78),
                              height: 1.35,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                for (final a in actions) ...[const SizedBox(width: 8), a],
              ],
            ),
            if (bottom != null) ...[const SizedBox(height: 18), bottom!],
          ],
        );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: AppOverlays.onHero,
      child: ClipRRect(
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(bottomRadius)),
        child: DecoratedBox(
          decoration: BoxDecoration(gradient: gradient),
          child: CustomPaint(
            painter: const FurrowPainter(),
            child: SafeArea(
              bottom: false,
              child: Padding(padding: padding, child: content),
            ),
          ),
        ),
      ),
    );
  }
}

/// Round translucent button for use on a hero header.
class HeaderIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  final String? tooltip;
  final int badgeCount;
  final bool showDot;

  const HeaderIconButton({
    super.key,
    required this.icon,
    this.onTap,
    this.tooltip,
    this.badgeCount = 0,
    this.showDot = false,
  });

  @override
  Widget build(BuildContext context) {
    Widget button = Pressable(
      onTap: onTap,
      pressedScale: 0.9,
      child: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.14),
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
        ),
        child: Icon(icon, color: Colors.white, size: 21),
      ),
    );

    if (badgeCount > 0 || showDot) {
      button = Stack(
        clipBehavior: Clip.none,
        children: [
          button,
          Positioned(
            top: -2,
            right: -2,
            child: Container(
              constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
              padding: const EdgeInsets.symmetric(horizontal: 4),
              decoration: BoxDecoration(
                color: AppColors.wheat,
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: Colors.white, width: 1.5),
              ),
              alignment: Alignment.center,
              child: badgeCount > 0
                  ? Text(
                      badgeCount > 9 ? '9+' : '$badgeCount',
                      style: GoogleFonts.inter(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                        height: 1,
                      ),
                    )
                  : null,
            ),
          ),
        ],
      );
    }

    return tooltip == null ? button : Tooltip(message: tooltip!, child: button);
  }
}

class AppNavItem {
  final IconData icon;
  final IconData? activeIcon;
  final String label;
  final int badgeCount;

  const AppNavItem({
    required this.icon,
    required this.label,
    this.activeIcon,
    this.badgeCount = 0,
  });
}

/// Floating bottom navigation. The selected destination expands into a
/// tinted pill that shows its label; the others stay as icons.
class AppBottomNav extends StatelessWidget {
  final List<AppNavItem> items;
  final int currentIndex;
  final ValueChanged<int> onTap;
  final Color color;

  const AppBottomNav({
    super.key,
    required this.items,
    required this.currentIndex,
    required this.onTap,
    this.color = AppColors.primaryGreen,
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Container(
        height: 64,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: AppColors.border),
          boxShadow: AppColors.floatingShadow,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (var i = 0; i < items.length; i++)
              _NavButton(
                item: items[i],
                selected: i == currentIndex,
                color: color,
                onTap: () {
                  HapticFeedback.selectionClick();
                  onTap(i);
                },
              ),
          ],
        ),
      ),
    );
  }
}

class _NavButton extends StatelessWidget {
  final AppNavItem item;
  final bool selected;
  final Color color;
  final VoidCallback onTap;

  const _NavButton({
    required this.item,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final icon = Icon(
      selected ? (item.activeIcon ?? item.icon) : item.icon,
      size: 23,
      color: selected ? color : AppColors.mediumGray,
    );

    return Semantics(
      selected: selected,
      label: item.label,
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: AppDurations.medium,
          curve: AppMotion.enter,
          height: 46,
          padding: EdgeInsets.symmetric(horizontal: selected ? 16 : 13),
          decoration: BoxDecoration(
            color: selected ? color.withValues(alpha: 0.11) : Colors.transparent,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              item.badgeCount > 0
                  ? Badge.count(
                      count: item.badgeCount,
                      backgroundColor: AppColors.wheat,
                      textColor: AppColors.ink,
                      child: icon,
                    )
                  : icon,
              AnimatedSize(
                duration: AppDurations.medium,
                curve: AppMotion.enter,
                child: selected
                    ? Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: Text(
                          item.label,
                          maxLines: 1,
                          softWrap: false,
                          style: GoogleFonts.outfit(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: color,
                          ),
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Grab handle for the top of a modal bottom sheet.
class SheetHandle extends StatelessWidget {
  const SheetHandle({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 44,
        height: 4.5,
        margin: const EdgeInsets.only(top: 10, bottom: 8),
        decoration: BoxDecoration(
          color: AppColors.border,
          borderRadius: BorderRadius.circular(3),
        ),
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// CONTENT
// ═════════════════════════════════════════════════════════════════════════════

/// The standard surface: white, hairline border, soft shadow, 18px radius.
/// Becomes pressable when [onTap] is set.
class AppCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final VoidCallback? onTap;
  final Color color;
  final Color borderColor;
  final double radius;
  final bool shadow;
  final Clip clipBehavior;

  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.margin,
    this.onTap,
    this.color = AppColors.surface,
    this.borderColor = AppColors.border,
    this.radius = AppDimensions.radiusL,
    this.shadow = true,
    this.clipBehavior = Clip.none,
  });

  @override
  Widget build(BuildContext context) {
    final card = Container(
      margin: margin,
      padding: padding,
      clipBehavior: clipBehavior,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: borderColor),
        boxShadow: shadow ? AppColors.subtleShadow : null,
      ),
      child: child,
    );
    if (onTap == null) return card;
    return Pressable(onTap: onTap, pressedScale: 0.98, child: card);
  }
}

/// Title row above a group of content, with an optional trailing action.
class SectionHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Color actionColor;
  final EdgeInsetsGeometry padding;

  const SectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onAction,
    this.actionColor = AppColors.deepGreen,
    this.padding = EdgeInsets.zero,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: GoogleFonts.outfit(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                    color: AppColors.ink,
                  ),
                ),
                if (subtitle != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      subtitle!,
                      style: GoogleFonts.inter(fontSize: 12.5, color: AppColors.slate),
                    ),
                  ),
              ],
            ),
          ),
          if (actionLabel != null && onAction != null)
            Pressable(
              onTap: onAction,
              child: Padding(
                // padded out to a comfortable 44px touch target
                padding: const EdgeInsets.only(left: 16, top: 14, bottom: 10),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      actionLabel!,
                      style: GoogleFonts.inter(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: actionColor,
                      ),
                    ),
                    const SizedBox(width: 2),
                    Icon(Icons.arrow_forward_rounded, size: 15, color: actionColor),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Rounded-square tinted icon holder used in list rows and tiles.
class IconBadge extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;
  final Color? background;

  const IconBadge({
    super.key,
    required this.icon,
    this.color = AppColors.primaryGreen,
    this.size = 42,
    this.background,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: background ?? color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(size * 0.3),
      ),
      child: Icon(icon, color: color, size: size * 0.5),
    );
  }
}

/// A single metric: icon, big number, label. Numeric values count up.
class StatTile extends StatelessWidget {
  final IconData icon;
  final String label;

  /// Pass [count] for an animated number, or [value] for arbitrary text.
  final num? count;
  final String? value;
  final String suffix;
  final Color color;
  final VoidCallback? onTap;

  /// Draws white-on-colour for use on top of a hero header.
  final bool onDark;

  const StatTile({
    super.key,
    required this.icon,
    required this.label,
    this.count,
    this.value,
    this.suffix = '',
    this.color = AppColors.primaryGreen,
    this.onTap,
    this.onDark = false,
  });

  @override
  Widget build(BuildContext context) {
    final valueStyle = GoogleFonts.outfit(
      fontSize: 24,
      fontWeight: FontWeight.w800,
      letterSpacing: -0.6,
      height: 1.05,
      color: onDark ? Colors.white : AppColors.ink,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        IconBadge(
          icon: icon,
          size: 34,
          color: onDark ? Colors.white : color,
          background: onDark ? Colors.white.withValues(alpha: 0.16) : null,
        ),
        const SizedBox(height: 12),
        count != null
            ? AnimatedCount(value: count!, suffix: suffix, style: valueStyle)
            : Text('${value ?? '–'}$suffix', style: valueStyle),
        const SizedBox(height: 3),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.inter(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: onDark ? Colors.white.withValues(alpha: 0.75) : AppColors.slate,
          ),
        ),
      ],
    );

    if (onDark) {
      return Pressable(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(AppDimensions.radiusL),
            border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
          ),
          child: body,
        ),
      );
    }
    return AppCard(padding: const EdgeInsets.all(14), onTap: onTap, child: body);
  }
}

/// Small state label: tinted background, coloured dot or icon, text.
/// Status is always shown with words, never by colour alone.
class StatusPill extends StatelessWidget {
  final String label;
  final Color color;
  final IconData? icon;
  final bool solid;
  final bool dense;

  const StatusPill({
    super.key,
    required this.label,
    required this.color,
    this.icon,
    this.solid = false,
    this.dense = false,
  });

  /// Colour + icon for the donation / request lifecycle used across the app.
  factory StatusPill.forStatus(String status, {bool dense = false, Key? key}) {
    final s = status.toLowerCase().trim();
    late final Color c;
    late final IconData i;
    switch (s) {
      case 'available':
      case 'active':
      case 'approved':
      case 'accepted':
        c = AppColors.success;
        i = Icons.check_circle_rounded;
        break;
      case 'pending':
      case 'requested':
      case 'reserved':
        c = AppColors.warning;
        i = Icons.schedule_rounded;
        break;
      case 'in progress':
      case 'in_progress':
      case 'in transit':
      case 'in_transit':
      case 'picked up':
      case 'picked_up':
        c = AppColors.info;
        i = Icons.local_shipping_rounded;
        break;
      case 'completed':
      case 'delivered':
      case 'claimed':
        c = AppColors.deepGreen;
        i = Icons.verified_rounded;
        break;
      case 'rejected':
      case 'cancelled':
      case 'canceled':
      case 'expired':
        c = AppColors.error;
        i = Icons.cancel_rounded;
        break;
      default:
        c = AppColors.mediumGray;
        i = Icons.circle_outlined;
    }
    final text = s.isEmpty
        ? 'Unknown'
        : s
            .replaceAll('_', ' ')
            .split(' ')
            .map((w) => w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}')
            .join(' ');
    return StatusPill(key: key, label: text, color: c, icon: i, dense: dense);
  }

  @override
  Widget build(BuildContext context) {
    final fg = solid ? Colors.white : color;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: dense ? 8 : 10,
        vertical: dense ? 3.5 : 5,
      ),
      decoration: BoxDecoration(
        color: solid ? color : color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppDimensions.radiusRound),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null)
            Icon(icon, size: dense ? 11 : 13, color: fg)
          else
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(color: fg, shape: BoxShape.circle),
            ),
          SizedBox(width: dense ? 4 : 5),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(
                fontSize: dense ? 10.5 : 11.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.1,
                color: fg,
                height: 1.1,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Selectable filter chip with an animated fill.
class AppFilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;
  final Widget? leading;
  final Color color;
  final int? count;

  const AppFilterChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.leading,
    this.color = AppColors.primaryGreen,
    this.count,
  });

  @override
  Widget build(BuildContext context) {
    final fg = selected ? Colors.white : AppColors.ink;
    return Pressable(
      onTap: onTap,
      haptic: true,
      pressedScale: 0.95,
      child: AnimatedContainer(
        duration: AppDurations.fast,
        curve: Curves.easeOut,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: selected ? color : Colors.white,
          borderRadius: BorderRadius.circular(AppDimensions.radiusRound),
          border: Border.all(color: selected ? color : AppColors.border),
          boxShadow: selected ? AppColors.glow(color, alpha: 0.22) : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (leading != null) ...[leading!, const SizedBox(width: 6)],
            if (icon != null) ...[
              Icon(icon, size: 16, color: selected ? Colors.white : AppColors.slate),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: GoogleFonts.inter(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: fg,
                height: 1.1,
              ),
            ),
            if (count != null) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: selected
                      ? Colors.white.withValues(alpha: 0.22)
                      : AppColors.mist,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '$count',
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: selected ? Colors.white : AppColors.slate,
                    height: 1.1,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Label / value line with a leading icon, for detail sheets.
class InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;
  final Widget? trailing;

  const InfoRow({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.color = AppColors.primaryGreen,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          IconBadge(icon: icon, color: color, size: 36),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: GoogleFonts.inter(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                    color: AppColors.mediumGray,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: GoogleFonts.inter(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.ink,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

/// Circular avatar: photo when there is one, otherwise the person's initials.
class AppAvatar extends StatelessWidget {
  final String? name;
  final String? imageUrl;
  final double size;
  final Color color;
  final bool ring;

  const AppAvatar({
    super.key,
    this.name,
    this.imageUrl,
    this.size = 44,
    this.color = AppColors.primaryGreen,
    this.ring = false,
  });

  String get _initials {
    final parts = (name ?? '').trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    if (parts.isEmpty) return '?';
    final list = parts.toList();
    final first = list.first[0];
    final last = list.length > 1 ? list.last[0] : '';
    return (first + last).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final fallback = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          colors: [color.withValues(alpha: 0.85), color],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Text(
        _initials,
        style: GoogleFonts.outfit(
          fontSize: size * 0.38,
          fontWeight: FontWeight.w700,
          color: Colors.white,
          height: 1,
        ),
      ),
    );

    Widget avatar = (imageUrl != null && imageUrl!.isNotEmpty)
        ? ClipOval(
            child: CachedNetworkImage(
              imageUrl: imageUrl!,
              width: size,
              height: size,
              fit: BoxFit.cover,
              placeholder: (_, __) => fallback,
              errorWidget: (_, __, ___) => fallback,
            ),
          )
        : fallback;

    if (ring) {
      avatar = Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white.withValues(alpha: 0.25),
        ),
        child: avatar,
      );
    }
    return avatar;
  }
}

/// Network image that shows a shimmer while loading, fades in when ready,
/// and falls back to a tinted placeholder when the URL is missing or broken.
class AppNetworkImage extends StatelessWidget {
  final String? url;
  final double? width;
  final double? height;
  final BoxFit fit;
  final BorderRadius borderRadius;
  final IconData placeholderIcon;
  final Color placeholderColor;
  final Widget? placeholder;

  const AppNetworkImage({
    super.key,
    required this.url,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.borderRadius = BorderRadius.zero,
    this.placeholderIcon = Icons.eco_rounded,
    this.placeholderColor = AppColors.primaryGreen,
    this.placeholder,
  });

  @override
  Widget build(BuildContext context) {
    final fallback = placeholder ??
        Container(
          width: width,
          height: height,
          color: placeholderColor.withValues(alpha: 0.10),
          alignment: Alignment.center,
          child: Icon(
            placeholderIcon,
            color: placeholderColor.withValues(alpha: 0.55),
            size: math.min(40, (height ?? 80) * 0.4),
          ),
        );

    final image = (url == null || url!.isEmpty)
        ? fallback
        : CachedNetworkImage(
            imageUrl: url!,
            width: width,
            height: height,
            fit: fit,
            fadeInDuration: AppDurations.medium,
            placeholder: (_, __) =>
                Skeleton(width: width, height: height, radius: 0),
            errorWidget: (_, __, ___) => fallback,
          );

    return ClipRRect(borderRadius: borderRadius, child: image);
  }
}

/// The app mark, clipped to a rounded square.
class BrandLogo extends StatelessWidget {
  final double size;
  final bool shadow;

  const BrandLogo({super.key, this.size = 56, this.shadow = true});

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(size * 0.26);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: shadow
            ? [
                BoxShadow(
                  color: AppColors.forest.withValues(alpha: 0.35),
                  blurRadius: size * 0.3,
                  offset: Offset(0, size * 0.12),
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: Image.asset(
          'assets/images/app_logo.png',
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => Container(
            decoration: const BoxDecoration(gradient: AppColors.heroForestGradient),
            child: Icon(Icons.eco_rounded, color: AppColors.wheat, size: size * 0.55),
          ),
        ),
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// ACTIONS
// ═════════════════════════════════════════════════════════════════════════════

/// The primary call to action: gradient fill, soft coloured glow, press dip,
/// and a built-in loading state.
class GradientButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool trailingIcon;
  final bool loading;
  final Gradient gradient;
  final Color glowColor;
  final Color foreground;
  final double height;
  final bool expand;

  const GradientButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.trailingIcon = false,
    this.loading = false,
    this.gradient = AppColors.primaryGradient,
    this.glowColor = AppColors.primaryGreen,
    this.foreground = Colors.white,
    this.height = 54,
    this.expand = true,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !loading;
    final iconWidget =
        icon == null ? null : Icon(icon, size: 19, color: foreground);

    return Pressable(
      onTap: enabled ? onPressed : null,
      haptic: true,
      child: AnimatedOpacity(
        duration: AppDurations.fast,
        opacity: onPressed == null ? 0.5 : 1,
        child: Container(
          height: height,
          width: expand ? double.infinity : null,
          padding: const EdgeInsets.symmetric(horizontal: 22),
          decoration: BoxDecoration(
            gradient: gradient,
            borderRadius: BorderRadius.circular(AppDimensions.radiusM + 2),
            boxShadow: enabled ? AppColors.glow(glowColor, alpha: 0.32) : null,
          ),
          // A Container with an alignment grows to fill its parent, so only
          // centre this way when the button is meant to span the width.
          alignment: expand ? Alignment.center : null,
          child: AnimatedSwitcher(
            duration: AppDurations.fast,
            child: loading
                ? SizedBox(
                    key: const ValueKey('loading'),
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.4,
                      valueColor: AlwaysStoppedAnimation(foreground),
                    ),
                  )
                : Row(
                    key: ValueKey(label),
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (iconWidget != null && !trailingIcon) ...[
                        iconWidget,
                        const SizedBox(width: 9),
                      ],
                      Flexible(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.inter(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.1,
                            color: foreground,
                          ),
                        ),
                      ),
                      if (iconWidget != null && trailingIcon) ...[
                        const SizedBox(width: 9),
                        iconWidget,
                      ],
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// STATES
// ═════════════════════════════════════════════════════════════════════════════

/// Shimmering placeholder block. Compose several to sketch the shape of the
/// content that is loading.
class Skeleton extends StatefulWidget {
  final double? width;
  final double? height;
  final double radius;

  const Skeleton({super.key, this.width, this.height, this.radius = 10});

  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      if (!_reduceMotion(context)) _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final x = -1.6 + _c.value * 3.2;
        return Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.radius),
            gradient: LinearGradient(
              begin: Alignment(x - 0.8, 0),
              end: Alignment(x + 0.8, 0),
              colors: const [
                Color(0xFFE7EDE8),
                Color(0xFFF4F7F4),
                Color(0xFFE7EDE8),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Loading stand-in for a list row card (thumbnail + three lines).
class SkeletonCard extends StatelessWidget {
  final bool showThumbnail;
  const SkeletonCard({super.key, this.showThumbnail = true});

  @override
  Widget build(BuildContext context) {
    return AppCard(
      shadow: false,
      child: Row(
        children: [
          if (showThumbnail) ...[
            const Skeleton(width: 68, height: 68, radius: 14),
            const SizedBox(width: 14),
          ],
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Skeleton(width: 150, height: 14),
                SizedBox(height: 10),
                Skeleton(height: 11),
                SizedBox(height: 8),
                Skeleton(width: 90, height: 11),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A column of [SkeletonCard]s for list loading states.
class SkeletonList extends StatelessWidget {
  final int count;
  final EdgeInsetsGeometry padding;
  final bool showThumbnail;

  const SkeletonList({
    super.key,
    this.count = 4,
    this.padding = const EdgeInsets.all(16),
    this.showThumbnail = true,
  });

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: padding,
      physics: const NeverScrollableScrollPhysics(),
      shrinkWrap: true,
      itemCount: count,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (_, __) => SkeletonCard(showThumbnail: showThumbnail),
    );
  }
}

/// Empty / error state: a gently floating icon, a plain-language title and
/// message, and an optional action.
class AppEmptyState extends StatefulWidget {
  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final IconData? actionIcon;
  final Color color;
  final bool compact;

  const AppEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
    this.actionIcon,
    this.color = AppColors.primaryGreen,
    this.compact = false,
  });

  @override
  State<AppEmptyState> createState() => _AppEmptyStateState();
}

class _AppEmptyStateState extends State<AppEmptyState>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      if (!_reduceMotion(context)) _c.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.compact ? 72.0 : 96.0;
    return Center(
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: 32,
          vertical: widget.compact ? 20 : 36,
        ),
        child: FadeSlideIn(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedBuilder(
                animation: _c,
                builder: (context, child) => Transform.translate(
                  offset: Offset(
                    0,
                    -5 * Curves.easeInOut.transform(_c.value),
                  ),
                  child: child,
                ),
                child: Container(
                  width: size,
                  height: size,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: widget.color.withValues(alpha: 0.10),
                    border: Border.all(
                      color: widget.color.withValues(alpha: 0.14),
                      width: 6,
                      strokeAlign: BorderSide.strokeAlignOutside,
                    ),
                  ),
                  child: Icon(widget.icon, size: size * 0.44, color: widget.color),
                ),
              ),
              SizedBox(height: widget.compact ? 18 : 26),
              Text(
                widget.title,
                textAlign: TextAlign.center,
                style: GoogleFonts.outfit(
                  fontSize: widget.compact ? 17 : 20,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.3,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                widget.message,
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                  fontSize: 13.5,
                  color: AppColors.slate,
                  height: 1.5,
                ),
              ),
              if (widget.actionLabel != null && widget.onAction != null) ...[
                const SizedBox(height: 22),
                GradientButton(
                  label: widget.actionLabel!,
                  icon: widget.actionIcon,
                  onPressed: widget.onAction,
                  expand: false,
                  height: 48,
                  gradient: LinearGradient(
                    colors: [
                      widget.color,
                      Color.lerp(widget.color, Colors.black, 0.18)!,
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  glowColor: widget.color,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// FEEDBACK
// ═════════════════════════════════════════════════════════════════════════════

enum AppSnackType { success, error, info, warning }

/// One way to show a toast, so every confirmation and error looks the same.
class AppSnack {
  AppSnack._();

  static void success(BuildContext context, String message) =>
      show(context, message, type: AppSnackType.success);

  static void error(BuildContext context, String message) =>
      show(context, message, type: AppSnackType.error);

  static void info(BuildContext context, String message) =>
      show(context, message, type: AppSnackType.info);

  static void warning(BuildContext context, String message) =>
      show(context, message, type: AppSnackType.warning);

  static void show(
    BuildContext context,
    String message, {
    AppSnackType type = AppSnackType.info,
    Duration duration = const Duration(seconds: 3),
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;

    late final Color accent;
    late final IconData icon;
    switch (type) {
      case AppSnackType.success:
        accent = AppColors.sprout;
        icon = Icons.check_circle_rounded;
        break;
      case AppSnackType.error:
        accent = const Color(0xFFFF8A80);
        icon = Icons.error_rounded;
        break;
      case AppSnackType.warning:
        accent = AppColors.wheat;
        icon = Icons.warning_amber_rounded;
        break;
      case AppSnackType.info:
        accent = const Color(0xFF7CC8D8);
        icon = Icons.info_rounded;
        break;
    }

    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: duration,
          content: Row(
            children: [
              Icon(icon, color: accent, size: 20),
              const SizedBox(width: 12),
              Expanded(child: Text(message)),
            ],
          ),
          action: actionLabel != null && onAction != null
              ? SnackBarAction(
                  label: actionLabel,
                  textColor: accent,
                  onPressed: onAction,
                )
              : null,
        ),
      );
  }
}
