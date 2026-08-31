part of 'home_bloc.dart';

@immutable
class HomeState {
  final bool? initialized;
  final DateTime selectedDate;
  final List<Ride>? favoriteRides;
  final List<Journey>? favoriteJourneys;
  final bool isFromError;
  final bool isTransferError;
  final bool isTransferMode;
  final bool isDestinationError;
  final double turns;
  const HomeState({
    required this.initialized,
    required this.selectedDate,
    required this.favoriteRides,
    required this.favoriteJourneys,
    required this.isFromError,
    required this.isTransferError,
    required this.isTransferMode,
    required this.isDestinationError,
    required this.turns,
  });

  HomeState.initial(this.favoriteRides, this.favoriteJourneys)
      : initialized = null,
        selectedDate = DateTime.now(),
        isFromError = false,
        isTransferError = false,
        isTransferMode = false,
        isDestinationError = false,
        turns = 0.0;

  HomeState copyWith({
    bool? initialized,
    DateTime? selectedDate,
    List<Ride>? favoriteRides,
    List<Journey>? favoriteJourneys,
    bool? isFromError,
    bool? isTransferError,
    bool? isTransferMode,
    bool? isDestinationError,
    double? turns,
  }) {
    return HomeState(
      initialized: initialized ?? this.initialized,
      selectedDate: selectedDate ?? this.selectedDate,
      favoriteRides: favoriteRides ?? this.favoriteRides,
      favoriteJourneys: favoriteJourneys ?? this.favoriteJourneys,
      isFromError: isFromError ?? this.isFromError,
      isTransferError: isTransferError ?? this.isTransferError,
      isTransferMode: isTransferMode ?? this.isTransferMode,
      isDestinationError: isDestinationError ?? this.isDestinationError,
      turns: turns ?? this.turns,
    );
  }
}
