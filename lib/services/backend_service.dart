import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as parser;
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

import '../bloc/global/global_bloc.dart';
import '../config/config.dart';
import '../models/journey.dart';
import '../models/query_parameters.dart';
import '../models/ride.dart';
import '../models/route_stop.dart';
import '../models/station.dart';
import '../server/routes.dart';
import '../style/constants.dart';
import '../util/either.dart';
import '../util/failure.dart';
import '../util/journey_planner.dart';
import 'http_service.dart';

class BackendService {
  final GlobalBloc _globalBloc;
  final HttpService _httpService;
  static BackendService? _instance;
  static BackendService get instance => _instance!;

  /// Arrival stations per departure station code, kept for the lifetime of
  /// the app so typing in the destination field does not refetch on every
  /// keystroke.
  final Map<int, Set<String>> _reachableCache = <int, Set<String>>{};

  BackendService._(
      {required GlobalBloc globalBloc, required HttpService httpService})
      : _httpService = httpService,
        _globalBloc = globalBloc;

  factory BackendService({
    required GlobalBloc globalBloc,
    required HttpService httpService,
  }) {
    if (_instance != null) {
      throw StateError('BackendService already created');
    }

    _instance = BackendService._(
      globalBloc: globalBloc,
      httpService: httpService,
    );
    return _instance!;
  }

  /// Looks up a station code by its display name.
  ///
  /// Returns `null` instead of throwing when the name is unknown, which can
  /// happen for favorites saved before a station was renamed or dropped from
  /// the Arriva station list.
  int? _stationCode(String name) {
    final String needle = name.trim().toLowerCase();
    for (final Station station in _globalBloc.state.stations ?? const []) {
      if (station.name.trim().toLowerCase() == needle) return station.code;
    }
    return null;
  }

  /// Formats a `VZCL_CEN` value ("4.5") the way the site renders it ("4,50 €").
  String _formatPrice(Object? raw) {
    final num? price = raw is num ? raw : num.tryParse(raw?.toString() ?? '');
    if (price == null) return '/';
    return '${price.toStringAsFixed(2).replaceAll('.', ',')} €';
  }

  Future<Either<Failure, List<Ride>>> getTimetable(
    String from,
    String destination,
    DateTime date,
  ) async {
    final int? fromCode = _stationCode(from);
    final int? destinationCode = _stationCode(destination);

    if (fromCode == null || destinationCode == null) {
      return error(const BackendFailure());
    }

    final String dateParsed = DateFormat('dd.MM.yyyy').format(date);

    final http.Response? response = await _httpService.get(
      // The empty segment keeps the trailing slash: arriva.si 301-redirects
      // `/vozni-red` to `/vozni-red/`, so this saves a round trip.
      [APServerRoute.timetable, ''],
      queryParameters: <String, dynamic>{
        APServerRoute.queryParamDeparture: from,
        APServerRoute.queryParamDepartureId: fromCode.toString(),
        APServerRoute.queryParamDestination: destination,
        APServerRoute.queryParamdestinationId: destinationCode.toString(),
        APServerRoute.queryParamDate: dateParsed,
      },
    );

    if (response == null) {
      return error(const BackendFailure());
    } else if (response.statusCode == HttpStatus.requestTimeout) {
      return error(const ArrivaApiFailure());
    }

    final dom.Document document = parser.parse(response.body);

    final List<Ride> rideList = [];

    // Each connection carries its full payload in the `data-args` attribute of
    // its collapsible body. Everything the app shows is in there, so the ride
    // is built from that JSON rather than from the surrounding markup, which
    // Arriva rewrites whenever the site is restyled.
    for (final dom.Element connection
        in document.getElementsByClassName('connection')) {
      final List<dom.Element> collapsibles =
          connection.getElementsByClassName('accordion-collapse');

      final String? rawArgs = collapsibles.isEmpty
          ? null
          : collapsibles.first.attributes['data-args'];

      if (rawArgs == null) continue;

      final Map<String, dynamic> args;
      try {
        args = json.decode(rawArgs) as Map<String, dynamic>;
      } on FormatException catch (_) {
        continue;
      }

      final String? lane = args[QueryParametersJsonKey.rodPer]?.toString();
      final String? distance = args[QueryParametersJsonKey.rodKm]?.toString();

      rideList.add(
        Ride(
          from: from,
          destination: destination,
          startTime: args[QueryParametersJsonKey.rodIodh]?.toString(),
          endTime: args[QueryParametersJsonKey.rodIpri]?.toString(),
          duration: args[QueryParametersJsonKey.rodCas]?.toString() ?? '/',
          busCompany: args[QueryParametersJsonKey.rprNaz]?.toString() ?? '/',
          price: _formatPrice(args[QueryParametersJsonKey.vzclCen]),
          distance: distance == null || distance.isEmpty ? '/' : '$distance km',
          lane: lane == null || lane.isEmpty ? '/' : lane,
          queryParameters: QueryParameters.fromJson(args),
        ),
      );
    }

    return value(rideList);
  }

