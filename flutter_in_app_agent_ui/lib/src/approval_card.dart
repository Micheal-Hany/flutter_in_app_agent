import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_in_app_agent/flutter_in_app_agent.dart';

/// Asks the user to approve one tool call.
///
/// It shows the tool name and the arguments exactly as they will run, because
/// that is what the approval is bound to.
class ApprovalCard extends StatelessWidget {
  const ApprovalCard({
    super.key,
    required this.request,
    required this.onApprove,
    required this.onDeny,
    this.title = 'Approve this action?',
    this.approveLabel = 'Approve',
    this.denyLabel = 'Deny',
  });

  final ApprovalRequest request;
  final VoidCallback onApprove;
  final VoidCallback onDeny;
  final String title;
  final String approveLabel;
  final String denyLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.all(12),
      color: theme.colorScheme.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(title, style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            Text(request.toolName, style: theme.textTheme.bodyMedium),
            if (request.reason.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(request.reason, style: theme.textTheme.bodySmall),
            ],
            if (request.arguments.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                const JsonEncoder.withIndent('  ').convert(request.arguments),
                key: const Key('approval_arguments'),
                style: theme.textTheme.bodySmall
                    ?.copyWith(fontFamily: 'monospace'),
              ),
            ],
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  key: const Key('approval_deny'),
                  onPressed: onDeny,
                  child: Text(denyLabel),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  key: const Key('approval_approve'),
                  onPressed: onApprove,
                  child: Text(approveLabel),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
