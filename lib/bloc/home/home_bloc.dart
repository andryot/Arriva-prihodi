import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:flutter/material.dart';
import 'package:flutter_typeahead/flutter_typeahead.dart';

import '../../models/journey.dart';
import '../../models/ride.dart';
import '../../router/routes.dart';
import '../../screens/journey.dart';
import '../../screens/timetable.dart';
import '../../services/backend_service.dart';
import '../../util/parser.dart';
import '../global/global_bloc.dart';

part 'home_event.dart';
part 'home_state.dart';

class HomeBloc extends Bloc<_HomeEvent, HomeState> {
  final GlobalBloc _globalBloc;

  final TextEditingController _dateController = TextEditingController();
  final TextEditingController _fromController = TextEditingController();
  final TextEditingController _destinationController = TextEditingController();
  final TextEditingController _transferController = TextEditingController();

  late final StreamSubscription _favoritesSubscription;

  final SuggestionsBoxController _fromSuggestionsBoxController =
      SuggestionsBoxController();

  final SuggestionsBoxController _destinationSuggestionsBoxController =
      SuggestionsBoxController();

  final SuggestionsBoxController _transferSuggestionsBoxController =
      SuggestionsBoxController();

  final FocusNode _fromFocusNode = FocusNode();
  final FocusNode _destinationFocusNode = FocusNode();
  final FocusNode _transferFocusNode = FocusNode();

  get dateController => _dateController;
  get fromController => _fromController;
  get destinationController => _destinationController;
  get transferController => _transferController;

  get fromSuggestionsBoxController => _fromSuggestionsBoxController;
  get destinationSuggestionsBoxController =>
      _destinationSuggestionsBoxController;
  get transferSuggestionsBoxController => _transferSuggestionsBoxController;

  get fromFocusNode => _fromFocusNode;
  get destinationFocusNode => _destinationFocusNode;
  get transferFocusNode => _transferFocusNode;

  HomeBloc({required GlobalBloc globalBloc})
      : _globalBloc = globalBloc,
        super(HomeState.initial(
            globalBloc.state.favorites, globalBloc.state.favoriteJourneys)) {
    _dateController.text = APParser.dateToString(state.selectedDate);

    _favoritesSubscription = _globalBloc.globalFavoritesStream.listen(
      (_) => add(const _UpdateFavorites()),
    );
    if (_globalBloc.state.isSaveLastSearch) {
      if (_globalBloc.state.lastFrom != null) {
        _fromController.text = _globalBloc.state.lastFrom!;
      }
      if (_globalBloc.state.lastTo != null) {
        _destinationController.text = _globalBloc.state.lastTo!;
      }
    }
    on<_DateChangedEvent>(_dateChanged);
    on<_SwapEvent>(_swap);
    on<_SearchEvent>(_search);
    on<_UpdateFavorites>(_updateFavorites);
    on<_RemoveFavoriteEvent>(_removeFavorite);
    on<_ReorderFavoritesEvent>(_reorderFavorites);
    on<_FromChangedEvent>(_fromChanged);
    on<_DestinationChangedEvent>(_destinationChanged);
    on<_SetTransferModeEvent>(_setTransferMode);
    on<_TransferChangedEvent>(_transferChanged);
    on<_SearchJourneyEvent>(_searchJourney);

    _fromController.addListener(() => add(const _FromChangedEvent()));
    _destinationController
        .addListener(() => add(const _DestinationChangedEvent()));
    _transferController.addListener(() => add(const _TransferChangedEvent()));
  }

  @override
  Future<void> close() async {
    await _favoritesSubscription.cancel();
    return super.close();
  }

  /// Starts the reachability lookup for whatever recognised stations are
  /// currently typed, so the next field's filter is ready before it is opened.
  ///
  /// The autocomplete itself only ever reads the cache, so this is what makes
  /// the filtering work at all — but nothing depends on it having finished.
  void _warmReachability() {
    final BackendService backend = BackendService.instance;
    backend
        .warmReachableNames(_globalBloc.validateStation(_fromController.text));
    backend.warmReachableNames(
        _globalBloc.validateStation(_transferController.text));
    backend.warmReachableNames(
        _globalBloc.validateStation(_destinationController.text));
  }

  // HANDLERS
  FutureOr<void> _dateChanged(
    _DateChangedEvent event,
    Emitter<HomeState> emit,
  ) async {
    emit(
      state.copyWith(
        selectedDate: event.date,
      ),
    );
    _dateController.text = APParser.dateToString(state.selectedDate);
  }

  FutureOr<void> _swap(
    _SwapEvent event,
    Emitter<HomeState> emit,
  ) {
    final String from = _fromController.text;
    final String destination = _destinationController.text;

    _fromController.text = destination;
    _destinationController.text = from;

    if (from == "" && destination == "") return null;

    // The error flags have to travel with the text they belong to. Assigning
    // to a controller only notifies its listeners when the value actually
    // changes, so clearing them there is not reliable (swapping two identical
    // names notifies nothing) and would leave a stale error that silently
    // blocks the next search.
    emit(state.copyWith(
      turns: state.turns + 0.5,
      isFromError: state.isDestinationError,
      isDestinationError: state.isFromError,
    ));
  }

