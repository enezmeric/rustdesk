import 'package:flutter/services.dart';
import 'package:flutter_hbb/desktop/widgets/windows_cm_window_position.dart';
import 'package:flutter_test/flutter_test.dart';

/// Toggles the side panel twice and expects each resize to be one `setBounds`
/// on the window's monitor: a resize followed by a move is what let the window
/// cross into a monitor with a different scale.
Future<void> expectSidePanelToggle(
  WidgetTester tester, {
  required double scale,
  required List<double> monitor,
  required List<double> workArea,
  required Rect closed,
  required Rect open,
  bool moved = false,
  List<Map<String, Object>> screens = const [],
}) async {
  final messenger = tester.binding.defaultBinaryMessenger;
  const windowChannel = MethodChannel('window_manager');
  const screenChannel = MethodChannel('flutter/windowsize');
  var bounds = closed;
  var setBoundsCalls = 0;
  messenger.setMockMethodCallHandler(
      screenChannel,
      (call) async => call.method == 'getScreenList'
          ? screens
          : {
              'frame': [bounds.left, bounds.top, bounds.width, bounds.height],
              'scaleFactor': scale,
              'screen': {
                'frame': monitor,
                'visibleFrame': workArea,
                'scaleFactor': scale,
              },
            });
  messenger.setMockMethodCallHandler(windowChannel, (call) async {
    if (call.method == 'setBounds') {
      final args = call.arguments;
      final ratio = args['devicePixelRatio'] as double;
      setBoundsCalls++;
      bounds = Rect.fromLTWH(
        args['x'] == null ? bounds.left : args['x'] * ratio,
        args['y'] == null ? bounds.top : args['y'] * ratio,
        args['width'] == null ? bounds.width : args['width'] * ratio,
        args['height'] == null ? bounds.height : args['height'] * ratio,
      );
    }
    return null;
  });
  addTearDown(() {
    messenger.setMockMethodCallHandler(windowChannel, null);
    messenger.setMockMethodCallHandler(screenChannel, null);
  });

  for (var i = 0; i < 2; i++) {
    setBoundsCalls = 0;
    await setWindowsCmWindowBounds(const Size(700, 490), moved: moved);
    expect(setBoundsCalls, 1);
    expect(bounds, open);
    setBoundsCalls = 0;
    await setWindowsCmWindowBounds(const Size(300, 490), moved: moved);
    expect(setBoundsCalls, 1);
    expect(bounds, closed);
  }
}

void main() {
  testWidgets(
      'CM side panel opens in one move at the bottom right of a 100% monitor',
      (tester) async {
    await expectSidePanelToggle(
      tester,
      scale: 1.0,
      monitor: [0.0, 0.0, 1920.0, 1080.0],
      workArea: [0.0, 0.0, 1920.0, 1040.0],
      closed: const Rect.fromLTWH(1620, 550, 300, 490),
      open: const Rect.fromLTWH(1220, 550, 700, 490),
    );
  });

  testWidgets('CM side panel keeps its size on a 150% monitor', (tester) async {
    await expectSidePanelToggle(
      tester,
      scale: 1.5,
      monitor: [1920.0, 0.0, 1920.0, 1080.0],
      workArea: [1920.0, 0.0, 1920.0, 1008.0],
      closed: const Rect.fromLTWH(3390, 273, 450, 735),
      open: const Rect.fromLTWH(2790, 273, 1050, 735),
    );
  });

  testWidgets('a CM window that was moved stays there', (tester) async {
    await expectSidePanelToggle(
      tester,
      scale: 1.0,
      monitor: [0.0, 0.0, 1920.0, 1080.0],
      workArea: [0.0, 0.0, 1920.0, 1040.0],
      closed: const Rect.fromLTWH(900, 100, 300, 490),
      open: const Rect.fromLTWH(500, 100, 700, 490),
      moved: true,
    );
  });

  test('a CM window never leaves the work area', () {
    const area = Rect.fromLTWH(0, 40, 1024, 680);
    // Higher than the screen.
    expect(windowsCmWindowBounds(const Size(300, 900), area),
        const Rect.fromLTWH(724, 40, 300, 680));
    // Moved to the left edge and to the bottom, then wider and higher.
    expect(
        windowsCmWindowBounds(const Size(700, 490), area,
            moved: const Rect.fromLTWH(10, 600, 300, 120)),
        const Rect.fromLTWH(0, 230, 700, 490));
  });

  testWidgets('the CM window comes to the primary monitor', (tester) async {
    final calls = <Map>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    const windowChannel = MethodChannel('window_manager');
    const screenChannel = MethodChannel('flutter/windowsize');
    Map<String, Object> screen(List<double> frame, double scale) =>
        {'frame': frame, 'visibleFrame': frame, 'scaleFactor': scale};
    final second = screen([1920.0, 0.0, 2560.0, 1440.0], 2);
    messenger.setMockMethodCallHandler(
        screenChannel,
        (call) async => call.method == 'getScreenList'
            ? [
                second,
                screen([0.0, 0.0, 1920.0, 1040.0], 1)
              ]
            : {
                'frame': [2000.0, 0.0, 600.0, 980.0],
                'scaleFactor': 2.0,
                'screen': second,
              });
    messenger.setMockMethodCallHandler(windowChannel, (call) async {
      calls.add(call.arguments);
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(windowChannel, null);
      messenger.setMockMethodCallHandler(screenChannel, null);
    });
    await setWindowsCmWindowBounds(const Size(300, 490));
    // First there, then the size, which Windows had changed with the scale.
    expect(calls, hasLength(2));
    expect(calls.first.containsKey('width'), isFalse);
    expect([
      for (final k in ['x', 'y', 'width', 'height']) calls.last[k]
    ], [
      1620,
      550,
      300,
      490
    ]);
  });
}
