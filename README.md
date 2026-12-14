# flutter_in_app_agent

A policy-first AI agent runtime for Flutter apps. The model proposes; your
deterministic code decides what runs.

| Package | Description |
| --- | --- |
| [`flutter_in_app_agent`](flutter_in_app_agent) | The runtime: tools, policies, approvals, budgets, providers, observability. Pure Dart. |
| [`flutter_in_app_agent_ui`](flutter_in_app_agent_ui) | Chat UI: floating assistant, approval card, tool activity. |
| [`flutter_in_app_agent_example`](flutter_in_app_agent_example) | A demo shop that exercises every feature. Not published. |

Start with the [runtime README](flutter_in_app_agent/README.md).

## Working in this repository

The UI and example packages resolve the core from the sibling folder
(`pubspec_overrides.yaml` / `dependency_overrides`), so changes show up without
publishing.

```bash
cd flutter_in_app_agent       && dart pub get && dart analyze && dart test
cd ../flutter_in_app_agent_ui && flutter pub get && flutter analyze && flutter test
cd ../flutter_in_app_agent_example && flutter pub get && flutter test
```

To publish, follow [PUBLISHING.md](PUBLISHING.md).

## License

MIT. See [LICENSE](LICENSE).
