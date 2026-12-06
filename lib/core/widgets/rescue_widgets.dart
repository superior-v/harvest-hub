import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:harvest/core/constants/app_constants.dart';
import 'package:harvest/core/services/dispatch_engine.dart';
import 'package:harvest/core/services/rescue_cascade.dart';
import 'package:harvest/core/widgets/app_ui.dart';

/// Widgets for priority dispatch and the rescue cascade:
///
///   RescueOfferCard     timed, exclusive offer shown to one NGO
///   DispatchStatusLine  one-line dispatch / tier status for the donor
///   RescueTierPill      "For people" / "Animal feed" / "Compost"
///   RescuePathStrip     the stages a donation passes through, with times

IconData rescueTierIcon(RescueTier tier) {
  switch (tier) {
    case RescueTier.people:
      return Icons.groups_rounded;
    case RescueTier.animalFeed:
      return Icons.pets_rounded;
    case RescueTier.compost:
      return Icons.compost_rounded;
    case RescueTier.closed:
      return Icons.block_rounded;
  }
}

Color rescueTierColor(RescueTier tier) {
  switch (tier) {
    case RescueTier.people:
      return AppColors.primaryGreen;
    case RescueTier.animalFeed:
      return AppColors.wheatDeep;
    case RescueTier.compost:
      return AppColors.earth;
    case RescueTier.closed:
      return AppColors.mediumGray;
  }
}

String _clock(Duration d) {
  final m = d.inMinutes;
  final s = d.inSeconds % 60;
  return '$m:${s.toString().padLeft(2, '0')}';
}

/// "in 3 h", "in 40 min", "in 2 days".
String rescueUntilLabel(DateTime until, {DateTime? now}) {
  final d = until.difference(now ?? DateTime.now());
  if (d.isNegative) return 'now';
  if (d.inMinutes < 60) return 'in ${math.max(1, d.inMinutes)} min';
  if (d.inHours < 48) return 'in ${d.inHours} h';
  return 'in ${d.inDays} days';
}

// ═════════════════════════════════════════════════════════════════════════════
// OFFER CARD
// ═════════════════════════════════════════════════════════════════════════════

/// A timed, exclusive offer of a donation to one NGO. Counts down on its own
/// and reports when the time runs out so the parent can drop it.
class RescueOfferCard extends StatefulWidget {
  final Map<String, dynamic> donation;
  final DispatchState state;
  final Future<void> Function() onAccept;
  final Future<void> Function() onPass;
  final VoidCallback onExpired;
  final VoidCallback? onDetails;

  const RescueOfferCard({
    super.key,
    required this.donation,
    required this.state,
    required this.onAccept,
    required this.onPass,
    required this.onExpired,
    this.onDetails,
  });

  @override
  State<RescueOfferCard> createState() => _RescueOfferCardState();
}

