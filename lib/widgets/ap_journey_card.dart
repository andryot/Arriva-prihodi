import 'package:flutter/material.dart';

import '../models/journey.dart';
import '../style/theme.dart';

/// One workable connection: ride, wait, ride.
///
/// The wait is the part a traveller actually decides on, so it is the visual
/// centre of the card rather than a detail line.
class APJourneyCard extends StatelessWidget {
  final Journey journey;
  final JourneyOption option;
  final bool isNext;

  const APJourneyCard({
    Key? key,
    required this.journey,
    required this.option,
    this.isNext = false,
  }) : super(key: key);

  static String formatDuration(int minutes) {
    if (minutes < 60) return '$minutes min';
    final int hours = minutes ~/ 60;
    final int rest = minutes % 60;
    return rest == 0 ? '$hours h' : '$hours h $rest min';
  }

  @override
  Widget build(BuildContext context) {
    final MyColors myColors = Theme.of(context).extension<MyColors>()!;
    final Color accent = Theme.of(context).primaryColor;

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
      color: Theme.of(context).cardColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: isNext ? BorderSide(color: accent, width: 2) : BorderSide.none,
      ),
      elevation: 4,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (isNext) ...[
              Text(
                'Naslednja povezava',
                style: TextStyle(
                  color: accent,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
            ],
            _leg(
              context,
              from: journey.from,
              to: journey.transfer,
              start: option.leg1.startTime,
              end: option.leg1.endTime,
              company: option.leg1.busCompany,
              lane: option.leg1.lane,
              color: accent,
            ),
            _transferBanner(context, myColors),
            _leg(
              context,
              from: journey.transfer,
              to: journey.destination,
              start: option.leg2.startTime,
              end: option.leg2.endTime,
              company: option.leg2.busCompany,
              lane: option.leg2.lane,
              color: myColors.secondLocationColor ?? accent,
            ),
            const Divider(height: 24),
            _summary(context),
          ],
        ),
      ),
    );
  }

  Widget _leg(
    BuildContext context, {
    required String from,
    required String to,
    required String? start,
    required String? end,
    required String? company,
    required String? lane,
    required Color color,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.directions_bus, color: color, size: 20),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    '${start ?? '--:--'} → ${end ?? '--:--'}',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  if (lane != null && lane != '/') ...[
                    const SizedBox(width: 8),
                    Text(
                      'peron $lane',
                      style: TextStyle(
                        fontSize: 11,
                        color: Theme.of(context).hintColor,
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 2),
              Text(
                '$from → $to',
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).hintColor,
                ),
              ),
              if (company != null && company != '/')
                Text(
                  company,
                  style: TextStyle(
                    fontSize: 10,
                    color: Theme.of(context).hintColor,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  /// The change itself — how long you have, and where.
  Widget _transferBanner(BuildContext context, MyColors myColors) {
    final bool isTight = option.waitMinutes < 10;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          const SizedBox(width: 4),
          SizedBox(
            width: 12,
            child: Column(
              children: List<Widget>.generate(
                3,
                (_) => Container(
                  width: 2,
                  height: 4,
                  margin: const EdgeInsets.symmetric(vertical: 1),
                  color: Theme.of(context).hintColor,
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Icon(
            isTight
                ? Icons.warning_amber_rounded
                : Icons.transfer_within_a_station,
            size: 18,
            color: isTight ? Colors.orange : Theme.of(context).hintColor,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              '${formatDuration(option.waitMinutes)} za prestop'
              '${option.transferLane != null ? ' • peron ${option.transferLane}' : ''}',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: isTight ? Colors.orange : Theme.of(context).hintColor,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _summary(BuildContext context) {
    return Row(
      children: [
        Icon(Icons.schedule, size: 15, color: Theme.of(context).hintColor),
        const SizedBox(width: 5),
        Text(
          'Skupaj ${formatDuration(option.totalMinutes)}',
          style: const TextStyle(fontSize: 12),
        ),
        const Spacer(),
        if (option.totalPrice != null) ...[
          Text(
            option.totalPrice!,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
          ),
          const SizedBox(width: 4),
          // Two separate tickets; Arriva may sell a cheaper through-fare.
          Text(
            '(2 vozovnici)',
            style: TextStyle(fontSize: 10, color: Theme.of(context).hintColor),
          ),
        ],
      ],
    );
  }
}
