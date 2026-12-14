# flutter_in_app_agent_ui

Chat interface for [`flutter_in_app_agent`](https://pub.dev/packages/flutter_in_app_agent):
a floating assistant, the conversation, tool activity and an approval card.

The runtime decides what the AI may do; this package shows the user what is
happening and asks for their consent when policy requires it.

![Flutter In-App Agent Demo](https://raw.githubusercontent.com/Micheal-Hany/flutter_in_app_agent/main/flutter_in_app_agent_ui/images/README/1797235947875.png)

## Features

- **`AgentHost`**: a floating button over your app that opens a chat panel.
  Works from `MaterialApp.builder`, so it covers every screen.
- **`AgentChatView`**: the conversation, input box, stop button, tool activity
  rows and approval card. Embed it in your own layout if you prefer.
- **`ApprovalCard`**: shows the tool, the reason and the arguments **exactly as
  they will run**, with Approve and Deny.
- **`ApprovalBroker`**: queues approval requests for the UI. Anything still
  waiting when a run is cancelled or the broker is disposed is declined.
- **`AgentController`**: runs requests, keeps the visible conversation and tool
  activity. Failures show a short message, never internal details.
- **Theming**: `AgentChatStyle` (colors, gradient bubbles), `AgentChatIcons`
  (any icon set) and `AgentChatStrings` (every text, for localization and RTL).

## Installation

```bash
flutter pub add flutter_in_app_agent flutter_in_app_agent_ui
```

Requires Flutter `>=3.22.0`.

## Usage

```dart
final broker = ApprovalBroker();

final agent = FlutterInAppAgent(
  provider: GroqProvider(
    model: 'llama-3.3-70b-versatile',
    credentials: () => backend.fetchShortLivedToken(),
  ),
  tools: [/* your tools and policies */],
  onApprovalRequest: broker.request, // connects approvals to the UI
);

final controller = AgentController(agent: agent, broker: broker);

MaterialApp(
  builder: (context, child) => AgentHost(
    controller: controller,
    broker: broker,
    child: child!,
  ),
  home: const HomePage(),
);
```

Dispose the controller, broker and agent when you are done with them.

### Open the assistant from code

```dart
final host = AgentHostController();

AgentHost(controller: controller, broker: broker, hostController: host, child: child!);

// Anywhere in your app:
host.open();
controller.send('Where is my order?');
```

### Match your app

```dart
AgentHost(
  controller: controller,
  broker: broker,
  buttonIcon: Iconsax.magicpen,                 // any IconData
  icons: const AgentChatIcons(send: Iconsax.send_1),
  style: const AgentChatStyle(
    userBubbleGradient: LinearGradient(colors: [Colors.indigo, Colors.blue]),
    userTextColor: Colors.white,
  ),
  toolLabel: (name) => switch (name) {          // friendly names for tool rows
    'add_to_cart' => 'Adding to cart',
    _ => name,
  },
  strings: const AgentChatStrings(title: 'مساعد', hint: 'اسألني'),
  child: child!,
);
```

### Handling failures

`AgentController` turns each non-successful outcome into a short message
(`defaultResultMessage`). Provide `describeResult` to translate or reword them.
It never shows exception text or other internals.

## Security notes

The approval card shows what the user is approving, but **a tap on Approve is
not authorization**. Your backend must still check that the user is allowed to
perform the action. See the security section in the
[core package README](https://pub.dev/packages/flutter_in_app_agent).

## Example

A complete demo shop with tools, policies, a live log and several model
providers is in the repository's `flutter_in_app_agent_example` folder.

## License

MIT. See [LICENSE](LICENSE).
