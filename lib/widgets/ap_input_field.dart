import 'package:flutter/material.dart';
import 'package:flutter_typeahead/flutter_typeahead.dart';

import '../bloc/global/global_bloc.dart';
import '../models/station.dart';
import '../models/station_suggestion.dart';
import '../services/backend_service.dart';
import '../style/theme.dart';
import '../util/journey_planner.dart';
import 'loading_indicator.dart';

final List<Station> predictions = GlobalBloc.instance.state.stations ?? [];

class APInputField extends StatelessWidget {
  final SuggestionsBoxController suggestionsBoxController;
  final FocusNode focusNode;
  final TextEditingController textEditingController;
  final String? labelText;
  final bool isError;

  /// How this field decides which stations are selectable.
  final StationFieldMode mode;

  /// The station suggestions are measured against.
  ///
  /// For [StationFieldMode.reachableFrom] this is whatever you actually board
  /// at — the origin on a direct search, but the *transfer* station on the
  /// second leg of a journey, which is why it is passed in rather than assumed.
  final TextEditingController? originController;

  /// The far end of the trip, needed by [StationFieldMode.transferHub] to
  /// intersect both reachability sets.
  final TextEditingController? destinationController;

  const APInputField({
    Key? key,
    required this.suggestionsBoxController,
    required this.focusNode,
    required this.textEditingController,
    this.labelText,
    this.isError = false,
    this.mode = StationFieldMode.all,
    this.originController,
    this.destinationController,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final MyColors myColors = Theme.of(context).extension<MyColors>()!;
    final Color disabledColor = Theme.of(context).disabledColor;

    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(25.0),
        border: Border.all(color: Theme.of(context).highlightColor),
      ),
      child: Padding(
        padding: const EdgeInsets.only(top: 5.0, bottom: 5.0, left: 15),
        child: TypeAheadFormField<StationSuggestion>(
          loadingBuilder: (context) => const Center(
            child: LoadingIndicator(
              dotRadius: 3.24,
              radius: 8,
            ),
          ),
          suggestionsBoxController: suggestionsBoxController,
          textFieldConfiguration: TextFieldConfiguration(
            style: TextStyle(
              color:
                  isError == true ? Colors.red : Theme.of(context).primaryColor,
            ),
            textAlignVertical: TextAlignVertical.center,
            focusNode: focusNode,
            decoration: InputDecoration(
              border: InputBorder.none,
              labelText: labelText,
              labelStyle: TextStyle(
                color: isError == true ? Colors.red : myColors.labelColor,
              ),
            ),
            controller: textEditingController,
          ),
          suggestionsCallback: (pattern) => getSuggestions(
            pattern,
            mode: mode,
            originName: originController?.text,
            destinationName: destinationController?.text,
          ),
          suggestionsBoxDecoration: SuggestionsBoxDecoration(
            color: Theme.of(context).cardColor,
            offsetX: -10,
            borderRadius: BorderRadius.circular(20),
            clipBehavior: Clip.hardEdge,
          ),
          noItemsFoundBuilder: (BuildContext context) => const Text(
            '\n   Neveljaven vnos!\n',
            style: TextStyle(color: Colors.red),
          ),
          animationDuration: const Duration(seconds: 1),
          getImmediateSuggestions: true,
          transitionBuilder: (context, suggestionsBox, controller) {
            return FadeTransition(
              opacity: CurvedAnimation(
                  parent: controller!.view, curve: Curves.fastOutSlowIn),
              child: suggestionsBox,
            );
          },
          itemBuilder: (context, suggestion) {
            if (suggestion.isReachable) {
              return ListTile(
                selectedTileColor: Theme.of(context).shadowColor,
                title: Text(suggestion.name),
              );
            }

            return ListTile(
              enabled: false,
              title: Text(
                suggestion.name,
                style: TextStyle(color: disabledColor),
              ),
              trailing: Text(
                mode == StationFieldMode.transferHub
                    ? 'ni prestopa'
                    : 'ni povezave',
                style: TextStyle(color: disabledColor, fontSize: 12),
              ),
            );
          },
          onSuggestionSelected: (suggestion) {
            // Unreachable stations stay in the list for context but must not
            // become a search that can only ever come back empty.
            if (!suggestion.isReachable) return;
            textEditingController.text = suggestion.name;
          },
        ),
      ),
    );
  }
}

