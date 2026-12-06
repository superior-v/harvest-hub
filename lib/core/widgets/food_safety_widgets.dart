import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:harvest/core/constants/app_constants.dart';
import 'package:harvest/core/widgets/app_ui.dart';

// ─────────────────────────────────────────────────────────────────────────────
// CONSTANTS
// ─────────────────────────────────────────────────────────────────────────────

class DietaryTag {
  static const String veg = 'Veg';
  static const String nonVeg = 'Non-Veg';
  static const String vegan = 'Vegan';
  static const String halal = 'Halal';
  static const String jain = 'Jain';

  static const List<String> all = [veg, nonVeg, vegan, halal, jain];

  /// Icon tint for a dietary tag. Labels themselves are always set in ink.
  static Color colorFor(String tag) {
    switch (tag) {
      case veg:
        return AppColors.primaryGreen;
      case nonVeg:
        return AppColors.earth;
      case vegan:
        return AppColors.leaf;
      case halal:
        return AppColors.wave;
      case jain:
        return AppColors.wheatDeep;
      default:
        return AppColors.mediumGray;
    }
  }

  static IconData iconFor(String tag) {
    switch (tag) {
      case veg:
        return Icons.eco_rounded;
      case nonVeg:
        return Icons.set_meal_rounded;
      case vegan:
        return Icons.grass_rounded;
      case halal:
        return Icons.verified_rounded;
      case jain:
        return Icons.spa_rounded;
      default:
        return Icons.label_rounded;
    }
  }
}

class AllergenTag {
  static const String nuts = 'Nuts';
  static const String dairy = 'Dairy';
  static const String gluten = 'Gluten';
  static const String eggs = 'Eggs';
  static const String soy = 'Soy';
  static const String shellfish = 'Shellfish';

  static const List<String> all = [nuts, dairy, gluten, eggs, soy, shellfish];

  static String emojiFor(String tag) {
    switch (tag) {
      case nuts:
        return '🥜';
      case dairy:
        return '🥛';
      case gluten:
        return '🌾';
      case eggs:
        return '🥚';
      case soy:
        return '🫘';
      case shellfish:
        return '🦐';
      default:
        return '⚠️';
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// PERISHABILITY COUNTDOWN BADGE
// Live countdown to the pickup deadline. Urgency is carried by the status
// colour and always spelled out in the label.
// ─────────────────────────────────────────────────────────────────────────────

class PerishabilityBadge extends StatefulWidget {
  final DateTime? pickupDeadline;
  final bool compact;

  const PerishabilityBadge({
    super.key,
    required this.pickupDeadline,
    this.compact = false,
  });

  @override
  State<PerishabilityBadge> createState() => _PerishabilityBadgeState();
}

class _PerishabilityBadgeState extends State<PerishabilityBadge> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    // The remaining time is derived in build; the timer only asks for a
    // repaint so the label keeps counting down.
    _timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Color _urgencyColor(Duration remaining) {
    if (remaining.isNegative) return AppColors.mediumGray;
    final hours = remaining.inHours;
    if (hours <= 1) return AppColors.error;
    if (hours <= 12) return AppColors.warning;
    return AppColors.success;
  }

  String _label(Duration remaining) {
    if (remaining.isNegative) return 'Expired';
    final h = remaining.inHours;
    final m = remaining.inMinutes % 60;
    if (widget.compact) {
      if (h > 24) return '${remaining.inDays}d left';
      if (h > 0) return '${h}h ${m}m left';
      if (m > 0) return '${m}m left';
      return 'Expires soon';
    }
    if (h > 24) return 'Expires in ${remaining.inDays}d';
    if (h > 0) return 'Pickup within ${h}h ${m}m';
    if (m > 0) return 'Pickup in ${m}m!';
    return 'Expires soon!';
  }

  @override
  Widget build(BuildContext context) {
    final deadline = widget.pickupDeadline;
    if (deadline == null) return const SizedBox.shrink();

    final remaining = deadline.difference(DateTime.now());
    final urgent = !remaining.isNegative && remaining.inHours <= 1;

    return StatusPill(
      label: _label(remaining),
      color: _urgencyColor(remaining),
      dense: widget.compact,
      icon: remaining.isNegative
          ? Icons.block_rounded
          : urgent
              ? Icons.hourglass_bottom_rounded
              : Icons.schedule_rounded,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// DIETARY TAG DISPLAY ROW
// ─────────────────────────────────────────────────────────────────────────────

class DietaryTagsRow extends StatelessWidget {
  final List<String> tags;
  final bool compact;

  const DietaryTagsRow({super.key, required this.tags, this.compact = false});

  @override
  Widget build(BuildContext context) {
    if (tags.isEmpty) return const SizedBox.shrink();
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: tags.map((tag) {
        final color = DietaryTag.colorFor(tag);
        return Container(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 8 : 10,
            vertical: compact ? 3.5 : 5,
          ),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(AppDimensions.radiusRound),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(DietaryTag.iconFor(tag), size: compact ? 11 : 13, color: color),
              SizedBox(width: compact ? 4 : 5),
              Text(
                tag,
                style: GoogleFonts.inter(
                  fontSize: compact ? 10.5 : 11.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.ink,
                  height: 1.1,
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// ALLERGEN TAGS ROW
// ─────────────────────────────────────────────────────────────────────────────

class AllergenTagsRow extends StatelessWidget {
  final List<String> tags;
  final bool compact;

  const AllergenTagsRow({super.key, required this.tags, this.compact = false});

  @override
  Widget build(BuildContext context) {
    if (tags.isEmpty) return const SizedBox.shrink();
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: tags
          .map((tag) => StatusPill(
                label: tag,
                color: AppColors.warning,
                icon: Icons.warning_amber_rounded,
                dense: compact,
              ))
          .toList(),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SELECTOR CHIPS for Post Donation Screen
// ─────────────────────────────────────────────────────────────────────────────

class MultiSelectChips extends StatelessWidget {
  final List<String> options;
  final Set<String> selected;
  final ValueChanged<String> onToggle;
  final Color activeColor;

  const MultiSelectChips({
    super.key,
    required this.options,
    required this.selected,
    required this.onToggle,
    this.activeColor = AppColors.leaf,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: options.map((opt) {
        final isSelected = selected.contains(opt);
        return Pressable(
          onTap: () => onToggle(opt),
          haptic: true,
          pressedScale: 0.95,
          child: AnimatedContainer(
            duration: AppDurations.fast,
            curve: Curves.easeOut,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: isSelected
                  ? activeColor.withValues(alpha: 0.12)
                  : AppColors.mist,
              borderRadius: BorderRadius.circular(AppDimensions.radiusRound),
              border: Border.all(
                color: isSelected ? activeColor : AppColors.border,
                width: isSelected ? 1.5 : 1,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedSize(
                  duration: AppDurations.fast,
                  curve: Curves.easeOut,
                  child: isSelected
                      ? Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: Icon(Icons.check_rounded,
                              size: 15, color: activeColor),
                        )
                      : const SizedBox.shrink(),
                ),
                Text(
                  opt,
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                    color: isSelected ? AppColors.ink : AppColors.slate,
                    height: 1.1,
                  ),
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }
}
