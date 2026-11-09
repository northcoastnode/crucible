#!/bin/bash
# Acceptance checks that do not need a running cell, plus probes for the ones that do.
set -u

root=$(cd "$(dirname "$0")/../.." && pwd)
bin="$root/bin/crucible"
work=$(mktemp -d)
export HOME="$work/home"
export TMPDIR="$work/tmp"
mkdir -p "$HOME" "$TMPDIR"
printf '%s\n' 'printf hi > /output/out.txt' > "$work/script.sh"

echo "=== symlink ==="
mkdir -p "$work/in-link"
printf '%s\n' 'data' > "$work/in-link/a"
ln -s a "$work/in-link/link"
set +e
"$bin" run "$work/script.sh" --input "$work/in-link" --decide drop
link_code=$?
set -e
printf '%s\n' "symlink_exit=$link_code"
if [ "$link_code" -eq 0 ]; then
  echo "FAIL symlink was accepted"
else
  echo "PASS symlink rejected"
fi
if find "$TMPDIR" "$HOME/crucible" -type d \( -name 'crucible-stage.*' -o -name 'crucible-root.*' \) | grep -q .; then
  echo "FAIL symlink left a staging or root directory"
else
  echo "PASS symlink copied nothing"
fi

echo "=== hard link ==="
mkdir -p "$work/in-hard"
printf '%s\n' 'data' > "$work/in-hard/a"
ln "$work/in-hard/a" "$work/in-hard/b"
set +e
"$bin" run "$work/script.sh" --input "$work/in-hard" --decide drop
hard_code=$?
set -e
printf '%s\n' "hardlink_exit=$hard_code"
if [ "$hard_code" -eq 0 ]; then
  echo "FAIL hard link was accepted"
else
  echo "PASS hard link rejected"
fi
if find "$TMPDIR" -type d \( -name 'crucible-stage.*' -o -name 'crucible-root.*' \) | grep -q .; then
  echo "FAIL hard link left a staging directory"
else
  echo "PASS hard link copied nothing"
fi

echo "=== manifests before a run that cannot start a cell ==="
mkdir -p "$work/host" "$work/in-ok"
printf '%s\n' 'host-bytes' > "$work/host/h"
printf '%s\n' 'input-bytes' > "$work/in-ok/f"
(cd "$work" && find host in-ok -type f -print0 | sort -z | xargs -0 sha256sum) > "$work/before.txt"
set +e
"$bin" run "$work/script.sh" --input "$work/in-ok" --decide drop
run_code=$?
set -e
printf '%s\n' "run_exit=$run_code"
(cd "$work" && find host in-ok -type f -print0 | sort -z | xargs -0 sha256sum) > "$work/after.txt"
diff -u "$work/before.txt" "$work/after.txt" && echo "PASS manifest diff empty"
if find "$TMPDIR" -type d \( -name 'crucible-stage.*' -o -name 'crucible-root.*' \) | grep -q .; then
  echo "FAIL staging remained after the failed run"
else
  echo "PASS no staging left after the failed run"
fi

echo "=== leftover names ==="
out_name="out.txt"
out_sum=$(printf '%s\n' 'hi' | sha256sum | awk 'NR==1 { print $1 }')
find "$TMPDIR" "$HOME/crucible" /tmp /var/lib/machines -path "$HOME/crucible/crucible.db" -prune -o -print 2>/dev/null | grep -F -e "$out_name" -e "$out_sum" || echo "no output name or sha256 outside the db"
command -v machinectl >/dev/null 2>&1 && machinectl list || echo "machinectl: not available"
systemctl list-units --all 2>&1 | grep crucible || echo "no crucible units listed"

echo "=== memory and gpu ==="
awk '$1=="MemTotal:" { print }' /proc/meminfo
if [ -e /dev/dri ]; then
  echo "/dev/dri exists"
else
  echo "/dev/dri absent"
fi
command -v lspci >/dev/null 2>&1 && lspci | grep -i -e vga -e 3d || echo "lspci: not available or no display match"
if [ -d /run/systemd/system ] && command -v systemd-nspawn >/dev/null 2>&1; then
  echo "systemd and nspawn are present"
else
  echo "UNKNOWN cell was not started: systemd is not PID 1 or systemd-nspawn is absent"
fi

rm -rf "$work"
