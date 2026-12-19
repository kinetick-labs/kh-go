// Portions derived from Libraries.dev Gooey (https://github.com/Jakubantalik/Libraries.dev), MIT, Copyright (c) 2026 Jakub Antalik. See THIRD_PARTY_NOTICES.md.

/// Liquid merge (port of Libraries.dev Gooey): `Liquid` group + `LiquidItem` piece,
/// morph merges and splits, move stretches with a trail, bend curves while dragging.
library;

export 'liquid.dart';
export 'liquid_engine.dart' show BendTuning, LiquidEffect, LiquidMoveOptions, MoveTuning;
export 'liquid_presets.dart';
export 'liquid_style.dart';
export 'liquid_transition.dart' show LiquidSpring, LiquidTimed, LiquidTiming, LiquidTransition;
