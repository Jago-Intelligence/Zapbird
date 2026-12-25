#!/usr/bin/env python3
"""Publishes the zapbird command and its installers to R2, so people can install with one line.

Run it once on each kind of computer you want to support (a Mac for macOS, a Windows PC for
Windows): Dart builds the program for the computer it runs on.

  python3 tooling/publish_cli.py --bucket zapbird-downloads \\
      --endpoint https://<account-id>.r2.cloudflarestorage.com \\
      --public-url https://get.zapbird.dev

Needs the same AWS_ACCESS_KEY_ID / AWS_SECRET_ACCESS_KEY / AWS_DEFAULT_REGION=auto and the
aws command as publish_sdk.py. Files go under cli/: zapbird-<os>-<arch>[.exe], its .sha256,
install.sh and install.ps1. Add --dry-run to build into a folder without uploading.
"""
import argparse
import base64
import hashlib
import json
import platform
import re
import shutil
import subprocess
import sys
import tempfile
import urllib.error
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def computer():
    system = {'darwin': 'macos', 'linux': 'linux', 'windows': 'windows'}.get(platform.system().lower())
    machine = {'arm64': 'arm64', 'aarch64': 'arm64', 'x86_64': 'x64', 'amd64': 'x64'}.get(platform.machine().lower())
    if not system or not machine:
        raise SystemExit(f'Not a supported computer: {platform.system()} {platform.machine()}')
    return system, machine


FORMULA = """class Zapbird < Formula
  desc "Run and hot reload Flutter apps on a real phone without building them"
  homepage "{homepage}"
  version "{version}"

{platforms}
  def install
    bin.install Dir["zapbird-*"].first => "zapbird"
  end

  def caveats
    <<~EOS
      Install the runner SDK for this computer:
        zapbird sdk install
    EOS
  end

  test do
    assert_match "zapbird", shell_output("#{{bin}}/zapbird --version")
  end
end
"""

# Homebrew's names for the computers the program is built for.
BREW_BLOCKS = {
    'macos-arm64': ('on_macos', 'on_arm'),
    'macos-x64': ('on_macos', 'on_intel'),
    'linux-arm64': ('on_linux', 'on_arm'),
    'linux-x64': ('on_linux', 'on_intel'),
}


def formula(releases, version, homepage):
    """The Homebrew formula for every computer that has been published so far."""
    platforms = ''
    for os_block in ('on_macos', 'on_linux'):
        inner = ''
        for key, (outer, arch) in BREW_BLOCKS.items():
            release = releases.get(key)
            if outer != os_block or release is None:
                continue
            inner += (f'    {arch} do\n      url "{release["url"]}"\n'
                      f'      sha256 "{release["sha256"]}"\n    end\n')
        if inner:
            platforms += f'  {os_block} do\n{inner}  end\n'
    return FORMULA.format(homepage=homepage, version=version, platforms=platforms)


def scoop_manifest(releases, version, homepage):
    """The Scoop manifest, for Windows. Absent until a Windows program is published."""
    release = releases.get('windows-x64')
    if release is None:
        return None
    return {
        'version': version,
        'description': 'Run and hot reload Flutter apps on a real phone without building them',
        'homepage': homepage,
        'license': 'Apache-2.0',
        'depends': 'main/openssl',
        'architecture': {'64bit': {'url': release['url'] + '#/zapbird.exe', 'hash': release['sha256']}},
        'bin': 'zapbird.exe',
        'notes': 'Install the runner SDK for this computer: zapbird sdk install',
    }


def published_releases(base):
    """What has been published so far, from every kind of computer, kept next to the programs."""
    try:
        request = urllib.request.Request(f'{base}/releases.json', headers={'User-Agent': 'zapbird-publish', 'Cache-Control': 'no-cache'})
        with urllib.request.urlopen(request, timeout=20) as response:
            return json.load(response)
    except urllib.error.HTTPError as error:
        if error.code == 404:
            return {}
        raise SystemExit(f'Could not read the release list ({error.code})')
    except urllib.error.URLError as error:
        raise SystemExit(f'Could not reach the release list: {error.reason}')


def cli_version():
    text = (ROOT / 'packages/zapbird_cli/lib/src/help.dart').read_text()
    found = re.search(r"cliVersion\s*=\s*'([^']+)'", text)
    if not found:
        raise SystemExit('Could not read cliVersion from help.dart')
    return found.group(1)


