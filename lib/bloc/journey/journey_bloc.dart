import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:meta/meta.dart';

import '../../models/journey.dart';
import '../../services/backend_service.dart';
import '../../util/either.dart';
import '../../util/failure.dart';
import '../global/global_bloc.dart';

part 'journey_event.dart';
part 'journey_state.dart';

class JourneyBloc extends Bloc<_JourneyEvent, JourneyState> {
  final Journey journey;
  final GlobalBloc _globalBloc;
  final BackendService _backendService;

  JourneyBloc({
    required this.journey,
    required DateTime date,
    required GlobalBloc globalBloc,
    required BackendService backendService,
  })  : _globalBloc = globalBloc,
        _backendService = backendService,
        super(JourneyState.initial(date: date)) {
    on<_InitializeEvent>(_initialize);
    on<_ChangeDateEvent>(_changeDate);
    on<_FavoriteEvent>(_favorite);

    add(const _InitializeEvent());
  }

  /// PUBLIC API
  void changeDate(DateTime date) => add(_ChangeDateEvent(date));
  void favorite() => add(const _FavoriteEvent());

  /// HANDLERS
  FutureOr<void> _initialize(
    _InitializeEvent event,
    Emitter<JourneyState> emit,
  ) async {
    emit(state.copyWith(
      isLoading: true,
      isFavorite: _globalBloc.isFavoriteJourney(journey),
    ));

    await _load(state.date, emit);
  }

  FutureOr<void> _changeDate(
    _ChangeDateEvent event,
    Emitter<JourneyState> emit,
  ) async {
    emit(state.copyWith(isLoading: true, date: event.date));
    await _load(event.date, emit);
  }

  Future<void> _load(DateTime date, Emitter<JourneyState> emit) async {
    final Either<Failure, List<JourneyOption>> failureOrOptions =
        await _backendService.getJourney(
      journey.from,
      journey.transfer,
      journey.destination,
      date,
    );

    if (failureOrOptions.isError()) {
      emit(state.copyWith(
        isLoading: false,
        initialized: true,
        failure: failureOrOptions.error,
      ));
      return;
    }

    emit(state.copyWith(
      isLoading: false,
      initialized: true,
      options: failureOrOptions.value,
      // An empty result is a normal answer here, not an error: Arriva lists
      // station pairs it runs no direct bus between.
      failure: failureOrOptions.value.isEmpty ? const NoRidesFailure() : null,
    ));
  }

  FutureOr<void> _favorite(
    _FavoriteEvent event,
    Emitter<JourneyState> emit,
  ) async {
    final bool nowFavorite = !state.isFavorite;
    emit(state.copyWith(isFavorite: nowFavorite));

    if (nowFavorite) {
      await _globalBloc.addFavoriteJourney(journey);
    } else {
      await _globalBloc.removeFavoriteJourney(journey);
    }
  }
}
