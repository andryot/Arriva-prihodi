import 'ride.dart';

/// A saved two-leg journey: ride to [transfer], change buses, ride on to
/// [destination].
///
/// Like [Ride] favourites, this stores the *route* only — never a specific
/// departure — so a favourite cannot go stale when Arriva changes the
/// timetable. Concrete departures are [JourneyOption]s, recomputed on demand.
class Journey {
  final String from;
  final String transfer;
  final String destination;

  const Journey({
    required this.from,
    required this.transfer,
    required this.destination,
  });

  Journey.fromJson(Map<String, dynamic> json)
      : from = json[JourneyJsonKey.from].toString(),
        transfer = json[JourneyJsonKey.transfer].toString(),
        destination = json[JourneyJsonKey.destination].toString();

  Map<String, Object?> toJson() => <String, Object?>{
        JourneyJsonKey.from: from,
        JourneyJsonKey.transfer: transfer,
        JourneyJsonKey.destination: destination,
      };

  @override
  bool operator ==(Object other) =>
      other is Journey &&
      from == other.from &&
      transfer == other.transfer &&
      destination == other.destination;

  @override
  int get hashCode => Object.hash(from, transfer, destination);
}

abstract class JourneyJsonKey {
  static const String from = 'from';
  static const String transfer = 'transfer';
  static const String destination = 'destination';
}

/// One concrete way to travel a [Journey] on a given day.
class JourneyOption {
  final Ride leg1;
  final Ride leg2;

  /// Minutes between arriving on [leg1] and departing on [leg2].
  final int waitMinutes;

  /// Minutes from the first departure to the final arrival, including the wait.
  final int totalMinutes;

  /// Combined fare of both legs, already formatted (e.g. "7,50 €").
  ///
  /// This is the sum of two separate tickets. Arriva may sell a cheaper
  /// through-ticket for the same trip, so it is an upper bound, not a quote.
  final String? totalPrice;

  const JourneyOption({
    required this.leg1,
    required this.leg2,
    required this.waitMinutes,
    required this.totalMinutes,
    this.totalPrice,
  });

  /// Platform to wait on at the transfer station, when Arriva publishes one.
  String? get transferLane =>
      leg2.lane == null || leg2.lane == '/' ? null : leg2.lane;
}
