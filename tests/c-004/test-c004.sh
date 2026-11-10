#!/bin/bash
# shellcheck disable=SC2317
# Needs root. systemd-nspawn mounts the inputs read-only and starts a
# private-network cell. This script does not call sudo itself.
# Run: sudo tests/c-004/test-c004.sh

set -u

pass=0
fail=0
unknown=0
work=""

cleanup() {
  status=$?
  if [ -n "$work" ]; then
    rm -rf "$work"
  fi
  exit "$status"
}
trap cleanup EXIT

record() {
  printf '%s %s: %s\n' "$1" "$2" "$3"
  case "$1" in
    PASS) pass=$((pass + 1)) ;;
    FAIL) fail=$((fail + 1)) ;;
    UNKNOWN) unknown=$((unknown + 1)) ;;
  esac
}

finish() {
  printf 'SUMMARY: %s pass, %s fail, %s unknown\n' "$pass" "$fail" "$unknown"
  if [ "$fail" -gt 0 ]; then
    exit 1
  fi
  exit 0
}

unknown_all() {
  record UNKNOWN originals "$1"
  record UNKNOWN drop "$1"
  record UNKNOWN memory "$1"
  finish
}

mask_path() {
  case "$1" in
    "$work"/*)
      printf '%sTMP/%s\n' '$' "${1#"$work"/}"
      ;;
    /tmp|/tmp/*)
      printf '%s\n' '/tmp'
      ;;
    /var/tmp|/var/tmp/*)
      printf '%s\n' '/var/tmp'
      ;;
    /run|/run/*)
      printf '%s\n' '/run'
      ;;
    /var/lib/machines|/var/lib/machines/*)
      printf '%s\n' '/var/lib/machines'
      ;;
    *)
      printf '%s\n' 'system path'
      ;;
  esac
}

pid1=$(ps -p 1 -o comm= 2>/dev/null | tr -d '[:space:]' || true)
if [ "$pid1" != "systemd" ] || [ ! -d /run/systemd/system ]; then
  unknown_all "systemd is not PID 1 (package systemd)"
fi
if ! command -v systemd-nspawn >/dev/null 2>&1; then
  unknown_all "systemd-nspawn is missing (package systemd-container)"
fi
if ! command -v sqlite3 >/dev/null 2>&1; then
  unknown_all "sqlite3 is missing (package sqlite3)"
fi
if [ "$(id -u)" -ne 0 ]; then
  unknown_all "root is required for systemd-nspawn"
fi

repo=$(cd "$(dirname "$0")/../.." && pwd)
bin="$repo/bin/crucible"
work=$(mktemp -d)
export TMPDIR="$work/tmp"
export CRUCIBLE_HOME="$work/state"
export HOME="$work/home"
mkdir -p "$TMPDIR" "$CRUCIBLE_HOME" "$HOME" "$work/input" "$work/host"

printf '%s\n' 'input-v1' > "$work/input/f"
printf '%s\n' 'host-v1' > "$work/host/h"
(cd "$work" && find input host -type f -print0 | sort -z | xargs -0 sha256sum) > "$work/before"

cat > "$work/cell-write.sh" << 'EOF'
#!/bin/sh
if printf x >> /input/f 2>/dev/null; then
  printf '%s\n' 'wrote' > /output/write-result
else
  printf '%s\n' 'blocked' > /output/write-result
fi
printf '%s\n' 'marker' > /output/marker.txt
EOF

if ! "$bin" run "$work/cell-write.sh" --input "$work/input" --decide keep >/dev/null 2>&1; then
  record FAIL originals "cell did not finish"
else
  (cd "$work" && find input host -type f -print0 | sort -z | xargs -0 sha256sum) > "$work/after"
  marker=$(find "$CRUCIBLE_HOME/kept" -type f -name write-result -print -quit 2>/dev/null || true)
  note=""
  if [ -n "$marker" ]; then
    note=$(tr -d '\n' < "$marker")
  fi
  if [ "$note" != "blocked" ]; then
    record FAIL originals "cell write did not fail"
  elif ! cmp -s "$work/before" "$work/after"; then
    record FAIL originals "hashes changed"
  else
    record PASS originals "hashes match and the cell write failed"
  fi
fi

cat > "$work/cell-drop.sh" << 'EOF'
#!/bin/sh
printf '%s\n' 'drop-me' > /output/dropped.dat
EOF
drop_sum=$(printf '%s\n' 'drop-me' | sha256sum | awk 'NR==1 { print $1 }')
if ! "$bin" run "$work/cell-drop.sh" --input "$work/input" --decide drop >/dev/null 2>&1; then
  record FAIL drop "cell did not finish"
else
  hits=""
  while IFS= read -r path; do
    [ -n "$path" ] || continue
    hits="${hits} $(mask_path "$path")"
  done < <(find "$work" -name dropped.dat -print 2>/dev/null || true)
  while IFS= read -r path; do
    [ -n "$path" ] || continue
    case "$path" in
      "$work"|"$work"/*) ;;
      *) hits="${hits} $(mask_path "$path")" ;;
    esac
  done < <(find /tmp /var/tmp /run /var/lib/machines -path "$work" -prune -o -name dropped.dat -print 2>/dev/null || true)
  while IFS= read -r path; do
    [ -n "$path" ] || continue
    case "$path" in
      */crucible.db) ;;
      *) hits="${hits} $(mask_path "$path")" ;;
    esac
  done < <(grep -R -I -l -F --exclude=crucible.db "$drop_sum" "$work" /tmp /var/tmp /run /var/lib/machines 2>/dev/null || true)
  units=""
  if command -v machinectl >/dev/null 2>&1; then
    if machinectl list --no-legend 2>/dev/null | grep -i crucible >/dev/null; then
      units="leftover machine"
    fi
  fi
  if command -v systemctl >/dev/null 2>&1; then
    if systemctl list-units --all --no-legend 2>/dev/null | grep -i crucible >/dev/null; then
      units="${units} leftover unit"
    fi
  fi
  if [ -n "$hits" ] || [ -n "$units" ]; then
    record FAIL drop "${hits# }${units}"
  else
    record PASS drop "no output name, sha256, machine, or unit left"
  fi
fi

gpu=no
if [ -e /dev/dri ]; then
  gpu=yes
fi
before_id=$(sqlite3 "$CRUCIBLE_HOME/crucible.db" "SELECT COALESCE(MAX(id), 0) FROM steps;")
if ! systemd-run --scope -p MemoryMax=4G -- "$bin" run "$work/cell-drop.sh" --input "$work/input" --decide drop >/dev/null 2>&1; then
  record FAIL memory "scope did not complete"
else
  peak=$(sqlite3 "$CRUCIBLE_HOME/crucible.db" "SELECT peak_ram_bytes FROM steps WHERE id > ${before_id} AND step = 'run' AND peak_ram_bytes IS NOT NULL ORDER BY id DESC LIMIT 1;")
  if [ -z "$peak" ]; then
    peak_text="peak not recorded"
  else
    peak_text="peak $((peak / 1000000)) MB"
  fi
  record PASS memory "completed, ${peak_text}, gpu ${gpu}"
fi

finish
