import 'package:flutter/material.dart';
import 'package:flutter_in_app_agent/flutter_in_app_agent.dart';

import 'app_icons.dart';
import 'demo_provider.dart';

/// Opens the model picker.
Future<void> showModelSheet(BuildContext context, SwitchableProvider provider) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: _ModelSheet(provider: provider),
    ),
  );
}

const _kinds = <String, String>{
  'demo': 'Offline demo',
  'groq': 'Groq',
  'openai': 'OpenAI',
  'gemini': 'Gemini',
  'anthropic': 'Claude',
};

/// Model names Groq lists as supporting tool use. Any Groq model ID works.
const _groqModels = <String>[
  'llama-3.3-70b-versatile',
  'llama-3.1-8b-instant',
  'openai/gpt-oss-120b',
  'openai/gpt-oss-20b',
];

class _ModelSheet extends StatefulWidget {
  const _ModelSheet({required this.provider});

  final SwitchableProvider provider;

  @override
  State<_ModelSheet> createState() => _ModelSheetState();
}

class _ModelSheetState extends State<_ModelSheet> {
  String _kind = 'demo';
  final _baseUrl = TextEditingController();
  final _model = TextEditingController();
  final _key = TextEditingController();

  @override
  void dispose() {
    _baseUrl.dispose();
    _model.dispose();
    _key.dispose();
    super.dispose();
  }

  bool get _canApply =>
      _kind == 'demo' ||
      (_model.text.trim().isNotEmpty && _key.text.trim().isNotEmpty);

  void _apply() {
    if (!_canApply) return;
    if (_kind == 'demo') {
      widget.provider.delegate = DemoShopProvider();
      Navigator.of(context).pop();
      return;
    }
    final key = _key.text.trim();
    final model = _model.text.trim();
    final url = _baseUrl.text.trim();
    Future<String> credentials() async => key;
    widget.provider.delegate = switch (_kind) {
      'groq' => url.isEmpty
          ? GroqProvider(model: model, credentials: credentials)
          : GroqProvider(
              model: model,
              credentials: credentials,
              baseUrl: url,
            ),
      'gemini' => url.isEmpty
          ? GeminiProvider(model: model, credentials: credentials)
          : GeminiProvider(
              model: model,
              credentials: credentials,
              baseUrl: url,
            ),
      'anthropic' => url.isEmpty
          ? AnthropicProvider(model: model, credentials: credentials)
          : AnthropicProvider(
              model: model,
              credentials: credentials,
              baseUrl: url,
            ),
      _ => url.isEmpty
          ? OpenAiCompatibleProvider(model: model, credentials: credentials)
          : OpenAiCompatibleProvider(
              model: model,
              credentials: credentials,
              baseUrl: url,
            ),
    };
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Assistant model', style: theme.textTheme.titleLarge),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final entry in _kinds.entries)
                ChoiceChip(
                  label: Text(entry.value),
                  selected: _kind == entry.key,
                  onSelected: (_) => setState(() => _kind = entry.key),
                ),
            ],
          ),
          const SizedBox(height: 16),
          if (_kind == 'demo')
            const Text(
              'A built-in rule-based model. No key and no network, so every '
              'scenario in the Lab works.',
            )
          else ...[
            if (_kind == 'groq') ...[
              const Text('Tool-capable Groq models:'),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final name in _groqModels)
                    ActionChip(
                      label: Text(name),
                      onPressed: () => setState(() => _model.text = name),
                    ),
                ],
              ),
              const SizedBox(height: 12),
            ],
            TextField(
              controller: _model,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(labelText: 'Model'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _key,
              obscureText: true,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'API key',
                prefixIcon: Icon(AppIcons.lock, size: 18),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _baseUrl,
              decoration: InputDecoration(
                labelText: 'Base URL (optional)',
                hintText: _kind == 'groq' ? kGroqBaseUrl : null,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'The key stays in memory only and is sent straight from this '
              'device. That is fine for trying the package. A shipped app '
              'should call your backend, which holds the key.',
              style: theme.textTheme.bodySmall,
            ),
          ],
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _canApply ? _apply : null,
              child: const Text('Use this model'),
            ),
          ),
        ],
      ),
    );
  }
}
