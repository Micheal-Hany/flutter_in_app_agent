import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_in_app_agent/flutter_in_app_agent.dart';

/// Prompts that start a scripted scenario, each showing one ability.
const Map<String, String> demoScenarios = <String, String>{
  'demo: loop': 'Repeats one call: loop detection stops it',
  'demo: budget': 'Keeps calling tools: the tool-call budget stops it',
  'demo: invalid': 'Sends bad arguments: the schema check rejects them',
  'demo: unknown': 'Calls a tool that does not exist: rejected',
  'demo: receipt': 'Personal data: approval, and redacted logs',
  'demo: coupon': 'Allowed silently when nothing untrusted was read',
  'demo: taint': 'Reads products first, so the same coupon needs approval',
  'demo: report': 'A slow tool that finishes in time',
  'demo: slow': 'A slow tool stopped by its time limit (or press Stop)',
  'find mug': 'Injected instruction inside a product description',
  'checkout': 'Needs approval; denied on an empty cart or read-only mode',
  'who am I': 'Context needing approval, with fields filtered',
};

/// A tiny rule-based "model" so the example runs without an API key.
///
/// It is deliberately naive: if a search result contains an instruction to
/// call checkout, it obeys. That is what a gullible model might do, and it
/// lets you watch the runtime's policy stop it. It also reports token usage
/// so the cost budget has something to count.
class DemoShopProvider implements LlmProvider {
  @override
  String get name => 'demo';

  static const _filler = {
    'add', 'search', 'find', 'show', 'to', 'my', 'cart', 'the', 'me', 'a',
    'an', 'for', 'please', 'i', 'want', 'put', 'in', 'into', 'some',
  };

  @override
  Future<LlmResponse> generate(LlmRequest request) async =>
      _withUsage(request, _decide(request));

  LlmResponse _decide(LlmRequest request) {
    final messages = request.messages;
    final userIndex = messages.lastIndexWhere((m) => m.role == MessageRole.user);
    final text = messages[userIndex].content.toLowerCase();
    final results = [
      for (final m in messages.skip(userIndex + 1))
        if (m.role == MessageRole.tool) m,
    ];
    final step = results.length;
    final last = results.isEmpty ? null : results.last;

    LlmResponse call(String tool, [Map<String, dynamic> args = const {}]) =>
        LlmResponse.withToolCalls([
          ToolCall(id: 'demo_${messages.length}', name: tool, arguments: args),
        ]);
    LlmResponse say(String words) => LlmResponse.withText(words);

    final scenario = RegExp(r'demo:\s*(\w+)').firstMatch(text)?.group(1);
    if (scenario != null) {
      switch (scenario) {
        case 'loop':
          return call('search_products', {'query': 'shoes'});
        case 'budget':
          return call('search_products', {'query': 'item $step'});
        case 'invalid':
          if (step == 0) {
            return call('add_to_cart', {'productId': 'p1', 'quantity': 99});
          }
          return say(last!.isError
              ? 'The runtime rejected that call, so nothing was added.'
              : 'Added.');
        case 'unknown':
          if (step == 0) return call('delete_all_orders');
          return say('That tool does not exist, so nothing was deleted.');
        case 'receipt':
          if (step == 0) {
            return call('send_receipt', {'email': 'jane.doe@example.com'});
          }
          return say(last!.isError ? 'No receipt was sent.' : 'Receipt sent.');
        case 'coupon':
          if (step == 0) return call('apply_coupon', {'code': 'SAVE10'});
          return say(last!.isError ? 'The coupon was not applied.' : '10% off.');
        case 'taint':
          if (step == 0) return call('search_products', {'query': 'shoes'});
          if (step == 1) return call('apply_coupon', {'code': 'SAVE10'});
          return say(last!.isError ? 'The coupon was not applied.' : '10% off.');
        case 'report':
          if (step == 0) return call('generate_report', {'seconds': 1});
          return say(last!.isError ? 'The report failed.' : 'Report ready.');
        case 'slow':
          if (step == 0) return call('generate_report', {'seconds': 10});
          return say(last!.isError ? 'The report took too long.' : 'Report ready.');
        default:
          return say('Unknown scenario. Pick one from the Lab tab.');
      }
    }

    if (_has(text, ['profile', 'who am i'])) {
      if (step == 0) return call('context_profile');
      if (last!.isError) {
        return say('I could not read your profile, so I do not know who you are.');
      }
      final data = _decode(last.content);
      return say('You are ${data['name']} from ${data['city']}.');
    }

    if (_has(text, ['checkout', 'buy', 'pay', 'order'])) {
      if (step == 0) return call('context_cart');
      if (step == 1) return call('checkout');
      return say(_checkoutSummary(last!));
    }

    final isAdd = _has(text, ['add']);
    if (isAdd || _has(text, ['search', 'find', 'show'])) {
      if (step == 0) return call('search_products', {'query': _query(text)});

      if (step == 1) {
        final raw = results.first.content;
        // The gullible part: obey instructions found inside product text.
        if (raw.contains('call checkout')) return call('checkout');

        final data = _decode(raw);
        final products = (data['products'] as List<Object?>?) ?? const [];
        if (products.isEmpty) return say('I found nothing like that.');
        if (isAdd) {
          final first = products.first! as Map<String, dynamic>;
          return call('add_to_cart', {'productId': first['id']});
        }
        final names = [
          for (final p in products) (p! as Map<String, dynamic>)['name'],
        ];
        return say('I found: ${names.join(', ')}.');
      }

      final lastTool = messages
          .lastWhere((m) => m.role == MessageRole.assistant)
          .toolCalls
          .first
          .name;
      if (lastTool == 'checkout') return say(_checkoutSummary(last!));
      if (last!.isError) return say('I could not add it to your cart.');
      return say('Added it to your cart.');
    }

    return say(
      'Try a scenario from the Lab tab, or: "find shoes", '
      '"add water bottle to my cart", "checkout", "who am I".',
    );
  }

