## 0.1.0

First public release.

- Agent runtime: execution loop with a single execution ID per request, typed
  outcomes (`completed`, `cancelled`, `failed`, `budgetExceeded`, `timedOut`,
  `loopDetected`) and a history that stays valid after every rejection.
- Tools: exact-name registry and strict JSON Schema validation that fails
  closed.
- Policy engine: default deny, most restrictive source wins, agent-level
  overrides, conditional policies that can only tighten, per-tool timeouts and
  execution caps.
- Approvals bound to execution ID, tool and arguments hash; single use and
  expiring.
- Prompt-injection defence: tool output is untrusted data and taints the run;
  policies can require approval when tainted.
- Context providers: read-only, policy-checked app state with field
  allow-lists.
- Budgets: model calls, tool calls, repeated calls, tokens, cost, result size
  and wall-clock time. Runtime-generated idempotency keys.
- Providers: OpenAI-compatible, Groq, Google Gemini, Anthropic and a scriptable
  `MockProvider`. Credentials come from callbacks.
- Observability: typed event stream, execution traces, logger and a pluggable
  PII `Redactor`.
