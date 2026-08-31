import 'dart:async';

import '../../models/journey.dart';
import '../../models/ride.dart';
import '../../models/station.dart';
import '../../services/local_storage_service.dart';
import '../../util/logger.dart';

part 'global_state.dart';

class GlobalBloc {
  static GlobalBloc? _instance;
  static GlobalBloc get instance => _instance!;

  Stream<void> get globalFavoritesStream => _globalFavorites.stream;

  final Logger _logger;
  final LocalStorageService _localStorageService;

  final StreamController<void> _globalFavorites;

  GlobalState _state;
  GlobalState get state => _state;

  GlobalBloc._({
    required Logger logger,
    required LocalStorageService localStorageService,
  })  : _logger = logger,
        _localStorageService = localStorageService,
        _globalFavorites = StreamController<void>.broadcast(),
        _state = const GlobalState.initial();

  factory GlobalBloc({
    required Logger logger,
    required LocalStorageService localStorageService,
  }) {
    if (_instance != null) {
      throw StateError('GlobalBloc already created!');
    }

    _instance =
        GlobalBloc._(logger: logger, localStorageService: localStorageService);
    return _instance!;
  }

  void reset() {
    _state = const GlobalState.initial();
    _logger.info('GlobalBloc.reset', 'state reset');
  }

  void updateStations(List<Station>? stations) {
    if (stations == null) return;
    _state = _state.copyWith(stations: stations);
  }

  void getFavorites() async {
    final List<Ride>? favorites = _localStorageService.getFavorites();
    if (favorites == null) return;

    _state = _state.copyWith(favorites: favorites);
    _logger.info('GlobalBloc.getFavorites', 'favorites retrieved');
  }

  Future<bool> saveFavorites() async {
    final bool? result =
        await _localStorageService.saveFavorites(_state.favorites);
    if (result == null) return false;
    _logger.info('GlobalBloc.saveFavorites', 'favorites saved');
    return result;
  }

  Future<void> removeFavorite(Ride? rideToRemove) async {
    if (rideToRemove == null) return;
    if (_state.favorites == null) return;

    for (Ride ride in _state.favorites!) {
      if (ride == rideToRemove) {
        _state.favorites!.remove(ride);
        break;
      }
    }
    _state = _state.copyWith(favorites: _state.favorites);
    _globalFavorites.add(null);
    await saveFavorites();
  }

  Future<void> addFavorite(Ride? rideToAdd) async {
    if (rideToAdd == null) return;

    if (_state.favorites == null) {
      _state = _state.copyWith(favorites: [rideToAdd]);
      await saveFavorites();
      _globalFavorites.add(null);
      return;
    }

    if (_state.favorites!.contains(rideToAdd)) {
      return;
    }
    _state.favorites!.add(rideToAdd);
    _state = _state.copyWith(favorites: _state.favorites);
    _globalFavorites.add(null);
    await saveFavorites();
  }

  bool isFavorite(Ride ride) {
    return _state.favorites != null && _state.favorites!.contains(ride);
  }

  void switchTheme() {
    _state = _state.copyWith(isDarkMode: !_state.isDarkMode);
  }

  void setIsDarkMode(bool isDarkMode) {
    _state = _state.copyWith(isDarkMode: isDarkMode);
  }

  void setSaveLastSearch(bool? isSaveLastSearch) {
    if (isSaveLastSearch == null) return;
    _state = _state.copyWith(isSaveLastSearch: isSaveLastSearch);
    _localStorageService.setSaveLastSearch(isSaveLastSearch);
  }

  void reorderFavorites(int oldIndex, int newIndex) {
    if (_state.favorites == null) return;
    if (oldIndex < newIndex) {
      newIndex -= 1;
    }
    final Ride ride = _state.favorites!.removeAt(oldIndex);
    _state.favorites!.insert(newIndex, ride);

    _state = _state.copyWith(favorites: _state.favorites);
    _globalFavorites.add(null);
    saveFavorites();
  }

  void setAutomaticScroll(bool? automaticScroll) {
    if (automaticScroll == null) return;
    _state = _state.copyWith(automaticScroll: automaticScroll);
    _localStorageService.setAutomaticScroll(automaticScroll);
  }

  String? validateStation(String? station) {
    if (station == null) return null;
    for (Station stationn in _state.stations ?? []) {
      if (stationn.name.toLowerCase() == station.toLowerCase()) {
        return stationn.name;
      }
    }
    return null;
  }

  void getOldFavorites() async {
    final List<Ride>? favorites = await _localStorageService.getOldFavorites();
    if (favorites == null) return;

    _localStorageService.saveFavorites(favorites);
    _state = _state.copyWith(favorites: favorites);
    _logger.info('GlobalBloc.getOldFavorites', 'old favorites retrieved');
  }

  void setLastSearch(String? from, String? to) {
    _state = _state.copyWith(lastFrom: from, lastTo: to);
    if (from != null) _localStorageService.setLastFrom(from);
    if (to != null) _localStorageService.setLastTo(to);
  }

  void loadLastSearch() async {
    final Map<String, String?> lastStations =
        await _localStorageService.getLastSearch();

    _state = _state.copyWith(
      lastFrom: lastStations['from'],
      lastTo: lastStations['to'],
    );
  }

  // JOURNEY FAVOURITES
  //
  // Kept separate from [favorites] rather than folded into it: a journey has a
  // transfer station and no single ride identity, and mixing the two would mean
  // rewriting the stored format that existing users already have on disk.

  void getFavoriteJourneys() {
    final List<Journey>? journeys = _localStorageService.getFavoriteJourneys();
    if (journeys == null) return;

    _state = _state.copyWith(favoriteJourneys: journeys);
    _logger.info('GlobalBloc.getFavoriteJourneys', 'journeys retrieved');
  }

  Future<bool> saveFavoriteJourneys() async {
    final bool? result = await _localStorageService
        .saveFavoriteJourneys(_state.favoriteJourneys);
    if (result == null) return false;
    _logger.info('GlobalBloc.saveFavoriteJourneys', 'journeys saved');
    return result;
  }

  bool isFavoriteJourney(Journey journey) =>
      _state.favoriteJourneys?.contains(journey) ?? false;

  Future<void> addFavoriteJourney(Journey? journey) async {
    if (journey == null) return;

    final List<Journey> journeys = List<Journey>.from(
      _state.favoriteJourneys ?? const <Journey>[],
    );
    if (journeys.contains(journey)) return;

    journeys.add(journey);
    _state = _state.copyWith(favoriteJourneys: journeys);
    _globalFavorites.add(null);
    await saveFavoriteJourneys();
  }

  Future<void> removeFavoriteJourney(Journey? journey) async {
    if (journey == null || _state.favoriteJourneys == null) return;

    final List<Journey> journeys = List<Journey>.from(_state.favoriteJourneys!)
      ..remove(journey);

    _state = _state.copyWith(favoriteJourneys: journeys);
    _globalFavorites.add(null);
    await saveFavoriteJourneys();
  }

  void reorderFavoriteJourneys(int oldIndex, int newIndex) {
    if (_state.favoriteJourneys == null) return;
    if (oldIndex < newIndex) newIndex -= 1;

    final List<Journey> journeys = List<Journey>.from(_state.favoriteJourneys!);
    journeys.insert(newIndex, journeys.removeAt(oldIndex));

    _state = _state.copyWith(favoriteJourneys: journeys);
    _globalFavorites.add(null);
    saveFavoriteJourneys();
  }
}
