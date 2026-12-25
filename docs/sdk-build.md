# How SDKs are built

The computer needs an **SDK** that matches the runner on the phone: the Dart tools
and the description of the runner's host, named by the runner's *build id*. The CLI
picks the SDK by the build id the phone reports (`zapbird sdk upgrade`).

## What is in this repository

- `tooling/prepare_runner_release.py` compiles the runner's host and writes a
  report with the host digest (the build id).
- `tooling/package_runner_sdk.py` packs the macOS SDK from that.
- `tooling/build_windows_sdk.py` and `.github/workflows/windows-sdk.yml` make the
  Windows SDK from the macOS one.
- `tooling/publish_sdk.py` signs the SDK index and uploads it; `tooling/publish_cli.py`
  does the same for CLI builds.

## What comes from outside

The runner and the SDK run on a Flutter engine and Dart VM with a small set of
patches (loading code modules at runtime). Building that engine takes hours and
is not part of this repository. It reaches these scripts as:

- a Flutter checkout at the pinned revision, with the patches applied. The scripts
  check the revision and that the changes are the recorded ones, named by the hashes
  in `tooling/engine_pins.json`;
- for Windows, an **engine bundle** (a zip with `manifest.json`, `tools/` and
  `engine/`) that `windows-sdk.yml` downloads and checks against a SHA-256;
- for the module check on the computer, the macOS engine folder with a
  `module-check` program beside it.

If you only work on the CLI, the server or the runner's UI you do not need any of
this. Use an SDK that is already published, or point the CLI at your own:

- `ZAPBIRD_SDK_INDEX` is the address of your SDK index;
- `ZAPBIRD_SDK_KEY` is the path of the public key file it is signed with.

## Forks

A fork can publish its own SDKs and runner with its own index and key. Give the
runner your own name, icon and bundle id (see `TRADEMARKS.md`).
