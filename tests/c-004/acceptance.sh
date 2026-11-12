#!/bin/bash
# shellcheck disable=SC2317
# Acceptance checks that do not need a running cell, plus probes for the ones that do.
set -u

take_dir() {
  created=$(mktemp -d) || return 1
  if [ -z "$created" ] || [ ! -d "$created" ]; then
    printf '%s\n' 'test: temporary directory was not created' >&2
    return 1
  fi
  printf '%s\n' "$created"
}

root=$(cd "$(dirname "$0")/../.." && pwd)
bin="$root/bin/crucible"
export CRUCIBLE_INTERNAL_TEST=1
# shellcheck disable=SC1091
source "$root/bin/crucible"
unset CRUCIBLE_INTERNAL_TEST
work=$(take_dir) || exit 1
if [ -z "${work:-}" ] || [ ! -d "${work:?}" ]; then
  printf '%s\n' 'test: temporary directory was not created' >&2
  exit 1
fi
export HOME="${work:?}/home"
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

out_name="out.txt"
out_sum=$(printf '%s\n' 'hi' | sha256sum | awk 'NR==1 { print $1 }')
if find "$TMPDIR" "$HOME/crucible" /tmp /var/lib/machines -path "$HOME/crucible/crucible.db" -prune -o -print 2>/dev/null | grep -F -q -e "$out_name" -e "$out_sum"; then
  echo "FAIL leftover name or sha256"
else
  echo "PASS no output name or sha256 outside the db"
fi
if command -v machinectl >/dev/null 2>&1 && machinectl list --no-legend 2>/dev/null | grep -i -q crucible; then
  echo "FAIL leftover machine"
else
  echo "PASS no leftover machine"
fi
if command -v systemctl >/dev/null 2>&1 && systemctl list-units --all --no-legend 2>/dev/null | grep -i -q crucible; then
  echo "FAIL leftover unit"
else
  echo "PASS no leftover unit"
fi
if [ -e /dev/dri ]; then
  echo "UNKNOWN gpu: /dev/dri is present"
else
  echo "PASS gpu: /dev/dri is absent"
fi
if [ -d /run/systemd/system ] && command -v systemd-nspawn >/dev/null 2>&1; then
  echo "PASS cell tools present"
else
  echo "UNKNOWN cell was not started: systemd is not PID 1 or systemd-nspawn is absent"
fi

safe_remove "$work"
