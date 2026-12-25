# Contributing

Thanks for your interest in Zapbird.

## Pull requests: not yet

For now we are **not accepting pull requests**. Zapbird is young, and parts of it are built
with tools that live outside this repository, so we cannot yet review and test outside
changes the way they deserve. We would rather say so plainly than leave your work waiting.

What helps most right now:

- **Bug reports.** Open an issue with the steps to reproduce, what you expected, and the
  output of `zapbird doctor`. The runner version on your phone and your computer (macOS or
  Windows) help a lot.
- **Ideas and requests.** Open an issue and tell us what you are trying to do, not only
  what you want changed. See also the [roadmap](https://zapbird.dev/roadmap/).
- **Questions.** Ask on [Discord](https://discord.gg/pBFZePC9q). The
  [docs](https://zapbird.dev/docs/) answer most things.
- **Security problems.** Please do not open an issue. See [SECURITY.md](SECURITY.md).

If you send a small fix anyway, we may apply it ourselves and credit you in the commit.
That is not a promise, and a pull request you open may be closed without review. We will
open contributions when we can handle them well, and we will say so here and on the
website.

## Building and testing

This part is for reading the code, or for when pull requests open. The repository is a Dart
workspace. From the root:

```bash
flutter pub get
dart analyze
dart test packages/zapbird_protocol packages/zapbird_server packages/zapbird_cli
(cd apps/runner && flutter test)
python3 tooling/check_dependencies.py
python3 tooling/generate_runner_packages.py --check
```

Use the Flutter version the runner is built for (3.41.7, Dart 3.11).

Changing the runner's Dart code, or the packages it bundles, changes the runner build id.
Phones with an older runner then need a matching SDK. How SDKs are built is in
`docs/sdk-build.md`. The runner app itself cannot be built from this repository alone, so
its official builds are made by the project.

## When pull requests open

- One change per pull request, with a test where there is something to test.
- Sign off your commits (`git commit -s`). That says you wrote the change, or have the
  right to give it, under the Apache License 2.0 (the Developer Certificate of Origin).
- Keep the style of the code around yours. No new dependency without a reason in the
  description; `tooling/check_dependencies.py` guards the boundaries.

Please follow the [community guidelines](https://zapbird.dev/community-guidelines/) in
issues and on Discord.
