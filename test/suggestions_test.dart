import 'package:bus_time_table/bloc/global/global_bloc.dart';
import 'package:bus_time_table/models/station.dart';
import 'package:bus_time_table/models/station_suggestion.dart';
import 'package:bus_time_table/services/backend_service.dart';
import 'package:bus_time_table/services/http_service.dart';
import 'package:bus_time_table/services/local_storage_service.dart';
import 'package:bus_time_table/util/logger.dart';
import 'package:bus_time_table/widgets/ap_input_field.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});

    final LocalStorageService storage =
        LocalStorageService(await SharedPreferences.getInstance());
    final Logger logger = Logger();
    final HttpService http = HttpService();
    final GlobalBloc global =
        GlobalBloc(logger: logger, localStorageService: storage);
    BackendService(httpService: http, globalBloc: global);

    global.updateStations(<Station>[
      Station(name: 'Ljubljana AP', code: 138922),
      Station(name: 'Kranj AP', code: 135850),
      Station(name: 'Domžale', code: 137785),
    ]);
  });

  test('an empty query offers every station', () {
    final List<StationSuggestion> s = getSuggestions('');
    expect(s.map((e) => e.name),
        containsAll(<String>['Ljubljana AP', 'Kranj AP', 'Domžale']));
    expect(s.every((e) => e.isReachable), isTrue);
  });

  test('a typed query filters, ignoring diacritics', () {
    final List<StationSuggestion> s = getSuggestions('domzale');
    expect(s.single.name, 'Domžale');
  });

  test('reachableFrom with a blank origin does not disable anything', () {
    final List<StationSuggestion> s = getSuggestions(
      '',
      mode: StationFieldMode.reachableFrom,
      originName: '   ',
    );
    expect(s, isNotEmpty);
    expect(s.every((e) => e.isReachable), isTrue);
  });

  test('transferHub with both ends blank does not disable anything', () {
    final List<StationSuggestion> s = getSuggestions(
      '',
      mode: StationFieldMode.transferHub,
      originName: null,
      destinationName: null,
    );
    expect(s, isNotEmpty);
    expect(s.every((e) => e.isReachable), isTrue);
  });
}
