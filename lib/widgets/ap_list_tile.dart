import 'package:flutter/material.dart';

import '../bloc/timetable/timetable_bloc.dart';
import '../models/ride.dart';
import '../style/theme.dart';
import 'ap_journey_card.dart';

/// A single direct ride, in the same visual language as [APJourneyCard].
///
/// Every row is rendered unconditionally, even when a value is missing. The
/// timetable's auto-scroll measures the first tile and assumes all tiles share
/// that height, so a line that appears only sometimes would send it to the
/// wrong offset.
class APListTile extends StatelessWidget {
  final int index;
  final Ride ride;
  final Function()? onTap;
  final TimetableBloc blocProvider;
  final int nextRide;

  const APListTile({
    Key? key,
    required this.ride,
    required this.index,
    required this.blocProvider,
    required this.nextRide,
    this.onTap,
  }) : super(key: key);

  static String _orDash(String? value) =>
      (value == null || value.isEmpty || value == '/') ? '–' : value;

  @override
  Widget build(BuildContext context) {
    final Size size = MediaQuery.of(context).size;
    final double paddingTop = MediaQuery.of(context).padding.top;

    WidgetsBinding.instance.addPostFrameCallback(
      (_) => blocProvider.calculateScroll(size, paddingTop),
    );

    final MyColors myColors = Theme.of(context).extension<MyColors>()!;
    final Color accent = Theme.of(context).primaryColor;
    final bool isExpired = index < nextRide;
    final bool isNext = index == nextRide;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20.0),
      child: Column(
        children: [
          Material(
            color: isExpired
                ? myColors.expiredRideColor
                : Theme.of(context).colorScheme.background,
            clipBehavior: Clip.hardEdge,
            shadowColor: Colors.grey,
            elevation: isNext ? 4 : 1,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: isNext
                  ? BorderSide(color: accent, width: 2)
                  : BorderSide.none,
            ),
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _times(context, accent, isExpired),
                    const SizedBox(height: 2),
                    _route(context),
                    const Divider(height: 20),
                    _summary(context),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  Widget _times(BuildContext context, Color accent, bool isExpired) {
    return Row(
      children: [
        Icon(
          Icons.directions_bus,
          size: 20,
          color: isExpired ? Theme.of(context).hintColor : accent,
        ),
        const SizedBox(width: 12),
        Text(
          '${ride.startTime ?? '--:--'} → ${ride.endTime ?? '--:--'}',
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        const Spacer(),
        if (ride.lane != null && ride.lane != '/')
          Text(
            'peron ${ride.lane}',
            style: TextStyle(fontSize: 11, color: Theme.of(context).hintColor),
          ),
      ],
    );
  }

  Widget _route(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${ride.from} → ${ride.destination}',
            style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          Text(
            // Rendered even when empty so every tile keeps the same height.
            (ride.busCompany == null || ride.busCompany == '/')
                ? ''
                : ride.busCompany!,
            style: TextStyle(fontSize: 10, color: Theme.of(context).hintColor),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _summary(BuildContext context) {
    final int? minutes = int.tryParse(ride.duration ?? '');

    return Row(
      children: [
        Icon(Icons.schedule, size: 15, color: Theme.of(context).hintColor),
        const SizedBox(width: 5),
        Text(
          minutes == null
              ? _orDash(ride.duration)
              : APJourneyCard.formatDuration(minutes),
          style: const TextStyle(fontSize: 12),
        ),
        const SizedBox(width: 14),
        Icon(Icons.straighten, size: 15, color: Theme.of(context).hintColor),
        const SizedBox(width: 5),
        Text(
          _orDash(ride.distance),
          style: const TextStyle(fontSize: 12),
        ),
        const Spacer(),
        Text(
          _orDash(ride.price),
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
        ),
      ],
    );
  }
}
