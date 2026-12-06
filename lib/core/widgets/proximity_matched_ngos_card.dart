import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:harvest/core/constants/app_constants.dart';
import 'package:harvest/core/services/proximity_matching_service.dart';
import 'package:harvest/core/widgets/app_ui.dart';

/// Interactive UI Card displaying AI Proximity-Matched NGOs & Shelters
class ProximityMatchedNgosCard extends StatelessWidget {
  final List<ProximityMatchResult> matches;
  final ValueChanged<RecipientCandidate>? onSelectRecipient;

  const ProximityMatchedNgosCard({
    super.key,
    required this.matches,
    this.onSelectRecipient,
  });

  static const RolePalette _role = RolePalette.donor;

  Future<void> _makePhoneCall(String phoneNumber) async {
    final uri = Uri.parse('tel:$phoneNumber');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (matches.isEmpty) return const SizedBox.shrink();

    final topMatches = matches.take(3).toList();

    return AppCard(
      shadow: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            children: [
              IconBadge(icon: Icons.radar_rounded, color: _role.mid, size: 38),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Nearby matches',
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
                      'Ranked by distance and urgency',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(fontSize: 11.5, color: AppColors.slate),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              StatusPill(
                label: '${matches.length} nearby',
                color: _role.mid,
                icon: Icons.place_rounded,
                dense: true,
              ),
            ],
          ),

          const SizedBox(height: 6),

          for (var i = 0; i < topMatches.length; i++) ...[
            if (i > 0) const Divider(height: 1),
            FadeSlideIn(
              index: i,
              child: _MatchRow(
                match: topMatches[i],
                isTop: i == 0,
                onCall: () => _makePhoneCall(topMatches[i].recipient.phone),
                onSelect: () {
                  final match = topMatches[i];
                  if (onSelectRecipient != null) {
                    onSelectRecipient!(match.recipient);
                  }
                  AppSnack.success(
                    context,
                    'Priority dispatch requested to ${match.recipient.name}',
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _MatchRow extends StatelessWidget {
  final ProximityMatchResult match;
  final bool isTop;
  final VoidCallback onCall;
  final VoidCallback onSelect;

  const _MatchRow({
    required this.match,
    required this.isTop,
    required this.onCall,
    required this.onSelect,
  });

  static const RolePalette _role = RolePalette.donor;

  @override
  Widget build(BuildContext context) {
    final score = match.matchScore.clamp(0.0, 100.0).toDouble();

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (isTop || match.urgencyStatus == 'CRITICAL DISPATCH') ...[
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if (isTop)
                  const StatusPill(
                    label: 'Best match',
                    color: AppColors.wheatDeep,
                    icon: Icons.star_rounded,
                    dense: true,
                  ),
                if (match.urgencyStatus == 'CRITICAL DISPATCH')
                  const StatusPill(
                    label: 'Rapid dispatch',
                    color: AppColors.error,
                    icon: Icons.bolt_rounded,
                    dense: true,
                  ),
              ],
            ),
            const SizedBox(height: 8),
          ],

          // Name, type and score
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      match.recipient.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${match.recipient.organizationType} • Feeds ${match.recipient.beneficiaryCapacity}+ people',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(fontSize: 12, color: AppColors.slate),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  AnimatedCount(
                    value: score,
                    suffix: '%',
                    duration: const Duration(milliseconds: 450),
                    style: GoogleFonts.outfit(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.3,
                      height: 1.1,
                      color: AppColors.ink,
                    ),
                  ),
                  Text(
                    'match',
                    style: GoogleFonts.inter(fontSize: 11, color: AppColors.slate),
                  ),
                ],
              ),
            ],
          ),

          const SizedBox(height: 10),

          // Match score bar
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: score / 100),
            duration: const Duration(milliseconds: 450),
            curve: AppMotion.emphasized,
            builder: (context, value, _) => ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: value,
                minHeight: 5,
                backgroundColor: AppColors.mist,
                valueColor: AlwaysStoppedAnimation(isTop ? _role.mid : AppColors.faint),
              ),
            ),
          ),

          const SizedBox(height: 10),

          // Distance, ETA and actions
          Row(
            children: [
              Icon(Icons.near_me_rounded, size: 14, color: _role.mid),
              const SizedBox(width: 4),
              Text(
                match.formattedDistance,
                style: GoogleFonts.inter(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(width: 10),
              const Icon(Icons.directions_car_rounded, size: 14, color: AppColors.mediumGray),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  match.formattedEta,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(fontSize: 12, color: AppColors.slate),
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          Row(
            children: [
              Expanded(
                child: isTop
                    ? FilledButton(
                        onPressed: onSelect,
                        style: FilledButton.styleFrom(
                          backgroundColor: _role.mid,
                          minimumSize: const Size(0, 44),
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          textStyle: GoogleFonts.inter(fontSize: 13.5, fontWeight: FontWeight.w700),
                        ),
                        child: const Text('Direct alert'),
                      )
                    : OutlinedButton(
                        onPressed: onSelect,
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 44),
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          textStyle: GoogleFonts.inter(fontSize: 13.5, fontWeight: FontWeight.w600),
                        ),
                        child: const Text('Select'),
                      ),
              ),
              const SizedBox(width: 8),
              IconButton(
                onPressed: onCall,
                icon: Icon(Icons.phone_rounded, size: 19, color: _role.mid),
                style: IconButton.styleFrom(
                  backgroundColor: _role.pale,
                  minimumSize: const Size(44, 44),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppDimensions.radiusM),
                  ),
                ),
                tooltip: 'Call hub',
              ),
            ],
          ),
        ],
      ),
    );
  }
}
