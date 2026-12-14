# flutter_in_app_agent_example

A demo shop with an in-app assistant. It runs offline on a built-in model, so
no API key is needed, and it exercises every feature of the runtime.

```bash
flutter create . --platforms=android,ios,web
flutter pub get
flutter run
```

Open the flask icon for the Lab: scenarios, a live log and execution traces.
Use the model button to switch to Groq, OpenAI, Gemini or Claude with your own
key (held in memory only; a shipped app should call your backend instead).

Not published to pub.dev.