  FutureOr<void> _search(
    _SearchEvent event,
    Emitter<HomeState> emit,
  ) {
    final String? from = _globalBloc.validateStation(_fromController.text);
    final String? destination =
        _globalBloc.validateStation(_destinationController.text);

    if (from != null) _fromController.text = from;
    if (destination != null) _destinationController.text = destination;

    // Both flags are always rewritten from this attempt's validation. Deriving
    // them from the current input rather than only ever setting them to true
    // keeps a previously failed search from blocking a now-valid one.
    emit(state.copyWith(
      isFromError: from == null,
      isDestinationError: destination == null,
    ));

    if (from == null || destination == null) return null;

    _globalBloc.setLastSearch(from, destination);
    Navigator.pushNamed(
      event.context,
      APRoute.timetable,
      arguments: TimetableScreenArgs(
        from: from,
        destination: destination,
        date: state.selectedDate,
      ),
    );
  }

  FutureOr<void> _setTransferMode(
    _SetTransferModeEvent event,
    Emitter<HomeState> emit,
  ) {
    // Errors belong to the previous mode's inputs; carrying them across would
    // block a search the user has not made yet.
    _warmReachability();
    emit(state.copyWith(
      isTransferMode: event.isTransferMode,
      isFromError: false,
      isTransferError: false,
      isDestinationError: false,
    ));
  }

  FutureOr<void> _transferChanged(
    _TransferChangedEvent event,
    Emitter<HomeState> emit,
  ) {
    _warmReachability();
    if (state.isTransferError) emit(state.copyWith(isTransferError: false));
  }

  FutureOr<void> _searchJourney(
    _SearchJourneyEvent event,
    Emitter<HomeState> emit,
  ) {
    final String? from = _globalBloc.validateStation(_fromController.text);
    final String? transfer =
        _globalBloc.validateStation(_transferController.text);
    final String? destination =
        _globalBloc.validateStation(_destinationController.text);

    if (from != null) _fromController.text = from;
    if (transfer != null) _transferController.text = transfer;
    if (destination != null) _destinationController.text = destination;

    // A transfer that repeats either endpoint is not a change of bus, it is a
    // direct ride — reject it here rather than issue two pointless requests.
    final bool transferIsRedundant =
        transfer != null && (transfer == from || transfer == destination);

    emit(state.copyWith(
      isFromError: from == null,
      isTransferError: transfer == null || transferIsRedundant,
      isDestinationError: destination == null,
    ));

    if (from == null ||
        transfer == null ||
        destination == null ||
        transferIsRedundant) {
      return null;
    }

    _globalBloc.setLastSearch(from, destination);
    Navigator.pushNamed(
      event.context,
      APRoute.journey,
      arguments: JourneyScreenArgs(
        journey: Journey(
          from: from,
          transfer: transfer,
          destination: destination,
        ),
        date: state.selectedDate,
      ),
    );
  }

  // Public API
  void dateSelected(DateTime selectedDate) =>
      add(_DateChangedEvent(selectedDate));

  void swap() => add(const _SwapEvent());

  void search(context) => add(_SearchEvent(context));
  void searchJourney(context) => add(_SearchJourneyEvent(context));
  void removeFavoriteJourney(Journey journey) =>
      _globalBloc.removeFavoriteJourney(journey);
  void setTransferMode(bool isTransferMode) =>
      add(_SetTransferModeEvent(isTransferMode));

  void removeFavorite(Ride ride) => add(_RemoveFavoriteEvent(ride));
  void reorderFavoriteRides(int oldIndex, int newIndex) =>
      add(_ReorderFavoritesEvent(oldIndex, newIndex));

  FutureOr<void> _updateFavorites(
      _UpdateFavorites event, Emitter<HomeState> emit) {
    emit(state.copyWith(
      favoriteRides: _globalBloc.state.favorites,
      favoriteJourneys: _globalBloc.state.favoriteJourneys,
    ));
  }

  FutureOr<void> _removeFavorite(
      _RemoveFavoriteEvent event, Emitter<HomeState> emit) {
    _globalBloc.removeFavorite(event.ride);
  }

  FutureOr<void> _reorderFavorites(
      _ReorderFavoritesEvent event, Emitter<HomeState> emit) {
    _globalBloc.reorderFavorites(event.oldIndex, event.newIndex);
  }

  FutureOr<void> _fromChanged(
      _FromChangedEvent event, Emitter<HomeState> emit) {
    _warmReachability();
    if (state.isFromError) emit(state.copyWith(isFromError: false));
  }

  FutureOr<void> _destinationChanged(
      _DestinationChangedEvent event, Emitter<HomeState> emit) {
    _warmReachability();
    if (state.isDestinationError) {
      emit(state.copyWith(isDestinationError: false));
    }
  }
}
