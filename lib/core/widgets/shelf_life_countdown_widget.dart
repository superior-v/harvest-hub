import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:harvest/core/constants/app_constants.dart';
import 'package:harvest/core/services/shelf_life_predictor_service.dart';
import 'package:harvest/core/widgets/app_ui.dart';

/// Interactive UI Card displaying dynamic AI Shelf-Life Prediction,
/// storage condition selectors, and real-time decay countdown.
class ShelfLifeForecastCard extends StatefulWidget {
  final ShelfLifePrediction prediction;
  final StorageCondition selectedStorage;
  final ValueChanged<StorageCondition> onStorageChanged;
  final VoidCallback? onApplyDeadlineToForm;

  const ShelfLifeForecastCard({
    super.key,
    required this.prediction,
    required this.selectedStorage,
    required this.onStorageChanged,
    this.onApplyDeadlineToForm,
  });

  @override
  State<ShelfLifeForecastCard> createState() => _ShelfLifeForecastCardState();
}

class _ShelfLifeForecastCardState extends State<ShelfLifeForecastCard> {
  Timer? _ticker;
  late Duration _remainingDuration;

  @override
  void initState() {
    super.initState();
    _updateRemaining();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _updateRemaining());
  }

  void _updateRemaining() {
    final now = DateTime.now();
    final diff = widget.prediction.safeConsumptionExpiry.difference(now);
    if (mounted) {
      setState(() {
        _remainingDuration = diff.isNegative ? Duration.zero : diff;
      });
    }
  }

  @override
  void didUpdateWidget(covariant ShelfLifeForecastCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.prediction.safeConsumptionExpiry !=
        widget.prediction.safeConsumptionExpiry) {
      _updateRemaining();
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  String _formatTimer() {
    if (!widget.prediction.isPerishable) return 'Indefinite';
    final hours = _remainingDuration.inHours;
    final minutes = _remainingDuration.inMinutes % 60;
    final seconds = _remainingDuration.inSeconds % 60;
    return '${hours.toString().padLeft(2, '0')}h : ${minutes.toString().padLeft(2, '0')}m : ${seconds.toString().padLeft(2, '0')}s';
  }

  /// Urgency mapped onto the app's reserved status colours.
  Color _statusColor(UrgencyLevel urgency) {
    switch (urgency) {
      case UrgencyLevel.critical:
        return AppColors.error;
      case UrgencyLevel.urgent:
      case UrgencyLevel.moderate:
        return AppColors.warning;
      case UrgencyLevel.stable:
        return AppColors.success;
      case UrgencyLevel.indefinite:
        return AppColors.info;
    }
  }

  IconData _statusIcon(UrgencyLevel urgency) {
    switch (urgency) {
      case UrgencyLevel.critical:
        return Icons.timer_off_rounded;
      case UrgencyLevel.urgent:
        return Icons.bolt_rounded;
      case UrgencyLevel.moderate:
        return Icons.hourglass_top_rounded;
      case UrgencyLevel.stable:
        return Icons.eco_rounded;
      case UrgencyLevel.indefinite:
        return Icons.inventory_2_rounded;
    }
  }

  /// Drops a leading emoji from service-provided copy; the icon carries it.
  String _plain(String text) =>
      text.replaceFirst(RegExp(r'^[^\x00-\x7F]+\s*'), '').trim();

  TextStyle get _eyebrow => GoogleFonts.inter(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        letterSpacing: 1,
        color: AppColors.mediumGray,
      );

  @override
  Widget build(BuildContext context) {
    final pred = widget.prediction;
    final color = _statusColor(pred.urgency);
    final deadline = pred.recommendedPickupDeadline;

    // Share of a 48-hour window that is still safe; anything longer reads full.
    final windowFraction = pred.isPerishable
        ? (_remainingDuration.inSeconds / (48 * 3600)).clamp(0.0, 1.0)
        : 1.0;

    return AppCard(
      shadow: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            children: [
              IconBadge(icon: _statusIcon(pred.urgency), color: color, size: 38),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Shelf-life forecast',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.outfit(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      'Decay prediction (USDA / WHO standards)',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(fontSize: 11.5, color: AppColors.slate),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          AnimatedSwitcher(
            duration: AppDurations.fast,
            layoutBuilder: (current, previous) => Stack(
              alignment: Alignment.centerLeft,
              children: [...previous, if (current != null) current],
            ),
            child: StatusPill(
              key: ValueKey(pred.urgency),
              label: _plain(pred.urgencyLabel),
              color: color,
              icon: _statusIcon(pred.urgency),
            ),
          ),

          const SizedBox(height: 14),

          // Live countdown
          AnimatedContainer(
            duration: AppDurations.medium,
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(AppDimensions.radiusM),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      flex: 3,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'SAFE TO EAT FOR',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: _eyebrow,
                          ),
                          const SizedBox(height: 4),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              _formatTimer(),
                              style: GoogleFonts.outfit(
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.3,
                                height: 1.1,
                                color: AppColors.ink,
                                fontFeatures: const [FontFeature.tabularFigures()],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            'PICKUP BY',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: _eyebrow,
                          ),
                          const SizedBox(height: 4),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerRight,
                            child: Text(
                              '${deadline.hour.toString().padLeft(2, '0')}:${deadline.minute.toString().padLeft(2, '0')}',
                              style: GoogleFonts.outfit(
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.3,
                                height: 1.1,
                                color: AppColors.ink,
                                fontFeatures: const [FontFeature.tabularFigures()],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (pred.isPerishable) ...[
                  const SizedBox(height: 12),
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: windowFraction),
                    duration: const Duration(milliseconds: 450),
                    curve: AppMotion.emphasized,
                    builder: (context, value, _) => ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: value,
                        minHeight: 6,
                        backgroundColor: Colors.white,
                        valueColor: AlwaysStoppedAnimation(color),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Now', style: GoogleFonts.inter(fontSize: 11, color: AppColors.slate)),
                      Text('48 h or more', style: GoogleFonts.inter(fontSize: 11, color: AppColors.slate)),
                    ],
                  ),
                ],
              ],
            ),
          ),

          const SizedBox(height: 16),

          // Storage condition selector
          Text(
            'How is it stored?',
            style: GoogleFonts.inter(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'Storage changes how fast food decays.',
            style: GoogleFonts.inter(fontSize: 12, color: AppColors.slate),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _buildStorageChip(
                label: 'Room temp (25°C)',
                icon: Icons.wb_sunny_outlined,
                value: StorageCondition.roomTemperature,
              ),
              _buildStorageChip(
                label: 'Refrigerated (< 4°C)',
                icon: Icons.ac_unit_rounded,
                value: StorageCondition.refrigerated,
              ),
              _buildStorageChip(
                label: 'Airtight sealed',
                icon: Icons.lock_outline_rounded,
                value: StorageCondition.airtightSealed,
              ),
            ],
          ),

          const SizedBox(height: 14),

          // Storage tip
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.mist,
              borderRadius: BorderRadius.circular(AppDimensions.radiusS),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.lightbulb_outline_rounded, size: 16, color: AppColors.deepGreen),
                const SizedBox(width: 8),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: AppDurations.fast,
                    layoutBuilder: (current, previous) => Stack(
                      alignment: Alignment.topLeft,
                      children: [...previous, if (current != null) current],
                    ),
                    child: Text(
                      _plain(pred.optimalStorageTip),
                      key: ValueKey(pred.optimalStorageTip),
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        color: AppColors.slate,
                        height: 1.4,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStorageChip({
    required String label,
    required IconData icon,
    required StorageCondition value,
  }) {
    return AppFilterChip(
      label: label,
      icon: icon,
      color: RolePalette.donor.deep,
      selected: widget.selectedStorage == value,
      onTap: () => widget.onStorageChanged(value),
    );
  }
}
