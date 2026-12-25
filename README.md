<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="brand/zapbird-icon-light.svg">
    <img src="brand/zapbird-icon.svg" alt="Zapbird" width="96">
  </picture>
</p>

<h1 align="center">Zapbird</h1>

<p align="center">
  <a href="LICENSE"><img alt="License" src="https://img.shields.io/badge/license-Apache%202.0-blue?style=flat-square"></a>
  <a href="https://zapbird.dev/docs/"><img alt="Docs" src="https://img.shields.io/badge/docs-zapbird.dev-2dd4a7?style=flat-square"></a>
  <a href="https://discord.gg/pBFZePC9q"><img alt="Discord" src="https://img.shields.io/badge/chat-Discord-5865F2?style=flat-square&logo=discord&logoColor=white"></a>
</p>

<p align="center">
  <a href="https://zapbird.dev/docs/quick-start/">Quick start</a>
  &nbsp;•&nbsp;
  <a href="https://zapbird.dev/docs/">Read the documentation</a>
  &nbsp;•&nbsp;
  <a href="https://zapbird.dev/blog/">Blog</a>
  &nbsp;•&nbsp;
  <a href="https://zapbird.dev/roadmap/">Roadmap</a>
</p>

<p align="center">
  Follow us on
  <a href="https://x.com/zapbird_dev">X</a> ·
  <a href="https://discord.gg/pBFZePC9q">Discord</a>
</p>

---

## Introduction

Zapbird lets you run a Flutter app on a real phone while you write it, without a native
build every time you change something.

You put the Zapbird runner on your phone once. After that, you run `zapbird start` in
your project, scan the QR code, and every save shows up on the phone in a moment, with
your app's state kept where it was.

This repository holds the `zapbird` command, the server that runs on your computer, the
protocol the phone and the computer use to talk, and the source of the runner app. The
website, with the documentation, is at [zapbird.dev](https://zapbird.dev).

Please read the [community guidelines](https://zapbird.dev/community-guidelines/) before
opening issues or pull requests. Thank you for helping keep Zapbird friendly.

## Table of contents

- [Documentation](#documentation)
- [Installing](#installing)
- [Project layout](#project-layout)
- [Contributing](#contributing)
- [FAQ](#faq)
- [Security](#security)
- [License](#license)

## Documentation

Everything on how to use Zapbird is on the website, so it stays in one place:

- [Quick start](https://zapbird.dev/docs/quick-start/)
- [Install on Mac and Windows](https://zapbird.dev/docs/guides/install/)
- [Set up your computer](https://zapbird.dev/docs/guides/setup/)
- [The runner app](https://zapbird.dev/docs/guides/runner-app/)
- [Pairing your phone](https://zapbird.dev/docs/guides/pairing/)
- [Working with your project](https://zapbird.dev/docs/guides/projects/)
- [Development and hot patching](https://zapbird.dev/docs/guides/development/)
- [How it works](https://zapbird.dev/docs/guides/how-it-works/)
- [Troubleshooting](https://zapbird.dev/docs/guides/troubleshooting/)
- [Compatibility](https://zapbird.dev/compatibility/) and [the changelog](https://zapbird.dev/changelog/)

## Installing

On Mac and Linux (Linux supports Android phones, with a full reload on each save for now):

```sh
curl -fsSL https://get.zapbird.dev/cli/install.sh | sh
```

On Windows, in PowerShell:

```powershell
irm https://get.zapbird.dev/cli/install.ps1 | iex
```

Then, inside your Flutter project:

```sh
zapbird doctor
zapbird start
```

The [quick start](https://zapbird.dev/docs/quick-start/) goes through the rest.

## Project layout

- [`packages/zapbird_cli`](packages/zapbird_cli): the `zapbird` command.
- [`packages/zapbird_server`](packages/zapbird_server): the server on your computer. It compiles your project, checks each change, serves it and pairs the phone.
- [`packages/zapbird_protocol`](packages/zapbird_protocol) and [`packages/zapbird_transport`](packages/zapbird_transport): what the computer and the phone say to each other.
- [`packages/zapbird_runtime`](packages/zapbird_runtime) and [`packages/zapbird_flutter_adapter`](packages/zapbird_flutter_adapter): running your project's code on the phone.
- [`packages/zapbird_bundled`](packages/zapbird_bundled): the packages built into the runner.
- [`apps/runner`](apps/runner): the source of the runner app.
- [`third_party`](third_party): patched copies of `dart_eval` and `flutter_eval`, with their licenses.
- [`tooling`](tooling): scripts for packaging and publishing.
- [`examples/demoapp`](examples/demoapp): a bigger app to try Zapbird on.
- [`docs`](docs): a few technical notes kept next to the code.
- [`brand`](brand): the logo files. See [TRADEMARKS.md](TRADEMARKS.md) before using them.

## Contributing

If you like Zapbird and want to help make it better, start with the
[contributing guide](CONTRIBUTING.md). Bug reports with the output of `zapbird doctor`
are the most useful thing you can send.

The runner app is released by the project as official builds, so changes to it are
reviewed more carefully than changes to the command and the server.

## FAQ

Questions about how Zapbird works, what it supports or why something fails are answered
on the [support page](https://zapbird.dev/support/). If you still have questions, ask on
[Discord](https://discord.gg/pBFZePC9q) or on [X](https://x.com/zapbird_dev).

## Security

Please do not report security problems in a public issue. Follow [SECURITY.md](SECURITY.md).
How pairing and the encrypted connection work is explained on the
[security page](https://zapbird.dev/security/).

## License

The Zapbird source code is available under the [Apache License 2.0](LICENSE). Some of the
code in `third_party` has its own license, kept next to it. The Zapbird name and logo are
not part of the license, see [TRADEMARKS.md](TRADEMARKS.md).

---

Zapbird is not affiliated with Google. Flutter is a trademark of Google LLC.
Apple and iPhone are trademarks of Apple Inc. Android is a trademark of Google LLC.
