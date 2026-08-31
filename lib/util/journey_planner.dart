import '../models/journey.dart';
import '../models/ride.dart';

/// Pairs the rides of two legs into workable connections.
///
/// Pure and network-free on purpose: everything it needs is already on the
/// [Ride]s, which makes the awkward parts (midnight rollover, minimum change
/// time) directly testable.
abstract class JourneyPlanner {
  /// Default breathing room at the transfer station.
  ///
  /// Arriva publishes no live positions, so a connection is only ever a
  /// scheduled promise. Ten minutes is short enough to stay useful and long
  /// enough to survive a slightly late bus.
  static const int defaultMinTransferMinutes = 10;

  /// How long a wait may get before a pairing stops being a "connection".
  static const int defaultMaxWaitMinutes = 120;

  /// Minutes since midnight, or null when [time] is not `HH:mm`.
  static int? parseMinutes(String? time) {
    if (time == null) return null;

    final List<String> parts = time.trim().split(':');
    if (parts.length != 2) return null;

    final int? hours = int.tryParse(parts[0]);
    final int? minutes = int.tryParse(parts[1]);
    if (hours == null || minutes == null) return null;
    if (hours < 0 || hours > 23 || minutes < 0 || minutes > 59) return null;

    return hours * 60 + minutes;
  }

  /// [to] minus [from], rolling over midnight.
  ///
  /// Timetable times carry no date, so a leg arriving 23:50 and one departing
  /// 00:15 would otherwise subtract to -1415 minutes. Anything negative is
  /// read as "the next day" instead.
  static int minutesBetween(int from, int to) {
    final int delta = to - from;
    return delta < 0 ? delta + 24 * 60 : delta;
  }

  /// Parses a formatted price ("4,50 €") back to a number, or null.
  static double? parsePrice(String? price) {
    if (price == null) return null;
    final String digits = price.replaceAll('€', '').replaceAll(',', '.').trim();
    return double.tryParse(digits);
  }

  static String? _formatTotalPrice(Ride leg1, Ride leg2) {
    final double? first = parsePrice(leg1.price);
    final double? second = parsePrice(leg2.price);
    if (first == null || second == null) return null;

    return '${(first + second).toStringAsFixed(2).replaceAll('.', ',')} €';
  }

  /// Builds every workable connection from [leg1Rides] to [leg2Rides].
  ///
  /// For each first-leg ride only the earliest catchable second-leg ride is
  /// kept — a later one is strictly worse for the same departure. The result is
  /// ordered by first departure, matching how the direct timetable reads.
  static List<JourneyOption> pair(
    List<Ride> leg1Rides,
    List<Ride> leg2Rides, {
    int minTransferMinutes = defaultMinTransferMinutes,
    int maxWaitMinutes = defaultMaxWaitMinutes,
  }) {
    // Both endpoints must be readable before a ride is a candidate. Checking
    // later would let one unusable arrival time discard an otherwise fine
    // pairing rather than falling through to the next departure.
    final List<_TimedRide> firstLegs = _TimedRide.from(leg1Rides);
    final List<_TimedRide> secondLegs = _TimedRide.from(leg2Rides);

    final List<JourneyOption> options = [];

    for (final _TimedRide first in firstLegs) {
      _TimedRide? best;
      int bestWait = 0;

      for (final _TimedRide second in secondLegs) {
        final int wait = minutesBetween(first.end, second.start);
        if (wait < minTransferMinutes || wait > maxWaitMinutes) continue;

        if (best == null || wait < bestWait) {
          best = second;
          bestWait = wait;
        }
      }

      if (best == null) continue;

      options.add(
        JourneyOption(
          leg1: first.ride,
          leg2: best.ride,
          waitMinutes: bestWait,
          totalMinutes: minutesBetween(first.start, best.end),
          totalPrice: _formatTotalPrice(first.ride, best.ride),
        ),
      );
    }

    options.sort((JourneyOption a, JourneyOption b) =>
        a.leg1.startTime!.compareTo(b.leg1.startTime!));

    return _dedupe(options);
  }

  /// Collapses connections a traveller cannot tell apart.
  ///
  /// Arriva often lists the same departure twice — two records with identical
  /// leg times that differ only in which one carries a platform number. Showing
  /// both is noise, so the richer record wins.
  static List<JourneyOption> _dedupe(List<JourneyOption> options) {
    final Map<String, JourneyOption> best = <String, JourneyOption>{};
    final List<String> order = [];

    int detail(JourneyOption o) {
      int score = 0;
      for (final String? field in <String?>[
        o.leg1.lane,
        o.leg2.lane,
        o.leg1.busCompany,
        o.leg2.busCompany,
      ]) {
        if (field != null && field != '/' && field.isNotEmpty) score++;
      }
      return score;
    }

    for (final JourneyOption option in options) {
      final String key = [
        option.leg1.startTime,
        option.leg1.endTime,
        option.leg2.startTime,
        option.leg2.endTime,
      ].join('|');

      final JourneyOption? existing = best[key];
      if (existing == null) {
        best[key] = option;
        order.add(key);
      } else if (detail(option) > detail(existing)) {
        best[key] = option;
      }
    }

    return order.map((String k) => best[k]!).toList();
  }

  /// Orders candidate change points so the useful ones surface first.
  ///
  /// Arriva marks its proper bus stations with an `AP` suffix (*avtobusna
  /// postaja*) and larger interchanges often carry `Ž`/`ŽP` for the railway
  /// station. Those are where lines actually meet, so they lead; everything
  /// else follows alphabetically.
  ///
  /// This ranks by *name*, which is a heuristic, not proof of service — the
  /// only way to know a change really works is to query both legs.
  static List<String> rankTransferStations(List<String> names) {
    int rank(String name) {
      final String trimmed = name.trim();
      final String upper = trimmed.toUpperCase();

      if (upper.endsWith(' AP')) return 0;
      if (upper.endsWith(' ŽP') || upper.endsWith(' Ž')) return 1;
      // A bare settlement name (no qualifier after it) is usually the main
      // stop for that place, ahead of its side stops like "Kranj Globus".
      if (!trimmed.contains(' ')) return 2;
      return 3;
    }

    final List<String> sorted = List<String>.from(names);
    sorted.sort((String a, String b) {
      final int byRank = rank(a).compareTo(rank(b));
      if (byRank != 0) return byRank;
      return a.toLowerCase().compareTo(b.toLowerCase());
    });

    return sorted;
  }
}

/// A ride whose departure and arrival times are both known to be readable.
class _TimedRide {
  final Ride ride;
  final int start;
  final int end;

  const _TimedRide(this.ride, this.start, this.end);

  static List<_TimedRide> from(List<Ride> rides) {
    final List<_TimedRide> timed = [];

    for (final Ride ride in rides) {
      final int? start = JourneyPlanner.parseMinutes(ride.startTime);
      final int? end = JourneyPlanner.parseMinutes(ride.endTime);
      if (start == null || end == null) continue;

      timed.add(_TimedRide(ride, start, end));
    }

    return timed;
  }
}
