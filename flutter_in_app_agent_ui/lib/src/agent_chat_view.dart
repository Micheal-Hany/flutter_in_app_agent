import 'package:flutter/material.dart';

import 'agent_controller.dart';
import 'approval_broker.dart';
import 'approval_card.dart';

/// Texts used by the chat UI. Replace them to localize.
class AgentChatStrings {
  const AgentChatStrings({
    this.title = 'Assistant',
    this.hint = 'Ask me anything',
    this.empty = 'How can I help?',
    this.send = 'Send',
    this.stop = 'Stop',
    this.working = 'Working...',
    this.clear = 'Clear chat',
    this.close = 'Close',
    this.approvalTitle = 'Approve this action?',
    this.approve = 'Approve',
    this.deny = 'Deny',
  });

  final String title;
  final String hint;
  final String empty;
  final String send;
  final String stop;
  final String working;
  final String clear;
  final String close;
  final String approvalTitle;
  final String approve;
  final String deny;
}

/// Icons used by the chat UI. Defaults are Material icons; pass your own set
/// (an icon pack such as Iconsax, say) to match your app.
class AgentChatIcons {
  const AgentChatIcons({
    this.send = Icons.send,
    this.stop = Icons.stop_circle_outlined,
    this.clear = Icons.delete_outline,
    this.close = Icons.close,
    this.toolRunning = Icons.more_horiz,
    this.toolSucceeded = Icons.check_circle_outline,
    this.toolFailed = Icons.error_outline,
    this.toolRejected = Icons.block,
  });

  final IconData send;
  final IconData stop;
  final IconData clear;
  final IconData close;
  final IconData toolRunning;
  final IconData toolSucceeded;
  final IconData toolFailed;
  final IconData toolRejected;
}

/// Colors and shape of the chat. Anything left null follows the app theme.
class AgentChatStyle {
  const AgentChatStyle({
    this.userBubbleGradient,
    this.userBubbleColor,
    this.userTextColor,
    this.assistantBubbleColor,
    this.bubbleRadius = 16,
    this.panelColor,
  });

  /// Wins over [userBubbleColor] when set.
  final Gradient? userBubbleGradient;
  final Color? userBubbleColor;
  final Color? userTextColor;
  final Color? assistantBubbleColor;
  final double bubbleRadius;
  final Color? panelColor;
}

/// The conversation, input box and approval card.
///
/// Needs a `Material` ancestor (any `Scaffold` or `Card` provides one).
class AgentChatView extends StatefulWidget {
  const AgentChatView({
    super.key,
    required this.controller,
    this.broker,
    this.strings = const AgentChatStrings(),
    this.toolLabel,
    this.onClose,
    this.icons = const AgentChatIcons(),
    this.style = const AgentChatStyle(),
  });

  final AgentController controller;

  /// Pass the same broker given to the agent's `onApprovalRequest`.
  final ApprovalBroker? broker;

  final AgentChatStrings strings;

  /// Turns a tool name such as `add_to_cart` into text for the user.
  final String Function(String toolName)? toolLabel;

  /// Shows a close button in the header when set.
  final VoidCallback? onClose;

  final AgentChatIcons icons;
  final AgentChatStyle style;

  @override
  State<AgentChatView> createState() => _AgentChatViewState();
}

class _AgentChatViewState extends State<AgentChatView> {
  final TextEditingController _input = TextEditingController();

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _submit() {
    final text = _input.text;
    if (text.trim().isEmpty || widget.controller.isRunning) return;
    _input.clear();
    widget.controller.send(text);
  }

