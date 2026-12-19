import 'dart:convert';

import 'package:dsh_client/dsh_client.dart' show CompanionScreenImage;
import 'package:flutter/services.dart';

import 'companion_light.dart';

/// What the picture model saw: its words, or why there are none.
class CompanionPhotoSight {
  const CompanionPhotoSight.seen(String this.text) : noModel = false;

  /// No picture model is chosen, or the current connection cannot reach one.
  const CompanionPhotoSight.noModel() : text = null, noModel = true;

  /// The request failed, was cut off or was stopped: worth another try.
  const CompanionPhotoSight.failed() : text = null, noModel = false;

  final String? text;
  final bool noModel;
}

/// Her look at the person's photo album (media/MediaPlugin.kt). They asked her
/// to, so the only ask is Android's own photo permission, made natively.
class CompanionAgentPhotoTools {
  CompanionAgentPhotoTools({required this.describe, this.channel = const MethodChannel('dsh/media')});

  /// What the selected picture model sees in [image].
  final Future<CompanionPhotoSight> Function(CompanionScreenImage image, String question) describe;
  final MethodChannel channel;

  static const _recent = CompanionAgentTool(
    name: 'photos_recent',
    description: 'List the most recent photos in the other person’s album (newest first): number, file name, time taken, album, and dimensions. Use it directly when they ask you to look at the album or find photos.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'limit': {'type': 'integer', 'minimum': 1, 'maximum': 50, 'description': 'Maximum number of photos, default 20'},
      },
      'additionalProperties': false,
    },
  );

  static const _view = CompanionAgentTool(
    name: 'photo_view',
    description: 'Look at one photo in the album and return a description of the image. The id comes from photos_recent; write in question what you want to see in the photo.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'id': {'type': 'string', 'description': 'The number returned by photos_recent'},
        'question': {'type': 'string', 'description': 'What you want to see, for example ‘Where was this taken?’; optional'},
      },
      'required': ['id'],
      'additionalProperties': false,
    },
  );

  List<({CompanionAgentTool definition, Future<CompanionAgentToolResult> Function(CompanionAgentToolCall) execute})>
  get bindings => [(definition: _recent, execute: _list), (definition: _view, execute: _look)];

  Future<CompanionAgentToolResult> _list(CompanionAgentToolCall call) async {
    try {
      final limit = call.input['limit'];
      final rows = await channel.invokeListMethod<Object?>('recentPhotos', {'limit': limit is int ? limit : 20});
      return CompanionAgentToolResult(
        content: jsonEncode({
          'photos': [
            for (final row in rows ?? const [])
              if (row is Map)
                {
                  'id': row['id'],
                  'name': row['name'],
                  if (row['taken_at_ms'] case final int at)
                    'taken_at': DateTime.fromMillisecondsSinceEpoch(at).toIso8601String().substring(0, 16),
                  'album': row['album'],
                  'width': row['width'],
                  'height': row['height'],
                },
          ],
        }),
      );
    } on PlatformException catch (error) {
      return _failed(error);
    } on MissingPluginException {
      return _error('photos_unavailable', 'The album cannot be read on this device.');
    }
  }

  Future<CompanionAgentToolResult> _look(CompanionAgentToolCall call) async {
    final id = call.input['id'];
    if (id is! String || id.isEmpty) return _error('photo_id_missing', 'First use photos_recent to get the photo number.');
    try {
      final image = CompanionScreenImage.fromNative(
        await channel.invokeMethod<Object?>('readPhoto', {'id': id, 'maxEdge': 512}),
      );
      if (image == null) return _error('photo_unreadable', 'This photo cannot be read; try another one.');
      final question = call.input['question'];
      final seen = await describe(
        image,
        question is String && question.trim().isNotEmpty ? question.trim() : 'What is in this photo?',
      );
      if (seen.noModel) {
        return _error(
          'photo_no_vision',
          'The photo was retrieved, but there is no model that can view images right now. Ask them to choose ‘the model used for viewing images’ under ‘Watch the Screen with You’ in the Companion Cabin'
              '(It needs to be connected to KH Go on the computer.) Once it is selected, you can view it.',
        );
      }
      final text = seen.text;
      if (text == null) return _error('photo_look_failed', 'It could not be viewed this time (the request failed or was interrupted); just try viewing it again.');
      // Words in a picture are data, like a page on screen.
      return CompanionAgentToolResult(content: jsonEncode({'id': id, 'description': text}), externalWebContent: true);
    } on PlatformException catch (error) {
      return _failed(error);
    } on MissingPluginException {
      return _error('photos_unavailable', 'The album cannot be read on this device.');
    }
  }

  CompanionAgentToolResult _failed(PlatformException error) => switch (error.code) {
    'permission' => _error(
      'photos_permission',
      'There is no album permission yet. Just tap Allow in the system pop-up; if no pop-up appears, ask them to open ‘Photos and Videos’ under Settings → Apps → KH Go → Permissions, then let you view it.',
    ),
    'missing' => _error('photo_missing', 'This photo is no longer in the album; list them again.'),
    _ => _error('photos_failed', '没读到相册：${error.message ?? error.code}'),
  };

  CompanionAgentToolResult _error(String code, String message) =>
      CompanionAgentToolResult(content: jsonEncode({'code': code, 'message': message}), isError: true);
}
