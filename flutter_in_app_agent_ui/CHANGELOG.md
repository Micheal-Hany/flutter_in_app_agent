## 0.1.0

First public release.

- `AgentHost`: floating assistant button and chat panel, openable from code
  with `AgentHostController`.
- `AgentChatView`: conversation, input, stop button, tool activity and approval
  card.
- `AgentController` and `ApprovalBroker` connect the runtime to the UI.
  Failures show a short message and never internal details.
- Theming with `AgentChatStyle`, `AgentChatIcons` and `AgentChatStrings` for
  colors, any icon set and localization.
