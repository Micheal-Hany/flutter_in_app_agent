# Publishing checklist

Publish **the core first, then the UI**. The UI depends on the core, so the
core must be on pub.dev before the UI can be published. The example app is
never published.

Placeholders to confirm before the first publish:

- [ ] `repository` and `issue_tracker` in both `pubspec.yaml` files point at the
      real GitHub repository (currently `github.com/Micheal-Hany/flutter_in_app_agent`).
- [ ] The package name `flutter_in_app_agent` (and `_ui`) is free on pub.dev.
      `dart pub publish --dry-run` does not check this; searching pub.dev does.
- [ ] The copyright holder in both `LICENSE` files is correct.

## 1. Verify everything

```bash
cd flutter_in_app_agent
dart pub get
dart format .
dart analyze
dart test

cd ../flutter_in_app_agent_ui
flutter pub get
dart format .
flutter analyze
flutter test

cd ../flutter_in_app_agent_example
flutter pub get
flutter test
```

All of it must be clean. Also try the real providers once with your own keys
(Groq, Gemini, Claude): the adapters are tested against recorded formats, not
live APIs.

## 2. Publish the core

```bash
cd flutter_in_app_agent
dart pub publish --dry-run     # must end with "Package has 0 warnings."
dart pub publish
```

A browser window asks you to sign in with Google. Published versions cannot be
deleted, only retracted, so get the dry run clean first. Wait until the package
page shows version 0.1.0 (a minute or two).

## 3. Publish the UI

`pubspec_overrides.yaml` makes the UI use the sibling core during development.
Remove it so the UI is checked against the published core:

```bash
cd ../flutter_in_app_agent_ui
rm pubspec_overrides.yaml        # Windows: del pubspec_overrides.yaml
flutter pub get                  # now resolves flutter_in_app_agent from pub.dev
flutter analyze && flutter test
flutter pub publish --dry-run
flutter pub publish
```

`git checkout pubspec_overrides.yaml` (or recreate it) to go back to local
development. `.pubignore` already keeps it out of the published archive.

## 4. Tag the release

```bash
git tag flutter_in_app_agent-v0.1.0
git tag flutter_in_app_agent_ui-v0.1.0
git push --tags
```

## Releasing a new version

1. Change `version:` in the package's `pubspec.yaml`.
2. Add a section to its `CHANGELOG.md`.
3. If the UI needs a newer core, raise the core constraint in the UI
   `pubspec.yaml` (for example `^0.2.0`).
4. Repeat steps 1 to 3 above. While the version is `0.x`, a minor bump may
   include breaking changes; say so in the changelog.

## Optional

- Create a verified publisher on pub.dev and transfer both packages to it.
- Enable automated publishing from GitHub Actions
  (<https://dart.dev/go/automated-publishing>) so tags publish releases.