class _RescueOfferCardState extends State<RescueOfferCard> {
  Timer? _timer;
  bool _busy = false;
  bool _expiredReported = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  void _tick() {
    if (!mounted) return;
    if (widget.state.remaining(DateTime.now()) == Duration.zero) {
      if (!_expiredReported && !_busy) {
        _expiredReported = true;
        _timer?.cancel();
        widget.onExpired();
      }
      return;
    }
    setState(() {});
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final remaining = widget.state.remaining(now);
    final total = math.max(1, widget.state.windowSeconds);
    final fraction = (remaining.inMilliseconds / (total * 1000)).clamp(0.0, 1.0);
    final urgent = remaining.inSeconds <= 30;
    final offer = widget.state.current;

    final title = (widget.donation['title'] as String?)?.trim();
    final quantity = (widget.donation['quantity'] as String?)?.trim() ?? '';
    final plan = RescueCascade.planOf(widget.donation);

    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.deepOcean, AppColors.wave],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(AppDimensions.radiusXL),
        boxShadow: AppColors.glow(AppColors.wave, alpha: 0.28),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // Countdown ring
              SizedBox(
                width: 58,
                height: 58,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox.expand(
                      child: CircularProgressIndicator(
                        value: fraction,
                        strokeWidth: 4.5,
                        strokeCap: StrokeCap.round,
                        backgroundColor: Colors.white.withValues(alpha: 0.18),
                        valueColor: AlwaysStoppedAnimation(
                          urgent ? AppColors.wheat : Colors.white,
                        ),
                      ),
                    ),
                    Text(
                      _clock(remaining),
                      style: GoogleFonts.outfit(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.bolt_rounded, size: 14, color: AppColors.wheat),
                        const SizedBox(width: 4),
                        Text(
                          'OFFERED TO YOU FIRST',
                          style: GoogleFonts.inter(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1,
                            color: AppColors.wheat,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      (title == null || title.isEmpty) ? 'Food donation' : title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.outfit(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.3,
                        color: Colors.white,
                        height: 1.15,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (quantity.isNotEmpty) _fact(Icons.inventory_2_outlined, quantity),
              if (offer != null) ...[
                _fact(Icons.near_me_outlined, '${offer.distanceKm.toStringAsFixed(1)} km'),
                _fact(Icons.schedule_rounded, '~${offer.etaMinutes} min away'),
              ],
              if (plan != null)
                _fact(
                  Icons.health_and_safety_outlined,
                  'Safe for ${_safeFor(plan.safeUntil.difference(now))}',
                ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Pressable(
                  onTap: _busy ? null : () => _run(widget.onPass),
                  child: Container(
                    height: 48,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(AppDimensions.radiusM),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
                    ),
                    child: Text(
                      'Pass',
                      style: GoogleFonts.inter(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: GradientButton(
                  label: 'Accept pickup',
                  icon: Icons.check_rounded,
                  height: 48,
                  loading: _busy,
                  gradient: AppColors.wheatGradient,
                  glowColor: AppColors.wheat,
                  foreground: AppColors.ink,
                  onPressed: () => _run(widget.onAccept),
                ),
              ),
            ],
          ),
          if (widget.onDetails != null) ...[
            const SizedBox(height: 4),
            Center(
              child: TextButton(
                onPressed: widget.onDetails,
                style: TextButton.styleFrom(
                  foregroundColor: Colors.white.withValues(alpha: 0.85),
                  minimumSize: const Size(0, 40),
                ),
                child: const Text('View details'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _safeFor(Duration d) {
    if (d.isNegative) return '0 min';
    if (d.inMinutes < 90) return '${d.inMinutes} min';
    return '${(d.inMinutes / 60).toStringAsFixed(1)} h';
  }

  Widget _fact(IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(AppDimensions.radiusRound),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: Colors.white.withValues(alpha: 0.85)),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// DONOR STATUS LINE
// ═════════════════════════════════════════════════════════════════════════════

/// One line telling a donor where their donation stands: who holds the offer
/// and for how long, whether it is open to all, who accepted it, or which
/// rescue tier it has moved to. Renders nothing when there is nothing to say.
class DispatchStatusLine extends StatefulWidget {
  final Map<String, dynamic> donation;

  const DispatchStatusLine({super.key, required this.donation});

  @override
  State<DispatchStatusLine> createState() => _DispatchStatusLineState();
}

class _DispatchStatusLineState extends State<DispatchStatusLine> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final state = DispatchEngine.stateOf(widget.donation, now: now);
    final tier = RescueCascade.tierOf(widget.donation, now: now);
    final plan = RescueCascade.planOf(widget.donation);

    IconData icon;
    Color color;
    String text;

    if (state.phase == DispatchPhase.accepted) {
      icon = Icons.verified_rounded;
      color = AppColors.success;
      text = 'Accepted by ${state.acceptedByName ?? state.current?.name ?? 'an NGO'}';
    } else if (widget.donation['status'] != 'available') {
      return const SizedBox.shrink();
    } else if (tier == RescueTier.animalFeed || tier == RescueTier.compost) {
      icon = rescueTierIcon(tier!);
      color = rescueTierColor(tier);
      final ends = plan?.currentTierEndsAt(now);
      text = tier == RescueTier.animalFeed
          ? 'Now offered to farmers as animal feed'
          : 'Now offered to farmers for compost';
      if (ends != null) text += ' · until ${rescueUntilLabel(ends, now: now).replaceFirst('in ', '')}';
    } else if (tier == RescueTier.closed) {
      icon = Icons.block_rounded;
      color = AppColors.mediumGray;
      text = 'Listing closed';
    } else if (state.phase == DispatchPhase.offering) {
      icon = Icons.bolt_rounded;
      color = AppColors.wheatDeep;
      text = 'Offered to ${state.current?.name ?? 'an NGO'} · '
          '${_clock(state.remaining(now))} left '
          '(${state.index + 1} of ${state.queue.length})';
    } else if (state.phase == DispatchPhase.open) {
      icon = Icons.public_rounded;
      color = AppColors.info;
      text = 'Open to everyone nearby';
    } else {
      return const SizedBox.shrink();
    }

    return Row(
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.inter(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.ink,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// TIER PILL & PATH
// ═════════════════════════════════════════════════════════════════════════════

class RescueTierPill extends StatelessWidget {
  final RescueTier tier;
  final bool dense;

  const RescueTierPill({super.key, required this.tier, this.dense = false});

  @override
  Widget build(BuildContext context) {
    return StatusPill(
      label: tier.label,
      color: rescueTierColor(tier),
      icon: rescueTierIcon(tier),
      dense: dense,
    );
  }
}

/// The stages a donation passes through, with the current one highlighted
/// and the time each hand-over happens.
class RescuePathStrip extends StatelessWidget {
  final RescuePlan plan;
  final DateTime? now;

  const RescuePathStrip({super.key, required this.plan, this.now});

  @override
  Widget build(BuildContext context) {
    final t = now ?? DateTime.now();
    final current = plan.tierAt(t);
    final path = plan.path;
    final currentIndex = path.indexOf(current);

    String caption;
    switch (current) {
      case RescueTier.people:
        caption = 'Safe for people. '
            'Moves to ${path.length > 2 ? 'animal feed' : 'compost'} '
            '${rescueUntilLabel(plan.safeUntil, now: t)}.';
        break;
      case RescueTier.animalFeed:
        caption = 'Past the safe window for people. Offered as animal feed; '
            'the farmer should judge whether it suits their livestock. '
            'Moves to compost ${rescueUntilLabel(plan.feedUntil!, now: t)}.';
        break;
      case RescueTier.compost:
        caption = 'Not for eating. Offered for composting; '
            'closes ${rescueUntilLabel(plan.compostUntil, now: t)}.';
        break;
      case RescueTier.closed:
        caption = 'This listing has closed.';
        break;
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.mist,
        borderRadius: BorderRadius.circular(AppDimensions.radiusM),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'RESCUE PATH',
            style: GoogleFonts.inter(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 1,
              color: AppColors.mediumGray,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              for (var i = 0; i < path.length; i++) ...[
                if (i > 0)
                  Expanded(
                    child: Container(
                      height: 2,
                      margin: const EdgeInsets.symmetric(horizontal: 6),
                      color: (currentIndex >= i || current == RescueTier.closed)
                          ? AppColors.slate.withValues(alpha: 0.45)
                          : AppColors.border,
                    ),
                  ),
                _stage(
                  path[i],
                  isCurrent: i == currentIndex,
                  isPast: currentIndex > i || current == RescueTier.closed,
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          Text(
            caption,
            style: GoogleFonts.inter(fontSize: 12.5, color: AppColors.slate, height: 1.45),
          ),
        ],
      ),
    );
  }

  Widget _stage(RescueTier tier, {required bool isCurrent, required bool isPast}) {
    final color = rescueTierColor(tier);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedContainer(
          duration: AppDurations.medium,
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: isCurrent ? color : Colors.white,
            border: Border.all(color: isCurrent ? color : AppColors.border, width: 1.5),
          ),
          child: Icon(
            isPast ? Icons.check_rounded : rescueTierIcon(tier),
            size: 18,
            color: isCurrent
                ? Colors.white
                : (isPast ? AppColors.mediumGray : AppColors.faint),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          tier.label,
          style: GoogleFonts.inter(
            fontSize: 11.5,
            fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w500,
            color: isCurrent ? AppColors.ink : AppColors.mediumGray,
          ),
        ),
      ],
    );
  }
}
