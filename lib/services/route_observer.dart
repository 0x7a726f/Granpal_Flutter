import 'package:material_ui/material_ui.dart';

/// App-wide observer notifying voice-enabled pages (E3, E4) when another
/// [PageRoute] (such as E2 Fall Check) pushes on top of them or pops away.
///
/// Scoped to [PageRoute] rather than [ModalRoute] so in-screen dialogs
/// (SOS confirmation, typed phrase, voice reply choices) do not trigger false
/// page-covered transitions.
final RouteObserver<PageRoute<void>> granPalRouteObserver =
    RouteObserver<PageRoute<void>>();