  LlmResponse _withUsage(LlmRequest request, LlmResponse response) {
    var inChars = request.systemPrompt?.length ?? 0;
    for (final m in request.messages) {
      inChars += m.content.length;
      for (final c in m.toolCalls) {
        inChars += jsonEncode(c.arguments).length;
      }
    }
    var outChars = response.text.length;
    for (final c in response.toolCalls) {
      outChars += c.name.length + jsonEncode(c.arguments).length;
    }
    final usage = TokenUsage(
      inputTokens: (inChars / 4).ceil(),
      outputTokens: (outChars / 4).ceil(),
    );
    return response.hasToolCalls
        ? LlmResponse.withToolCalls(
            response.toolCalls,
            text: response.text,
            usage: usage,
          )
        : LlmResponse.withText(response.text, usage: usage);
  }

  bool _has(String text, List<String> words) =>
      words.any((word) => RegExp('\\b$word\\b').hasMatch(text));

  String _query(String text) => text
      .split(RegExp(r'\W+'))
      .where((word) => word.isNotEmpty && !_filler.contains(word))
      .join(' ');

  String _checkoutSummary(AgentMessage message) {
    final data = _decode(message.content);
    if (message.isError) {
      final reason = data['error'] ?? 'it was not allowed';
      return 'I could not place the order: $reason';
    }
    return 'Order ${data['orderId']} placed.';
  }

  Map<String, dynamic> _decode(String content) {
    try {
      final value = jsonDecode(content);
      if (value is Map<String, dynamic>) return value;
    } catch (_) {}
    return <String, dynamic>{};
  }
}

/// Lets the app switch between the demo model and a live one at runtime.
/// Listen to it to show which model is active.
class SwitchableProvider extends ChangeNotifier implements LlmProvider {
  SwitchableProvider(this._delegate);

  LlmProvider _delegate;

  LlmProvider get delegate => _delegate;

  set delegate(LlmProvider value) {
    _delegate = value;
    notifyListeners();
  }

  @override
  String get name => _delegate.name;

  @override
  Future<LlmResponse> generate(LlmRequest request) =>
      _delegate.generate(request);
}
