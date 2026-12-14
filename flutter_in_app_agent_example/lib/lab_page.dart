import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_in_app_agent_ui/flutter_in_app_agent_ui.dart';

import 'app_icons.dart';
import 'demo_provider.dart';
import 'diagnostics.dart';

/// Scenarios to run, the live event log and the per-request traces.
class LabPage extends StatelessWidget {
  const LabPage({
    super.key,
    required this.controller,
    required this.host,
    required this.diagnostics,
  });

  final AgentController controller;
  final AgentHostController host;
  final ShopDiagnostics diagnostics;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Lab'),
          bottom: const TabBar(
            tabs: [Tab(text: 'Scenarios'), Tab(text: 'Log'), Tab(text: 'Traces')],
          ),
        ),
        body: TabBarView(
          children: [
            _Scenarios(controller: controller, host: host),
            _LogTab(diagnostics: diagnostics),
            _TracesTab(diagnostics: diagnostics),
          ],
        ),
      ),
    );
  }
}

class _Scenarios extends StatelessWidget {
  const _Scenarios({required this.controller, required this.host});

  final AgentController controller;
  final AgentHostController host;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => ListView(
        children: [
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'Each button sends a prompt to the assistant. These need the '
              'offline demo model (settings, top right); a live model will '
              'answer its own way.',
            ),
          ),
          for (final entry in demoScenarios.entries)
            ListTile(
              title: Text(entry.key),
              subtitle: Text(entry.value),
              trailing: Icon(AppIcons.play),
              enabled: !controller.isRunning,
              onTap: () {
                host.open();
                controller.send(entry.key);
              },
            ),
        ],
      ),
    );
  }
}

class _LogTab extends StatelessWidget {
  const _LogTab({required this.diagnostics});

  final ShopDiagnostics diagnostics;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: diagnostics,
      builder: (context, _) {
        final lines = diagnostics.lines;
        return Column(
          children: [
            Row(
              children: [
                TextButton.icon(
                  onPressed: lines.isEmpty
                      ? null
                      : () => Clipboard.setData(
                            ClipboardData(text: lines.join('\n')),
                          ),
                  icon: Icon(AppIcons.copy, size: 18),
                  label: const Text('Copy log'),
                ),
                TextButton.icon(
                  onPressed: diagnostics.clear,
                  icon: Icon(AppIcons.clear, size: 18),
                  label: const Text('Clear'),
                ),
              ],
            ),
            Expanded(
              child: lines.isEmpty
                  ? const Center(child: Text('Nothing logged yet.'))
                  : ListView.builder(
                      reverse: true,
                      padding: const EdgeInsets.all(8),
                      itemCount: lines.length,
                      itemBuilder: (context, index) => SelectableText(
                        lines[lines.length - 1 - index],
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 11,
                        ),
                      ),
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _TracesTab extends StatelessWidget {
  const _TracesTab({required this.diagnostics});

  final ShopDiagnostics diagnostics;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: diagnostics,
      builder: (context, _) {
        final traces = diagnostics.recorder.traces.reversed.toList();
        return Column(
          children: [
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: traces.isEmpty
                    ? null
                    : () => Clipboard.setData(
                          ClipboardData(text: diagnostics.tracesAsJson()),
                        ),
                icon: Icon(AppIcons.copy, size: 18),
                label: const Text('Copy traces as JSON'),
              ),
            ),
            Expanded(
              child: traces.isEmpty
                  ? const Center(child: Text('No requests yet.'))
                  : ListView(
                      children: [
                        for (final trace in traces)
                          ExpansionTile(
                            key: ValueKey(trace.executionId),
                            initiallyExpanded: trace == traces.first,
                            title: Text(
                              '${trace.outcome?.name ?? 'running'} · '
                              '${trace.iterations} model calls · '
                              '${trace.toolCalls} tool calls',
                            ),
                            subtitle: Text(trace.executionId),
                            childrenPadding: const EdgeInsets.all(12),
                            expandedAlignment: Alignment.centerLeft,
                            children: [
                              SelectableText(
                                trace.render(),
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 11,
                                ),
                              ),
                            ],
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