def upload(source, bucket, endpoint, key, content_type, cache):
    subprocess.run(['aws', 's3', 'cp', str(source), f's3://{bucket}/{key}', '--endpoint-url', endpoint,
                    '--content-type', content_type, '--cache-control', cache], check=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--bucket')
    parser.add_argument('--endpoint')
    parser.add_argument('--public-url', required=True)
    parser.add_argument('--prefix', default='cli')
    parser.add_argument('--key', type=Path, help='the private signing key (the one publish_sdk.py uses)')
    parser.add_argument('--binary', type=Path, help='a program already built elsewhere, such as the Windows one from the Windows CLI workflow')
    parser.add_argument('--target', help='what --binary was built for, such as windows-x64')
    parser.add_argument('--dry-run', action='store_true')
    args = parser.parse_args()
    if not args.dry_run and not (args.bucket and args.endpoint):
        parser.error('--bucket and --endpoint are required unless --dry-run')
    if not args.public_url.startswith('https://'):
        parser.error('--public-url must be https')
    if not args.dry_run and args.key is None:
        parser.error('--key is required, so the program can be signed')

    if bool(args.binary) != bool(args.target):
        parser.error('--binary and --target go together')
    if args.target:
        system, machine = args.target.split('-', 1)
    else:
        system, machine = computer()
    name = f'zapbird-{system}-{machine}' + ('.exe' if system == 'windows' else '')
    work = Path(tempfile.mkdtemp(prefix='zapbird-cli-'))
    binary = work / name
    if args.binary:
        shutil.copy2(args.binary, binary)
    else:
        # On Windows dart is a .bat file, which only its full path starts from Python.
        dart = shutil.which('dart') or 'dart'
        subprocess.run([dart, 'pub', 'get'], cwd=ROOT, check=True, stdout=subprocess.DEVNULL)
        subprocess.run([dart, 'compile', 'exe', 'packages/zapbird_cli/bin/zapbird.dart', '-o', str(binary)],
                       cwd=ROOT, check=True, stdout=subprocess.DEVNULL)
    digest = hashlib.sha256(binary.read_bytes()).hexdigest()
    signature = work / f'{name}.sig'
    if args.key is not None:
        raw = work / 'sig.raw'
        subprocess.run(['openssl', 'dgst', '-sha256', '-sign', str(args.key.expanduser()), '-out', str(raw),
                        str(binary)], check=True)
        signature.write_text(base64.b64encode(raw.read_bytes()).decode() + '\n')
        raw.unlink()
    checksum = work / f'{name}.sha256'
    checksum.write_text(f'{digest}  {name}\n')
    installers = [ROOT / 'install/install.sh', ROOT / 'install/install.ps1']

    # Homebrew checks a hash, so it gets a copy at an address that never changes.
    base = f'{args.public_url.rstrip("/")}/{args.prefix}'
    release_key = f'{args.prefix}/releases/{digest[:12]}/{name}'
    releases = published_releases(base)
    releases[f'{system}-{machine}'] = {
        'url': f'{args.public_url.rstrip("/")}/{release_key}', 'sha256': digest,
        'version': cli_version()}
    homepage = args.public_url.rstrip('/')
    formula_text = formula(releases, cli_version(), homepage)
    scoop = scoop_manifest(releases, cli_version(), homepage)
    scoop_text = json.dumps(scoop, indent=2) + '\n' if scoop else None
    releases_file = work / 'releases.json'
    releases_file.write_text(json.dumps(releases, indent=2) + '\n')

    if args.dry_run:
        for installer in installers:
            shutil.copy2(installer, work / installer.name)
        (work / 'zapbird.rb').write_text(formula_text)
        if scoop_text:
            (work / 'zapbird.json').write_text(scoop_text)
        print(f'Dry run. Files are in {work}')
    else:
        prefix = args.prefix
        upload(binary, args.bucket, args.endpoint, f'{prefix}/{name}', 'application/octet-stream', 'no-cache')
        upload(checksum, args.bucket, args.endpoint, f'{prefix}/{name}.sha256', 'text/plain', 'no-cache')
        upload(signature, args.bucket, args.endpoint, f'{prefix}/{name}.sig', 'text/plain', 'no-cache')
        upload(installers[0], args.bucket, args.endpoint, f'{prefix}/install.sh', 'text/x-shellscript', 'no-cache')
        upload(installers[1], args.bucket, args.endpoint, f'{prefix}/install.ps1', 'text/plain; charset=utf-8', 'no-cache')
        upload(binary, args.bucket, args.endpoint, release_key, 'application/octet-stream',
               'public, max-age=31536000, immutable')
        # zapbird upgrade checks this program against the signature next to it.
        upload(signature, args.bucket, args.endpoint, f'{release_key}.sig', 'text/plain',
               'public, max-age=31536000, immutable')
        upload(releases_file, args.bucket, args.endpoint, f'{args.prefix}/releases.json', 'application/json', 'no-cache')
        (ROOT / 'packaging/homebrew/Formula').mkdir(parents=True, exist_ok=True)
        (ROOT / 'packaging/homebrew/Formula/zapbird.rb').write_text(formula_text)
        if scoop_text:
            (ROOT / 'packaging/scoop/bucket').mkdir(parents=True, exist_ok=True)
            (ROOT / 'packaging/scoop/bucket/zapbird.json').write_text(scoop_text)
        print('Published.')
    print(f'\n{name}  sha256 {digest}\n')
    print('People install with:')
    print(f'  macOS / Linux:  curl -fsSL {base}/install.sh | sh')
    print(f'  Windows:        irm {base}/install.ps1 | iex')
    if not args.dry_run:
        print('\nHomebrew formula written to packaging/homebrew/Formula/zapbird.rb.')
        print('Copy it into your homebrew-zapbird repo (Formula/zapbird.rb), commit and push.')
        if scoop_text:
            print('Scoop manifest written to packaging/scoop/bucket/zapbird.json.')
            print('Copy it into your scoop-zapbird repo (bucket/zapbird.json), commit and push.')


if __name__ == '__main__':
    sys.exit(main())
