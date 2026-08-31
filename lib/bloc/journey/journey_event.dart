part of 'journey_bloc.dart';

@immutable
abstract class _JourneyEvent {
  const _JourneyEvent();
}

class _InitializeEvent extends _JourneyEvent {
  const _InitializeEvent();
}

class _ChangeDateEvent extends _JourneyEvent {
  final DateTime date;
  const _ChangeDateEvent(this.date);
}

class _FavoriteEvent extends _JourneyEvent {
  const _FavoriteEvent();
}