  @override
  Widget build(BuildContext context) {
    final strings = widget.strings;
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[
        widget.controller,
        if (widget.broker != null) widget.broker!,
      ]),
      builder: (context, _) {
        final controller = widget.controller;
        final pending = widget.broker?.pending;
        final entries = controller.entries;
        return Column(
          children: [
            _Header(
              title: strings.title,
              clearLabel: strings.clear,
              closeLabel: strings.close,
              onClear: controller.isRunning ? null : controller.clear,
              onClose: widget.onClose,
              icons: widget.icons,
            ),
            const Divider(height: 1),
            Expanded(
              child: entries.isEmpty
                  ? Center(child: Text(strings.empty))
                  : ListView.builder(
                      reverse: true,
                      padding: const EdgeInsets.all(12),
                      itemCount: entries.length,
                      itemBuilder: (context, index) {
                        final entry = entries[entries.length - 1 - index];
                        return _EntryView(
                          entry: entry,
                          toolLabel: widget.toolLabel,
                          icons: widget.icons,
                          style: widget.style,
                        );
                      },
                    ),
            ),
            if (pending != null)
              ApprovalCard(
                request: pending,
                title: strings.approvalTitle,
                approveLabel: strings.approve,
                denyLabel: strings.deny,
                onApprove: () => widget.broker!.resolve(approved: true),
                onDeny: () => widget.broker!.resolve(approved: false),
              ),
            if (controller.isRunning && pending == null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    strings.working,
                    key: const Key('agent_working'),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('agent_input'),
                      controller: _input,
                      enabled: !controller.isRunning,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _submit(),
                      decoration: InputDecoration(
                        hintText: strings.hint,
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (controller.isRunning)
                    IconButton(
                      key: const Key('agent_stop'),
                      onPressed: controller.cancel,
                      icon: Icon(widget.icons.stop, semanticLabel: strings.stop),
                      color: Theme.of(context).colorScheme.error,
                    )
                  else
                    IconButton(
                      key: const Key('agent_send'),
                      onPressed: _submit,
                      icon: Icon(widget.icons.send, semanticLabel: strings.send),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.title,
    required this.clearLabel,
    required this.closeLabel,
    required this.onClear,
    required this.onClose,
    required this.icons,
  });

  final AgentChatIcons icons;
  final String title;
  final String clearLabel;
  final String closeLabel;
  final VoidCallback? onClear;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 16, end: 4),
      child: SizedBox(
        height: 48,
        child: Row(
          children: [
            Expanded(
              child: Text(title, style: Theme.of(context).textTheme.titleMedium),
            ),
            IconButton(
              key: const Key('agent_clear'),
              onPressed: onClear,
              icon: Icon(icons.clear, semanticLabel: clearLabel),
            ),
            if (onClose != null)
              IconButton(
                key: const Key('agent_close'),
                onPressed: onClose,
                icon: Icon(icons.close, semanticLabel: closeLabel),
              ),
          ],
        ),
      ),
    );
  }
}

class _EntryView extends StatelessWidget {
  const _EntryView({
    required this.entry,
    required this.toolLabel,
    required this.icons,
    required this.style,
  });

  final AgentChatIcons icons;
  final AgentChatStyle style;
  final ChatEntry entry;
  final String Function(String toolName)? toolLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    switch (entry) {
      case UserEntry(:final text):
        return _Bubble(
          text: text,
          alignment: AlignmentDirectional.centerEnd,
          color: style.userBubbleColor ?? theme.colorScheme.primaryContainer,
          gradient: style.userBubbleGradient,
          textColor: style.userTextColor,
          radius: style.bubbleRadius,
        );
      case AssistantEntry(:final text, :final isError):
        return _Bubble(
          text: text,
          alignment: AlignmentDirectional.centerStart,
          color: isError
              ? theme.colorScheme.errorContainer
              : style.assistantBubbleColor ??
                  theme.colorScheme.surfaceContainerHighest,
          radius: style.bubbleRadius,
        );
      case ToolEntry(:final toolName, :final status):
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(_icon(status), size: 14),
                const SizedBox(width: 6),
                Text(
                  toolLabel?.call(toolName) ?? toolName,
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
        );
    }
  }

  IconData _icon(ToolActivityStatus status) => switch (status) {
        ToolActivityStatus.running => icons.toolRunning,
        ToolActivityStatus.succeeded => icons.toolSucceeded,
        ToolActivityStatus.failed => icons.toolFailed,
        ToolActivityStatus.rejected => icons.toolRejected,
      };
}

class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.text,
    required this.alignment,
    required this.color,
    required this.radius,
    this.gradient,
    this.textColor,
  });

  final String text;
  final AlignmentGeometry alignment;
  final Color color;
  final Gradient? gradient;
  final Color? textColor;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Align(
        alignment: alignment,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width * 0.8,
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: gradient == null ? color : null,
              gradient: gradient,
              borderRadius: BorderRadius.circular(radius),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: SelectableText(
                text,
                style: textColor == null ? null : TextStyle(color: textColor),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
