// Gets the pictures of the vitrin and keeps them in memory. Errors only go to
// the log: whoever draws takes the fallback while there is no picture.

import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' show Size;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'site_client.dart';
import 'user_agent.dart';
import 'vitrin_model.dart';
import 'widgets/still_image.dart';

const Duration kVitrinImageTimeout = Duration(seconds: 10);

class VitrinImages extends ChangeNotifier {
  /// [isEnabled] is asked before every request, as for the feed.
  VitrinImages({
    required this.isEnabled,
    http.Client Function()? newClient,
    AdaSiteClient? site,
  }) : _site = site ??
            AdaSiteClient(
                isEnabled: isEnabled, newClient: newClient ?? http.Client.new);

  final bool Function() isEnabled;
  final AdaSiteClient _site;

  final _images = <String, AdaStillImage>{};
  final _sizes = <String, Size>{};
  final _failed = <String>{};
  final _running = <String>{};
  var _wanted = const <String>{};
  bool _disposed = false;

  /// The picture at [path], null while there is none.
  AdaStillImage? operator [](String? path) => _images[path];

  /// Its size in its own pixels.
  Size? sizeOf(String? path) => _sizes[path];

  /// Whether the last try brought nothing that can be drawn. False while the
  /// first one is on its way.
  bool hasFailed(String? path) => _failed.contains(path);

  /// From now on only [paths] are kept, and the missing ones are asked for. The
  /// name of a picture stands for its content, so none is asked for twice.
  Future<void> want(Set<String> paths) async {
    if (_disposed) return;
    _wanted = paths;
    _images.removeWhere((path, _) => !paths.contains(path));
    _sizes.removeWhere((path, _) => !paths.contains(path));
    _failed.removeWhere((path) => !paths.contains(path));
    await Future.wait([
      for (final path in paths)
        if (!_images.containsKey(path) && _running.add(path)) _load(path)
    ]);
  }

  Future<void> _load(String path) async {
    try {
      if (!isEnabled()) return;
      final bytes = await _get(path);
      final image = bytes == null ? null : AdaStillImage.large(bytes);
      final size = await image?.measure();
      // Things may have changed in the meantime.
      if (_disposed || !isEnabled() || !_wanted.contains(path)) return;
      if (size == null) {
        if (_failed.add(path)) notifyListeners();
        return;
      }
      _images[path] = image!;
      _sizes[path] = size;
      _failed.remove(path);
      notifyListeners();
    } finally {
      _running.remove(path);
    }
  }

  Future<Uint8List?> _get(String path) async {
    final answer = await _site.send(
      'GET',
      Uri.parse('$kVitrinImageOrigin$path'),
      headers: adaRequestHeaders(),
      maxBytes: kVitrinImageMaxBytes,
      timeout: kVitrinImageTimeout,
    );
    final body = answer?.status == 200 ? answer!.body : null;
    return body == null || adaImageType(body) == null ? null : body;
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
