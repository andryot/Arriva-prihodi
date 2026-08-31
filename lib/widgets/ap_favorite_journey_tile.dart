import 'package:flutter/material.dart';

import '../models/journey.dart';
import '../style/theme.dart';

/// A saved two-leg journey in the favourites list.
///
/// Reads as three points rather than the two of [APFavoriteListTile], with the
/// change station called out in the middle.
class APFavoriteJourneyTile extends StatelessWidget {
  final Journey journey;
  final Function()? onTap;
  final Function()? onLongPress;

  const APFavoriteJourneyTile({
    Key? key,
    required this.journey,
    this.onTap,
    this.onLongPress,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final MyColors myColors = Theme.of(context).extension<MyColors>()!;

    return Card(
      key: key,
      margin: const EdgeInsets.symmetric(vertical: 10),
      color: Theme.of(context).colorScheme.background,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
      ),
      clipBehavior: Clip.antiAlias,
      elevation: 5,
      shadowColor: Theme.of(context).colorScheme.background.withOpacity(.8),
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.all(15),
          child: Row(
            children: [
              Icon(Icons.location_on, color: Theme.of(context).primaryColor),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  journey.from,
                  style: const TextStyle(fontSize: 10),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 4),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.transfer_within_a_station,
                    size: 16,
                    color: Theme.of(context).hintColor,
                  ),
                  SizedBox(
                    width: 60,
                    child: Text(
                      journey.transfer,
                      style: TextStyle(
                        fontSize: 8,
                        color: Theme.of(context).hintColor,
                      ),
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  journey.destination,
                  style: const TextStyle(fontSize: 10),
                  textAlign: TextAlign.end,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 5),
              Icon(Icons.location_on, color: myColors.secondLocationColor),
            ],
          ),
        ),
      ),
    );
  }
}
