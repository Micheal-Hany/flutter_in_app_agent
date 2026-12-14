import '../openai/openai_compatible_provider.dart';

/// Groq's OpenAI-compatible endpoint.
const String kGroqBaseUrl = 'https://api.groq.com/openai/v1';

/// [OpenAiCompatibleProvider] preconfigured for Groq.
///
/// Groq speaks the Chat Completions format, so this only fixes the base URL
/// and the provider name. Pick a [model] from Groq's tool-use list (for
/// example `llama-3.3-70b-versatile`); the `openai/gpt-oss-*` models do not
/// support parallel tool calls, which the runtime handles by itself.
///
/// Never ship a Groq key in an app: give [credentials] a short-lived token
/// from your own backend, or call a backend that proxies Groq (point
/// `baseUrl` at it).
class GroqProvider extends OpenAiCompatibleProvider {
  GroqProvider({
    required super.model,
    required super.credentials,
    super.client,
    super.baseUrl = kGroqBaseUrl,
    super.name = 'groq',
    super.extraBody,
    super.timeout,
  });
}
