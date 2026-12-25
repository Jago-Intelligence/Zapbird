"""Small helpers the build scripts share: where the repository is, the hash of a
file, and running a command with its output kept in a log."""
import hashlib
from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]


def digest(path):
    with path.open('rb') as stream:
        return hashlib.file_digest(stream, 'sha256').hexdigest()


def run(command, cwd, log, timeout=180):
    result = subprocess.run([str(arg) for arg in command], cwd=cwd, text=True,
                            stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                            timeout=timeout)
    log.write_text(result.stdout)
    if result.returncode:
        print(f'--- {log.name} (last 6000 characters) ---\n{result.stdout[-6000:]}', file=sys.stderr)
        raise RuntimeError(f'{log.name}: exit {result.returncode}')
    return result.stdout
