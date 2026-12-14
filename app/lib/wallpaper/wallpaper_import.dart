// Importing a custom wallpaper: it's the same path as the launch screen (lib/launch/launch_import.dart: system picker → by bytes
// stream-copy up to the limit into a private directory → inspect the file header to identify the type → decode once to confirm it can be read and extract edge colors), converted to the wallpaper budget:
// Images within 15 MB, videos within 30 MB, placed in `<support>/wallpaper/`. Animated images (GIF, animated WebP / PNG) are recorded as animated:
// Baking takes only the first frame; playback is decoded frame by frame by wallpaper_frames.dart. Video (accepted only on platforms that can play video: HarmonyOS does not)
// Read width/height and whether there is audio natively, store the first frame as the poster; for playback see wallpaper_video.dart.

import 'dart:async';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../launch/custom_launch.dart' show CustomLaunch, LaunchMediaKind;
import '../launch/launch_import.dart';
import '../plugins/native/native_file_platform.dart';
import 'custom_wallpaper.dart';

export '../launch/launch_import.dart' show LaunchImportProblem;

/// Picks a photo or a clip and keeps a copy as the wallpaper.
class WallpaperImport {
  WallpaperImport({
    NativeFilePlatform? platform,
    ClipProber? probeClip,
    Future<Directory> Function()? directory,
    DateTime Function()? now,
    bool? videos,
  }) : directory = directory ?? wallpaperDirectory,
       _launch = LaunchImport(
         platform: platform,
         probeClip: probeClip,
         directory: directory ?? wallpaperDirectory,
         now: now,
         maxBytes: (videos ?? videosHere) ? CustomWallpaper.maxVideoBytes : CustomWallpaper.maxBytes,
         pictureLimit: CustomWallpaper.maxBytes,
         videos: videos ?? videosHere,
         action: 'wallpaper',
       );

  /// Clips are taken where the platform plays them (`dsh/launch_clip`): not on HarmonyOS.
  static bool get videosHere => Platform.operatingSystem != 'ohos';

  final Future<Directory> Function() directory;
  final LaunchImport _launch;

  /// Clips are taken (a picture up to 15 MB, a clip up to 30).
  bool get videos => _launch.videos;

  /// `<app support>/wallpaper`: the app's own storage, not backed up, not visible to other apps.
  static Future<Directory> wallpaperDirectory() async {
    final base = await getApplicationSupportDirectory();
    return Directory('${base.path}/wallpaper').create(recursive: true);
  }

  /// The system picker (photos, and clips where they play), then [keep].
  Future<(CustomWallpaper?, LaunchImportProblem?)> pick({CustomWallpaper? previous}) async {
    final (launch, problem) = await _launch.pick();
    return _adopt(launch, problem, previous);
  }

  /// Copies [bytes] into the wallpaper folder and checks them; [previous]'s look comes along, its
  /// framing doesn't (its file stays until the new one is saved).
  Future<(CustomWallpaper?, LaunchImportProblem?)> keep(Stream<List<int>> bytes, {CustomWallpaper? previous}) async {
    final (launch, problem) = await _launch.keep(bytes);
    return _adopt(launch, problem, previous);
  }

  /// The launch import's result (a still or an animation, read and checked) as the wallpaper.
  Future<(CustomWallpaper?, LaunchImportProblem?)> _adopt(
    CustomLaunch? launch,
    LaunchImportProblem? problem,
    CustomWallpaper? previous,
  ) async {
    if (launch == null) return (null, problem ?? LaunchImportProblem.unreadable);
    final animated = launch.kind == LaunchMediaKind.animation;
    final poster = launch.kind == LaunchMediaKind.video ? launch.poster : null;
    final wallpaper =
        previous?.replacedBy(
          path: launch.path,
          width: launch.width,
          height: launch.height,
          edge: launch.edge,
          animated: animated,
          poster: poster,
          audio: launch.audio,
        ) ??
        CustomWallpaper(
          path: launch.path,
          width: launch.width,
          height: launch.height,
          edge: launch.edge,
          animated: animated,
          poster: poster,
          audio: launch.audio,
        );
    return (wallpaper, null);
  }

  /// Deletes a wallpaper file; nothing if it's already gone.
  static Future<void> removeFile(String path) async {
    try {
      final f = File(path);
      if (f.existsSync()) await f.delete();
    } catch (_) {}
  }

  /// Deletes [wallpaper]'s files (a clip and its poster), but none [kept] still uses.
  static Future<void> removeFiles(CustomWallpaper wallpaper, {CustomWallpaper? kept}) async {
    for (final path in wallpaper.files) {
      if (kept?.files.contains(path) ?? false) continue;
      await removeFile(path);
    }
  }
}
