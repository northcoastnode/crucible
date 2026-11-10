#!/usr/bin/env python3
"""Acceptance checks for the rule-based privacy scan."""

import os
import sqlite3
import stat
import subprocess
import sys
import tempfile
import time

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SCAN = os.path.join(ROOT, "bin", "crucible-scan")

FIXTURE = """\
alice@example.com
555-0100
192.0.2.1
2001:db8::1
00:00:5e:00:53:01
AKIAIOSFODNN7EXAMPLE
4111111111111111
/home/alice
box.lan
PRIVATEWORD
-----BEGIN PRIVATE KEY-----
EXAMPLE
-----END PRIVATE KEY-----
"""

SAMPLES = [
    "alice@example.com",
    "555-0100",
    "192.0.2.1",
    "2001:db8::1",
    "00:00:5e:00:53:01",
    "AKIAIOSFODNN7EXAMPLE",
    "4111111111111111",
    "/home/alice",
    "box.lan",
    "PRIVATEWORD",
    "BEGIN PRIVATE KEY",
]

WANTED = {
    "EMAIL",
    "PHONE",
    "IPV4",
    "IPV6",
    "MAC",
    "API_KEY",
    "CREDIT_CARD",
    "HOME_PATH",
    "HOSTNAME",
    "PRIVATE_KEY",
    "CUSTOM",
}


def run(args, text=None):
    proc = subprocess.run(
        [sys.executable, SCAN] + args,
        input=text,
        text=True,
        capture_output=True,
    )
    return proc.returncode, proc.stdout, proc.stderr


def main():
    failed = False
    with tempfile.TemporaryDirectory() as tmp:
        dirty = os.path.join(tmp, "dirty.txt")
        clean = os.path.join(tmp, "clean.txt")
        terms = os.path.join(tmp, "terms")
        log_path = os.path.join(tmp, "scan.db")
        map_dir = os.path.join(tmp, "maps")
        with open(dirty, "w", encoding="utf-8") as handle:
            handle.write(FIXTURE)
        with open(clean, "w", encoding="utf-8") as handle:
            handle.write("The quick brown fox jumps over the lazy dog.\n")
        with open(terms, "w", encoding="utf-8") as handle:
            handle.write("PRIVATEWORD\n")
        env_terms = ["--terms", terms, "--log", log_path]
        code, out, err = run(env_terms + [dirty])
        found = set()
        for line in out.splitlines():
            parts = line.split()
            if len(parts) >= 2:
                found.add(parts[1])
        missing = WANTED - found
        if code == 0 or missing:
            print("FAIL fixture categories missing:", " ".join(sorted(missing)))
            print(out)
            print(err)
            failed = True
        else:
            print("PASS fixture categories:", " ".join(sorted(found)))
        code, out, err = run(env_terms + [clean])
        if code != 0 or out.strip():
            print("FAIL clean fixture", code, out, err)
            failed = True
        else:
            print("PASS clean fixture has zero findings")
        blob = open(log_path, "rb").read()
        leaked = [sample for sample in SAMPLES if sample.encode() in blob]
        if leaked:
            print("FAIL log contains samples:", " ".join(leaked))
            failed = True
        else:
            print("PASS log has no matched text")
        rows = sqlite3.connect(log_path).execute(
            "SELECT category, count, action FROM scan_log"
        ).fetchall()
        if not rows or any(len(row) != 3 for row in rows):
            print("FAIL log rows", rows)
            failed = True
        else:
            print("PASS log rows are category, count, action only")
        code, out, err = run(env_terms + ["--map-dir", map_dir, "--keep-map", dirty])
        map_path = os.path.join(map_dir, "scan.map")
        mode = stat.S_IMODE(os.stat(map_path).st_mode) if os.path.exists(map_path) else None
        if mode != 0o600:
            print("FAIL map mode", oct(mode) if mode is not None else "missing")
            failed = True
        else:
            print("PASS map mode 0600")
        gone_dir = os.path.join(tmp, "gone")
        run(env_terms + ["--map-dir", gone_dir, dirty])
        if os.path.exists(os.path.join(gone_dir, "scan.map")):
            print("FAIL map file remained")
            failed = True
        else:
            print("PASS map file deleted after exit")
        code, redacted, err = run(env_terms + ["--accept-all", dirty])
        if code != 0 or "alice@example.com" in redacted or "<EMAIL_1>" not in redacted:
            print("FAIL accept-all")
            failed = True
        else:
            print("PASS accept-all redacts and exits 0")
        big = os.path.join(tmp, "big.txt")
        with open(big, "w", encoding="utf-8") as handle:
            handle.write("a" * (1024 * 1024))
        started = time.monotonic()
        run(["--terms", terms, big])
        elapsed = time.monotonic() - started
        print("TIMING 1MB {:.3f}s".format(elapsed))
        if elapsed >= 1.0:
            print("FAIL 1MB timing")
            failed = True
        else:
            print("PASS 1MB under 1s")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
