"""Publishes a runner SDK archive to Cloudflare R2 (or any S3-compatible bucket).

One time:
  1. Make a signing key. Keep the private file secret; it signs the list of SDKs.
       python3 tooling/publish_sdk.py --make-key ~/fluttergo-signing
     Paste the public key it prints into
       packages/zapbird_server/lib/src/bytecode/sdk_signing_key.dart
     and rebuild zapbird (sh bin/install), so every copy can check the list.
  2. In Cloudflare: create an R2 bucket, make it public (a custom domain or the r2.dev
     address), and create an API token with read and write access to it.
       export AWS_ACCESS_KEY_ID=...   AWS_SECRET_ACCESS_KEY=...   AWS_DEFAULT_REGION=auto
     The aws command line tool must be installed (brew install awscli).

Each release:
  python3 tooling/publish_sdk.py --archive zapbird-sdk-0.4.0-abc.tar.gz \\
      --bucket my-bucket --endpoint https://<account-id>.r2.cloudflarestorage.com \\
      --public-url https://get.zapbird.dev --key ~/fluttergo-signing/private.pem

Add --dry-run to build the list and its signature in a folder without uploading.
"""
import argparse
import base64
import hashlib
import json
import os
import platform
import subprocess
import sys
import tarfile
import time
import tempfile
import urllib.error
import urllib.request
from pathlib import Path


def sha256(path):
    h = hashlib.sha256()
    with open(path, 'rb') as f:
        for chunk in iter(lambda: f.read(1 << 20), b''):
            h.update(chunk)
    return h.hexdigest()


def sdk_manifest(archive):
    with tarfile.open(archive) as tar:
        for member in tar.getmembers():
            parts = member.name.split('/')
            if len(parts) == 2 and parts[1] == 'sdk.json':
                return json.load(tar.extractfile(member))
    raise SystemExit('The archive has no sdk.json. Make it with package_runner_sdk.py.')


def computer_of(manifest):
    """The kind of computer in the names the zapbird command uses."""
    system, _, machine = (manifest.get('platform') or '').partition('-')
    system = {'darwin': 'macos'}.get(system, system)
    machine = {'x86_64': 'x64', 'amd64': 'x64', 'aarch64': 'arm64'}.get(machine, machine)
    if not system or not machine:
        raise SystemExit('sdk.json does not say which computer it is for.')
    return f'{system}-{machine}'


def make_key(folder):
    folder = Path(folder).expanduser()
    folder.mkdir(parents=True, exist_ok=True)
    private = folder / 'private.pem'
    if private.exists():
        raise SystemExit(f'{private} already exists. Keep it, or move it first.')
    subprocess.run(['openssl', 'ecparam', '-name', 'prime256v1', '-genkey', '-noout', '-out', private],
                   check=True)
    private.chmod(0o600)
    public = folder / 'public.pem'
    subprocess.run(['openssl', 'ec', '-in', private, '-pubout', '-out', public], check=True,
                   stderr=subprocess.DEVNULL)
    print(f'Private key (keep secret, back it up): {private}')
    print(f'Public key: {public}\n')
    print("Paste this into sdk_signing_key.dart as the value of sdkPublicKeyPem:\n")
    print("const sdkPublicKeyPem = '''" + public.read_text().strip() + "''';")


def existing_index(public_url, prefix):
    url = f'{public_url.rstrip("/")}/{prefix}/index.json'
    request = urllib.request.Request(url, headers={'User-Agent': 'zapbird-publish', 'Cache-Control': 'no-cache'})
    try:
        with urllib.request.urlopen(request, timeout=20) as response:
            return json.load(response)
    except urllib.error.HTTPError as error:
        if error.code == 404:
            return {'schemaVersion': 1, 'sdks': []}
        raise SystemExit(f'Could not read the current list ({error.code}) from {url}. '
                         'Publishing now would replace it, so nothing was changed.')
    except urllib.error.URLError as error:
        raise SystemExit(f'Could not reach {url}: {error.reason}')


def upload(source, bucket, endpoint, key, content_type, cache):
    subprocess.run(['aws', 's3', 'cp', str(source), f's3://{bucket}/{key}', '--endpoint-url', endpoint,
                    '--content-type', content_type, '--cache-control', cache], check=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--make-key', metavar='FOLDER', help='make the signing key pair in FOLDER and exit')
    parser.add_argument('--archive', type=Path)
    parser.add_argument('--bucket')
    parser.add_argument('--endpoint', help='https://<account-id>.r2.cloudflarestorage.com')
    parser.add_argument('--public-url', help='where people download from, e.g. https://get.zapbird.dev')
    parser.add_argument('--prefix', default='sdk', help='folder in the bucket. Default: sdk')
    parser.add_argument('--key', type=Path, help='the private signing key')
    parser.add_argument('--dry-run', action='store_true')
    args = parser.parse_args()
    if args.make_key:
        return make_key(args.make_key)
    for name in ['archive', 'public_url', 'key']:
        if getattr(args, name) is None:
            parser.error(f'--{name.replace("_", "-")} is required')
    if not args.dry_run and not (args.bucket and args.endpoint):
        parser.error('--bucket and --endpoint are required unless --dry-run')
    if not args.public_url.startswith('https://'):
        parser.error('--public-url must be https')
    archive = args.archive.expanduser().resolve()
    manifest = sdk_manifest(archive)
    entry = {
        'name': manifest['name'],
        'version': manifest['version'],
        'host': manifest['host'],
        'target': manifest.get('targetPlatform', 'ios'),
        'computer': computer_of(manifest),
        'url': archive.name,
        'sha256': sha256(archive),
        'size': archive.stat().st_size,
    }
    index = existing_index(args.public_url, args.prefix) if not args.dry_run else {'schemaVersion': 1, 'sdks': []}
    index['sdks'] = [s for s in index['sdks'] if s['name'] != entry['name']] + [entry]
    index['serial'] = int(time.time())
    work = Path(tempfile.mkdtemp(prefix='zapbird-publish-'))
    index_file = work / 'index.json'
    index_file.write_text(json.dumps(index, indent=2) + '\n')
    raw = work / 'index.sig'
    subprocess.run(['openssl', 'dgst', '-sha256', '-sign', args.key.expanduser(), '-out', raw, index_file],
                   check=True)
    (work / 'index.json.sig').write_text(base64.b64encode(raw.read_bytes()).decode() + '\n')
    base = f'{args.public_url.rstrip("/")}/{args.prefix}'
    if args.dry_run:
        print(f'Dry run. Files are in {work}')
    else:
        key = f'{args.prefix}/{archive.name}'
        upload(archive, args.bucket, args.endpoint, key, 'application/gzip', 'public, max-age=31536000, immutable')
        upload(index_file, args.bucket, args.endpoint, f'{args.prefix}/index.json', 'application/json', 'no-cache')
        upload(work / 'index.json.sig', args.bucket, args.endpoint, f'{args.prefix}/index.json.sig', 'text/plain', 'no-cache')
        print('Published.')
    print(f'\nRunner build {entry["host"][:12]}, {entry["size"] // (1 << 20)} MB, sha256 {entry["sha256"]}\n')
    print('People install it with:')
    print(f'  export ZAPBIRD_SDK_INDEX={base}/index.json')
    print(f'  zapbird sdk available')
    print(f'  zapbird sdk install --build {entry["host"][:12]}')
    print('or, with no list:')
    print(f'  zapbird sdk install {base}/{archive.name} --sha256 {entry["sha256"]}')


if __name__ == '__main__':
    sys.exit(main())
