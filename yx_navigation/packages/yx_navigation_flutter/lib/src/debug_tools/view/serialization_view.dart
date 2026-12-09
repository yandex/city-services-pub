import 'dart:math';

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:yx_navigation/yx_navigation.dart';

import '../utils/theme.dart';

typedef SerializerOption = ({
  String label,
  PlatformStateSerialization serializer,
});

class SerializationView extends StatefulWidget {
  final RouteNodeStateManager stateManager;
  final List<SerializerOption> customSerializers;

  const SerializationView({
    required this.stateManager,
    this.customSerializers = const [],
    super.key,
  });

  @override
  State<SerializationView> createState() => _SerializationViewState();
}

class _SerializationViewState extends State<SerializationView> {
  static const _builtInOptions = <SerializerOption>[
    (label: 'Pretty URI', serializer: PrettyUriStateSerialization()),
    (label: 'Encoded URI', serializer: UriStringStateSerialization()),
  ];

  SerializerOption _selected = _builtInOptions.first;

  List<SerializerOption> get _options => [
        ..._builtInOptions,
        ...widget.customSerializers,
      ];

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(8.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 16),
            _platformPicker(),
            Expanded(
              child: StreamBuilder(
                stream: widget.stateManager.stream,
                initialData: widget.stateManager.state,
                builder: (context, snapshot) => Text(
                  _selected.serializer.convert(snapshot.requireData).toString(),
                  style: DebugToolsThemeUtils.monospaceTextStyle,
                ),
              ),
            ),
            Center(
              child: ElevatedButton.icon(
                onPressed: () => Clipboard.setData(
                  ClipboardData(
                    text: _selected.serializer
                        .convert(widget.stateManager.state)
                        .toString(),
                  ),
                ),
                icon: const Icon(
                  Icons.copy_outlined,
                ),
                label: const Text('Copy'),
              ),
            ),
            const SizedBox(height: 16),
          ],
        ),
      );

  Widget _platformPicker() {
    switch ((defaultTargetPlatform, kIsWeb)) {
      case (_, true):
      case (TargetPlatform.windows, _):
      case (TargetPlatform.linux, _):
      case (TargetPlatform.macOS, _):
        return _pointerPicker();
      case (TargetPlatform.android, _):
      case (TargetPlatform.iOS, _):
      case (_, _):
        return _touchPicker();
    }
  }

  Widget _pointerPicker() => FittedBox(
        child: DropdownButton<SerializerOption>(
          value: _selected,
          elevation: 0,
          alignment: Alignment.center,
          focusColor: Colors.transparent,
          underline: const SizedBox.shrink(),
          items: [
            for (final option in _options)
              DropdownMenuItem(
                value: option,
                child: Text(option.label),
              ),
          ],
          onChanged: (option) => setState(
            () => _selected = option ?? _selected,
          ),
        ),
      );

  Widget _touchPicker() => ElevatedButton.icon(
        onPressed: () => _showTouchDialog(),
        icon: const Icon(Icons.settings),
        label: Text(_selected.label),
      );

  void _showTouchDialog() {
    final options = _options;
    showCupertinoModalPopup<void>(
      context: context,
      builder: (context) => Container(
        height: MediaQuery.sizeOf(context).height * 0.3,
        margin: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        color: CupertinoColors.systemBackground.resolveFrom(context),
        child: SafeArea(
          top: false,
          child: CupertinoPicker(
            magnification: 1.22,
            squeeze: 1.2,
            useMagnifier: true,
            itemExtent: 32,
            scrollController: FixedExtentScrollController(
              initialItem: max(
                0,
                options.indexOf(_selected),
              ),
            ),
            onSelectedItemChanged: (index) => setState(
              () => _selected = options[index],
            ),
            children: [
              for (final option in options) Center(child: Text(option.label)),
            ],
          ),
        ),
      ),
    );
  }
}
