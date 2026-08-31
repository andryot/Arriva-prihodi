import 'package:bus_time_table/models/journey.dart';
import 'package:bus_time_table/models/ride.dart';
import 'package:bus_time_table/util/journey_planner.dart';
import 'package:flutter_test/flutter_test.dart';

Ride ride(String start, String end, {String? price}) => Ride(
      from: 'A',
      destination: 'B',
      startTime: start,
      endTime: end,
      price: price,
    );

void main() {
  group('parseMinutes', () {
    test('parses HH:mm', () {
      expect(JourneyPlanner.parseMinutes('00:00'), 0);
      expect(JourneyPlanner.parseMinutes('04:20'), 260);
      expect(JourneyPlanner.parseMinutes('23:59'), 1439);
    });

    test('rejects malformed and out-of-range input', () {
      for (final String bad in [
        '',
        'abc',
        '4:20:00',
        '24:00',
        '12:60',
        '-1:00'
      ]) {
        expect(JourneyPlanner.parseMinutes(bad), isNull, reason: bad);
      }
      expect(JourneyPlanner.parseMinutes(null), isNull);
    });
  });

  group('minutesBetween', () {
    test('handles a normal same-day gap', () {
      expect(JourneyPlanner.minutesBetween(260, 300), 40);
    });

    test('rolls over midnight instead of going negative', () {
      // 23:50 -> 00:15 is 25 minutes, not -1415.
      expect(JourneyPlanner.minutesBetween(23 * 60 + 50, 15), 25);
    });
  });

  group('pair', () {
    test('picks the earliest catchable second leg', () {
      final options = JourneyPlanner.pair(
        [ride('04:20', '04:59')],
        [
          ride('05:00', '05:30'),
          ride('05:25', '05:53'),
          ride('06:25', '06:53')
        ],
        minTransferMinutes: 10,
      );

      expect(options, hasLength(1));
      // 05:00 is only 1 minute after arrival, so it must be skipped.
      expect(options.single.leg2.startTime, '05:25');
      expect(options.single.waitMinutes, 26);
      expect(options.single.totalMinutes, 93);
    });

    test('honours the minimum transfer time', () {
      final tight = JourneyPlanner.pair(
        [ride('08:00', '08:30')],
        [ride('08:35', '09:00')],
        minTransferMinutes: 10,
      );
      expect(tight, isEmpty);

      final relaxed = JourneyPlanner.pair(
        [ride('08:00', '08:30')],
        [ride('08:35', '09:00')],
        minTransferMinutes: 5,
      );
      expect(relaxed.single.waitMinutes, 5);
    });

    test('drops waits longer than the cap', () {
      final options = JourneyPlanner.pair(
        [ride('08:00', '08:30')],
        [ride('12:00', '12:30')],
        maxWaitMinutes: 120,
      );
      expect(options, isEmpty);
    });

    test('connects across midnight', () {
      final options = JourneyPlanner.pair(
        [ride('23:00', '23:50')],
        [ride('00:15', '00:45')],
        minTransferMinutes: 10,
      );

      expect(options.single.waitMinutes, 25);
      // 23:00 -> 00:45 is 105 minutes across the day boundary.
      expect(options.single.totalMinutes, 105);
    });

    test('sums both fares', () {
      final options = JourneyPlanner.pair(
        [ride('08:00', '08:30', price: '4,50 €')],
        [ride('09:00', '09:30', price: '3,00 €')],
      );
      expect(options.single.totalPrice, '7,50 €');
    });

    test('leaves the total price null when a leg has no fare', () {
      final options = JourneyPlanner.pair(
        [ride('08:00', '08:30', price: '4,50 €')],
        [ride('09:00', '09:30')],
      );
      expect(options.single.totalPrice, isNull);
    });

    test('skips rides with unusable times instead of throwing', () {
      final options = JourneyPlanner.pair(
        [ride('nope', '08:30'), ride('08:00', '08:30')],
        [ride('09:00', 'nope'), ride('09:05', '09:30')],
      );
      expect(options.single.leg2.startTime, '09:05');
    });

    test('returns results ordered by first departure', () {
      final options = JourneyPlanner.pair(
        [
          ride('09:00', '09:30'),
          ride('07:00', '07:30'),
          ride('08:00', '08:30')
        ],
        [
          ride('07:45', '08:15'),
          ride('08:45', '09:15'),
          ride('09:45', '10:15')
        ],
      );
      expect(
        options.map((JourneyOption o) => o.leg1.startTime),
        ['07:00', '08:00', '09:00'],
      );
    });
  });
  group('rankTransferStations', () {
    test('puts bus stations first, then railway, then bare place names', () {
      final ranked = JourneyPlanner.rankTransferStations([
        'Kranj Globus',
        'Domžale',
        'Kranj ŽP',
        'Kranj AP',
        'Cerklje na Gorenjskem',
      ]);

      expect(ranked, [
        'Kranj AP',
        'Kranj ŽP',
        'Domžale',
        'Cerklje na Gorenjskem',
        'Kranj Globus',
      ]);
    });

    test('is alphabetical within a rank and case-insensitive', () {
      final ranked = JourneyPlanner.rankTransferStations([
        'Zagorje AP',
        'ajdovščina AP',
        'Bled AP',
      ]);
      expect(ranked, ['ajdovščina AP', 'Bled AP', 'Zagorje AP']);
    });

    test('does not mutate the caller list', () {
      final input = ['Zzz', 'Kranj AP'];
      JourneyPlanner.rankTransferStations(input);
      expect(input, ['Zzz', 'Kranj AP']);
    });

    test('handles an empty list', () {
      expect(JourneyPlanner.rankTransferStations([]), isEmpty);
    });
  });
  group('duplicate collapsing', () {
    test('collapses identical leg times, keeping the richer record', () {
      const bare = Ride(
          from: 'A', destination: 'B', startTime: '05:05', endTime: '05:42');
      const withLane = Ride(
          from: 'A',
          destination: 'B',
          startTime: '05:05',
          endTime: '05:42',
          lane: '8');
      final second = ride('06:25', '06:53', price: null);

      final options = JourneyPlanner.pair([bare, withLane], [second]);

      expect(options, hasLength(1));
      expect(options.single.leg1.lane, '8');
    });

    test('keeps genuinely different departures', () {
      final options = JourneyPlanner.pair(
        [ride('05:05', '05:42'), ride('05:30', '06:07')],
        [ride('06:25', '06:53')],
      );
      expect(options, hasLength(2));
    });
  });
}
