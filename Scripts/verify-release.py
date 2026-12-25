#!/usr/bin/env python3
"""Verify a signed, stapled Mac package and write its post-stapling checksum."""
import argparse
from pathlib import Path
import subprocess as sp
import sys

from package import NAME, ROOT, check, digest, run


def verify(pkg, write=False):
    check(pkg.name == NAME and pkg.is_file() and not pkg.is_symlink(), 'Expected ' + NAME)
    initial = digest(pkg)
    # None of these operations installs software, changes Gatekeeper, or signs code.
    report = sp.run(['pkgutil', '--check-signature', pkg], capture_output=True)
    check(report.returncode == 0 and b'Developer ID Installer:' in report.stdout,
          'A valid Developer ID Installer signature is required. Local packages are for testing only.')
    run('xcrun', 'stapler', 'validate', pkg)
    run('spctl', '--assess', '--type', 'install', '--verbose=4', pkg)
    sp.run([sys.executable, ROOT / 'Scripts/test-installer.py', pkg], check=True)
    check(digest(pkg) == initial, 'Package changed during verification')
    sums = pkg.with_name('SHA256SUMS.txt')
    expected = initial + '  ' + NAME + '\n'
    check(not sums.is_symlink(), 'Refusing a symlink for the checksum')
    if write:
        sums.write_text(expected)
    check(sums.is_file() and sums.read_text() == expected, 'Missing or incorrect SHA256SUMS.txt')
    print('Verified Developer ID, notarization ticket, Gatekeeper, installer choices and SHA-256.')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('pkg', nargs='?', type=Path, default=ROOT / 'out/signed' / NAME)
    parser.add_argument('--write-checksum', action='store_true', help='Recalculate the checksum after stapling.')
    args = parser.parse_args()
    try:
        verify(args.pkg.absolute(), args.write_checksum)
    except (ValueError, OSError, sp.CalledProcessError) as error:
        sys.exit(str(error))