/// Strips the Slovene diacritics so "Domzale" matches "Domžale".
String _normalize(String value) => value
    .trim()
    .toLowerCase()
    .replaceAll('š', 's')
    .replaceAll('č', 'c')
    .replaceAll('ć', 'c')
    .replaceAll('ž', 'z')
    .replaceAll('đ', 'd');

/// Builds the suggestion list for a field.
///
/// Synchronous by design — see [BackendService.cachedReachableNames]. Anything
/// not yet cached simply means "no restriction", so the list is never empty
/// just because the network is slow.
List<StationSuggestion> getSuggestions(
  String query, {
  StationFieldMode mode = StationFieldMode.all,
  String? originName,
  String? destinationName,
}) {
  final String needle = _normalize(query);

  final List<Station> matches = predictions
      .where((Station s) => _normalize(s.name).contains(needle))
      .toList();

  final Set<String>? selectable =
      _selectableNames(mode, originName, destinationName);

  // In hub mode the viable candidates are ordered by how likely they are to be
  // a real interchange; every other mode stays alphabetical.
  final Map<String, int> hubRank = <String, int>{};
  if (mode == StationFieldMode.transferHub && selectable != null) {
    final List<String> ranked = JourneyPlanner.rankTransferStations(
      predictions
          .map((Station s) => s.name)
          .where((String n) => selectable.contains(n.trim().toLowerCase()))
          .toList(),
    );
    for (int i = 0; i < ranked.length; i++) {
      hubRank[ranked[i].trim().toLowerCase()] = i;
    }
  }

  final List<StationSuggestion> suggestions = matches
      .map((Station s) => StationSuggestion(
            name: s.name,
            isReachable: selectable == null ||
                selectable.contains(s.name.trim().toLowerCase()),
          ))
      .toList();

  suggestions.sort((StationSuggestion a, StationSuggestion b) {
    if (a.isReachable != b.isReachable) return a.isReachable ? -1 : 1;

    if (a.isReachable && hubRank.isNotEmpty) {
      final int aRank = hubRank[a.name.trim().toLowerCase()] ?? hubRank.length;
      final int bRank = hubRank[b.name.trim().toLowerCase()] ?? hubRank.length;
      if (aRank != bRank) return aRank.compareTo(bRank);
    }

    // Mirroring arriva.si's own autocomplete: names starting with the query
    // beat names that merely contain it.
    final bool aStarts = _normalize(a.name).startsWith(needle);
    final bool bStarts = _normalize(b.name).startsWith(needle);
    if (aStarts != bStarts) return aStarts ? -1 : 1;

    return a.name.toLowerCase().compareTo(b.name.toLowerCase());
  });

  return suggestions;
}

/// The set of station names this field may select, or null for "no limit".
Set<String>? _selectableNames(
  StationFieldMode mode,
  String? originName,
  String? destinationName,
) {
  final BackendService backend = BackendService.instance;

  switch (mode) {
    case StationFieldMode.all:
      return null;

    case StationFieldMode.reachableFrom:
      return backend.cachedReachableNames(originName);

    case StationFieldMode.transferHub:
      final List<String>? hubs =
          backend.cachedTransferStations(originName, destinationName);
      if (hubs != null) {
        return hubs.map((String h) => h.trim().toLowerCase()).toSet();
      }

      // Only one end known (or warmed) so far — narrow by whichever it is
      // rather than offering nothing useful.
      return backend.cachedReachableNames(originName) ??
          backend.cachedReachableNames(destinationName);
  }
}
