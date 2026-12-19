// Duration and size of the splash screen. The timeline for the default animation (the little whale jumping into the icon) is in whale_motion.dart.
//
//   After handoff Default: little whale animation 4.3 s; custom: picture fades in (360 ms), plays once
//   finished playing fade the whole layer out over 300 ms once the UI is usable (AppMotion.std); tap the screen to skip at any time
//
// When the system requests reduced motion, only a static icon is shown; if the UI is usable, switch away directly, no vibration and no sound.

abstract final class LaunchMotion {
  /// The whole layer fading away once the app is usable.
  static const leave = Duration(milliseconds: 300);

  /// A custom launch screen fading in over the system's picture.
  static const customIn = Duration(milliseconds: 360);

  /// The system's launch icon square on AOSP (launch/LaunchGeometry.kt): where a preview
  /// without a measured splash puts it.
  static const iconSize = 160.0;
}