  Future<Either<Failure, List<RouteStop>>> getRouteStops(
    QueryParameters parameters,
  ) async {
    final http.Response? response = await _httpService.get(
      [
        APServerRoute.wpAdmin,
        APServerRoute.adminAjax,
      ],
      queryParameters: parameters.toJson(),
    );

    if (response == null) return error(const BackendFailure());

    final dom.Document document = parser.parse(response.body);

    final List<RouteStop> routeStopList = [];

    // Stops come back as `<div><span>time</span><span>station</span></div>`
    // rows inside a `middle-station-wrapper`. Scoping to that wrapper keeps a
    // stray span elsewhere in the fragment from shifting every pair by one.
    final List<dom.Element> wrappers =
        document.getElementsByClassName('middle-station-wrapper');

    final List<dom.Element> rows =
        wrappers.isEmpty ? <dom.Element>[document.documentElement!] : wrappers;

    for (final dom.Element wrapper in rows) {
      for (final dom.Element row in wrapper.children) {
        final List<dom.Element> spans = row
            .getElementsByTagName('span')
            .where((dom.Element span) => span.text.trim().isNotEmpty)
            .toList();

        if (spans.length < 2) continue;

        routeStopList.add(RouteStop(
          time: spans[0].text.trim(),
          station: spans[1].text.trim(),
        ));
      }
    }

    return value(routeStopList);
  }

  /// Builds a signed URI for the alpetour station web service.
  ///
  /// The service authenticates with `md5(apiKey + timestamp)`, where the
  /// timestamp is sent alongside as `cTIMESTAMP`.
  Uri _stationsUri(String path,
      [Map<String, String> extraParameters = const {}]) {
    final String timestamp =
        DateFormat("yyyyMMddHHmmss").format(DateTime.now());

    return Uri(
      scheme: Config.backendApiScheme,
      host: Config.stationsApiHost,
      path: path,
      queryParameters: {
        "JSON": "1",
        "cTOKEN": md5.convert(utf8.encode("$apiKey$timestamp")).toString(),
        "cTIMESTAMP": timestamp,
        ...extraParameters,
      },
    );
  }

  Future<List<Station>> _fetchStations(Uri uri, String listKey) async {
    final http.Response response = await http.get(uri).timeout(
        HttpService.timeoutDuration,
        onTimeout: () => throw Exception());

    if (response.statusCode != HttpStatus.ok) throw Exception();

    final List<dynamic> jsonList = json.decode(response.body)[0][listKey];

    return jsonList
        .map<Station>((dynamic e) => Station.fromJson(e))
        .toList(growable: false);
  }

  Future<Either<Failure, List<Station>>> getStations() async {
    try {
      return value(
        await _fetchStations(
          _stationsUri(APStationsApiRoutes.departurePath),
          "DepartureStations",
        ),
      );
    } catch (_) {
      return error(const BackendFailure());
    }
  }

  /// Station names reachable from [departureName], normalised for comparison.
  ///
  /// Returns `null` when the answer is unknown — the station is unrecognised or
  /// the lookup failed. Callers treat that as "no restriction" so a flaky
  /// network never stops someone from picking a destination.
  Future<Set<String>?> getReachableStationNames(String departureName) async {
    final int? departureCode = _stationCode(departureName);
    if (departureCode == null) return null;

    final Set<String>? cached = _reachableCache[departureCode];
    if (cached != null) return cached;

    try {
      final List<Station> arrivals = await _fetchStations(
        _stationsUri(
          APStationsApiRoutes.arrivalPath,
          {"SearchType": "2", "JPOS_IJPPZ": departureCode.toString()},
        ),
        "ArrivalStations",
      );

      final Set<String> names = arrivals
          .map((Station station) => station.name.trim().toLowerCase())
          .toSet();

      _reachableCache[departureCode] = names;
      return names;
    } catch (_) {
      return null;
    }
  }

