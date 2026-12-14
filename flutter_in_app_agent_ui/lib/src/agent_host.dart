import 'package:flutter/material.dart';

import 'agent_chat_view.dart';
import 'agent_controller.dart';
import 'approval_broker.dart';

/// Lets the app open or close an [AgentHost] panel from code, for example
/// from a "Ask the assistant" button elsewhere on screen.
class AgentHostController extends ChangeNotifier {
  bool _isOpen = false;

  bool get isOpen => _isOpen;

  void open() => _set(true);

  void close() => _set(false);

  void _set(bool open) {
    if (_isOpen == open) return;
    _isOpen = open;
    notifyListeners();
  }
}

/// Shows a floating assistant button over [child]; tapping it opens the chat
/// panel.
///
/// Place it where it covers the screens you want the assistant on, for
/// example in `MaterialApp.builder`:
///
/// ```dart
/// MaterialApp(
///   builder: (context, child) =>
///       AgentHost(controller: controller, broker: broker, child: child!),
/// )
/// ```
class AgentHost extends StatefulWidget {
  const AgentHost({
    super.key,
    required this.controller,
    required this.child,
    this.broker,
    this.strings = const AgentChatStrings(),
    this.toolLabel,
    this.hostController,
    this.initiallyOpen = false,
    this.buttonIcon = Icons.auto_awesome,
    this.icons = const AgentChatIcons(),
    this.style = const AgentChatStyle(),
  });

  final AgentController controller;
  final Widget child;
  final ApprovalBroker? broker;
  final AgentChatStrings strings;
  final String Function(String toolName)? toolLabel;
  final AgentHostController? hostController;
  final bool initiallyOpen;
  final IconData buttonIcon;
  final AgentChatIcons icons;
  final AgentChatStyle style;

  @override
  State<AgentHost> createState() => _AgentHostState();
}

class _AgentHostState extends State<AgentHost> {
  late bool _open = widget.hostController?.isOpen ?? widget.initiallyOpen;

  @override
  void initState() {
    super.initState();
    widget.hostController?.addListener(_syncFromController);
  }

  @override
  void didUpdateWidget(AgentHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.hostController != widget.hostController) {
      oldWidget.hostController?.removeListener(_syncFromController);
      widget.hostController?.addListener(_syncFromController);
    }
  }

  @override
  void dispose() {
    widget.hostController?.removeListener(_syncFromController);
    super.dispose();
  }

  void _syncFromController() {
    final open = widget.hostController!.isOpen;
    if (open != _open) setState(() => _open = open);
  }

  void _setOpen(bool open) {
    final controller = widget.hostController;
    if (controller != null) {
      controller._set(open); // notifies; _syncFromController updates _open
    } else {
      setState(() => _open = open);
    }
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final panelHeight = media.size.height * 0.7;
    return Stack(
      children: [
        Positioned.fill(child: widget.child),
        if (!_open)
          PositionedDirectional(
            end: 16,
            bottom: 16 + media.padding.bottom,
            child: FloatingActionButton(
              key: const Key('agent_open'),
              heroTag: null,
              onPressed: () => _setOpen(true),
              child: Icon(
                widget.buttonIcon,
                semanticLabel: widget.strings.title,
              ),
            ),
          ),
        if (_open)
          PositionedDirectional(
            start: 0,
            end: 0,
            bottom: media.viewInsets.bottom,
            child: Align(
              alignment: Alignment.bottomCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: SizedBox(
                  height: panelHeight,
                  child: Material(
                    key: const Key('agent_panel'),
                    elevation: 12,
                    color: widget.style.panelColor,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(16),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: _PanelNavigator(
                      child: AgentChatView(
                        controller: widget.controller,
                        broker: widget.broker,
                        strings: widget.strings,
                        toolLabel: widget.toolLabel,
                        onClose: () => _setOpen(false),
                        icons: widget.icons,
                        style: widget.style,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Gives its child a small Navigator of its own, and with it an `Overlay`.
/// Text fields need an Overlay for selection handles and menus, and
/// `MaterialApp.builder` sits above the app's Navigator, which normally
/// provides it.
class _PanelNavigator extends StatelessWidget {
  const _PanelNavigator({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    // The panel has a single page, so it needs no hero animations. Opting out
    // also stops it from sharing the app Navigator's HeroController, which
    // Flutter forbids.
    return HeroControllerScope.none(
      child: Navigator(
        onGenerateRoute: (settings) => PageRouteBuilder<void>(
          settings: settings,
          pageBuilder: (context, animation, secondaryAnimation) => child,
        ),
      ),
    );
  }
}