  /// Looks up both legs of a [Journey] and pairs them into connections.
  ///
  /// The two timetable requests are issued together: they do not depend on each
  /// other, and each response is several hundred kilobytes, so running them
  /// sequentially would double the wait on mobile data for no reason.
  Future<Either<Failure, List<JourneyOption>>> getJourney(
    String from,
    String transfer,
    String destination,
    DateTime date, {
    int minTransferMinutes = JourneyPlanner.defaultMinTransferMinutes,
  }) async {
    final List<Either<Failure, List<Ride>>> legs = await Future.wait(
      <Future<Either<Failure, List<Ride>>>>[
        getTimetable(from, transfer, date),
        getTimetable(transfer, destination, date),
      ],
    );

    for (final Either<Failure, List<Ride>> leg in legs) {
      if (leg.isError()) return error(leg.error);
    }

    // Arriva lists station pairs it does not actually serve, so an empty leg is
    // an ordinary outcome here, not a fault.
    if (legs[0].value.isEmpty || legs[1].value.isEmpty) {
      return value(const <JourneyOption>[]);
    }

    return value(
      JourneyPlanner.pair(
        legs[0].value,
        legs[1].value,
        minTransferMinutes: minTransferMinutes,
      ),
    );
  }

  /// Stations that could plausibly serve as a change point between [from] and
  /// [destination], best-effort and ordered alphabetically.
  ///
  /// Built by intersecting the two reachability sets, which costs nothing once
  /// they are cached. Membership only means Arriva's data links the stations —
  /// it does **not** promise a direct bus exists, so these are offered as
  /// suggestions and confirmed by actually querying the legs.
  Future<List<String>> suggestTransferStations(
    String from,
    String destination,
  ) async {
    final List<Set<String>?> sets = await Future.wait(
      <Future<Set<String>?>>[
        getReachableStationNames(from),
        getReachableStationNames(destination),
      ],
    );

    final Set<String>? fromReachable = sets[0];
    final Set<String>? destinationReachable = sets[1];
    if (fromReachable == null || destinationReachable == null) return const [];

    final Set<String> shared = fromReachable.intersection(destinationReachable);
    if (shared.isEmpty) return const [];

    final String fromKey = from.trim().toLowerCase();
    final String destinationKey = destination.trim().toLowerCase();

    // Names are matched case-insensitively but shown as the station list spells
    // them, so the suggestions look like every other station in the app.
    final List<String> names = [];
    for (final Station station in _globalBloc.state.stations ?? const []) {
      final String key = station.name.trim().toLowerCase();
      if (key == fromKey || key == destinationKey) continue;
      if (shared.contains(key)) names.add(station.name);
    }

    names.sort(
        (String a, String b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return names;
  }

  /// Reachable-station names for [stationName] **if already cached**.
  ///
  /// Deliberately synchronous. The autocomplete callback runs from the
  /// suggestion list's `initState`, and a result that arrives after that frame
  /// is discarded by the package — which leaves the box empty until the text
  /// changes. Reading only what is already in memory keeps suggestions
  /// available on the very first tap; [warmReachableNames] fills the cache
  /// ahead of time.
  Set<String>? cachedReachableNames(String? stationName) {
    if (stationName == null || stationName.trim().isEmpty) return null;

    final int? code = _stationCode(stationName);
    if (code == null) return null;

    return _reachableCache[code];
  }

  /// Kicks off the reachability lookup for [stationName] without waiting.
  ///
  /// Called as soon as a field holds a recognised station so the next field
  /// down has its filter ready by the time it is opened.
  void warmReachableNames(String? stationName) {
    if (stationName == null || stationName.trim().isEmpty) return;
    if (cachedReachableNames(stationName) != null) return;
    if (_stationCode(stationName) == null) return;

    // Fire and forget: failures already resolve to null inside, and the
    // autocomplete falls open when nothing is cached.
    getReachableStationNames(stationName);
  }

  /// Plausible change points between [from] and [destination], from cache only.
  ///
  /// Returns null when either side is not cached yet, which callers treat as
  /// "no restriction" rather than "no options".
  List<String>? cachedTransferStations(String? from, String? destination) {
    final Set<String>? fromReachable = cachedReachableNames(from);
    final Set<String>? destinationReachable = cachedReachableNames(destination);
    if (fromReachable == null || destinationReachable == null) return null;

    final Set<String> shared = fromReachable.intersection(destinationReachable);
    if (shared.isEmpty) return null;

    final String fromKey = from!.trim().toLowerCase();
    final String destinationKey = destination!.trim().toLowerCase();

    final List<String> names = [];
    for (final Station station in _globalBloc.state.stations ?? const []) {
      final String key = station.name.trim().toLowerCase();
      if (key == fromKey || key == destinationKey) continue;
      if (shared.contains(key)) names.add(station.name);
    }

    return names;
  }
}
