#!/bin/bash
# shellcheck disable=SC2317
# Needs root. systemd-nspawn mounts the inputs read-only and starts a
# private-network cell. This script does not call sudo itself.
# Run: sudo tests/c-004/test-c004.sh

set -u

take_dir() {
  created=$(mktemp -d) || return 1
  if [ -z "$created" ] || [ ! -d "$created" ]; then
    printf '%s\n' 'test: temporary directory was not created' >&2
    return 1
  fi
  printf '%s\n' "$created"
}

pass=0
fail=0
unknown=0
work=""
keep_logs=0
repo=$(cd "$(dirname "$0")/../.." && pwd)
export CRUCIBLE_INTERNAL_TEST=1
# shellcheck disable=SC1091
source "$repo/bin/crucible"
unset CRUCIBLE_INTERNAL_TEST

cleaned=0
cleanup() {
  if [ "${cleaned:-0}" -eq 1 ]; then
    return 0
  fi
  cleaned=1
  status=${1:-$?}
  if [ -n "${work:-}" ] && [ -d "${work}" ]; then
    if [ "${keep_logs:-0}" -eq 1 ]; then
      mkdir -p "$work/cell-logs"
      if [ -n "${CRUCIBLE_HOME:-}" ] && [ -d "${CRUCIBLE_HOME}" ]; then
        while IFS= read -r -d '' log; do
          base=$(basename "$log")
          cp -f -- "$log" "$work/cell-logs/$base"
          chmod 644 "$work/cell-logs/$base"
        done < <(find "$CRUCIBLE_HOME" -type f -name 'cell-*.log' -print0)
      fi
      while IFS= read -r -d '' child; do
        base=$(basename "$child")
        if [ "$base" = "cell-logs" ]; then
          continue
        fi
        if [ -d "$child" ]; then
          if ! safe_remove "$child"; then
            status=1
          fi
        else
          rm -f -- "$child" || status=1
        fi
      done < <(find "$work" -mindepth 1 -maxdepth 1 -print0)
    elif ! safe_remove "$work"; then
      status=1
    fi
  fi
  exit "$status"
}
trap 'cleanup' EXIT INT TERM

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
    cleanup 1
  fi
  cleanup 0
}

unknown_all() {
  record UNKNOWN originals "$1"
  record UNKNOWN drop "$1"
  record UNKNOWN memory "$1"
  finish
}

note_timeout() {
  name=$1
  rc=$2
  if [ "$rc" -eq 124 ] || [ "$rc" -eq 137 ]; then
    printf '%s\n' "TIMEOUT step=${name}"
    record FAIL "$name" "timed out"
    return 0
  fi
  return 1
}

wait_for_scope() {
  name=$1
  rc=0
  out=$(timeout --kill-after=10s 20s systemctl list-units --all --no-legend --no-pager 2>/dev/null) || rc=$?
  if note_timeout "${name}-scope" "$rc"; then
    return
  fi
  if printf '%s\n' "$out" | grep -i -q crucible; then
    record FAIL "$name" "scope still present"
  fi
}

assert_cell_unmounted() {
  name=$1
  rc=0
  targets=$(timeout --kill-after=10s 20s findmnt -rn -o TARGET 2>/dev/null) || rc=$?
  if note_timeout "${name}-mounts" "$rc"; then
    return
  fi
  root=${TMPDIR:?}
  prefix="${root%/}/"
  left=""
  while IFS= read -r mp; do
    [ -n "$mp" ] || continue
    case "$mp" in
      "$root"|"$prefix"*) left="${left}${mp}"$'\n' ;;
    esac
  done <<< "$targets"
  if [ -n "$left" ]; then
    printf '%s' "$left"
    record FAIL "$name" "a mount remains under the cell root"
  fi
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

if ! command -v findmnt >/dev/null 2>&1; then
  unknown_all "findmnt is missing (package util-linux)"
fi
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

bin="$repo/bin/crucible"
ws=${GITHUB_WORKSPACE:-}
ws=${ws%/}
case "$ws" in
  /*) ;;
  *) ws="" ;;
esac
case "$ws" in
  *..*) ws="" ;;
esac
if [ -n "$ws" ]; then
  work="${ws:?}/cell-work"
  keep_logs=1
  mkdir -p -- "${work:?}"
else
  work=$(take_dir) || exit 1
fi
if [ -z "${work:-}" ] || [ ! -d "${work:?}" ]; then
  printf '%s\n' 'test: temporary directory was not created' >&2
  exit 1
fi
export TMPDIR="$work/tmp"
export CRUCIBLE_HOME="$work/state"
export HOME="$work/home"
mkdir -p "$TMPDIR" "$CRUCIBLE_HOME" "$HOME" "$work/input" "$work/host"
: > "$CRUCIBLE_HOME/.crucible"
if [ -n "${SUDO_UID:-}" ]; then
  chown "$SUDO_UID" "$work" "$TMPDIR" "$CRUCIBLE_HOME" "$HOME" "$CRUCIBLE_HOME/.crucible"
fi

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
exit 0
EOF

orig_rc=0
timeout --kill-after=10s 180s "$bin" run "$work/cell-write.sh" --input "$work/input" --decision keep </dev/null >"$work/orig.out" 2>&1 || orig_rc=$?
if note_timeout originals "$orig_rc"; then
  tail -n 40 "$work/orig.out"
elif [ "$orig_rc" -ne 0 ]; then
  orig_why=$(tail -n 1 "$work/orig.out" 2>/dev/null || true)
  record FAIL originals "cell did not finish: ${orig_why:-no message}"
  tail -n 40 "$work/orig.out"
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
wait_for_scope originals
assert_cell_unmounted originals

cat > "$work/cell-drop.sh" << 'EOF'
#!/bin/sh
printf '%s\n' 'drop-me' > /output/dropped.dat
exit 0
EOF
drop_sum=$(printf '%s\n' 'drop-me' | sha256sum | awk 'NR==1 { print $1 }')
drop_rc=0
timeout --kill-after=10s 180s "$bin" run "$work/cell-drop.sh" --input "$work/input" --decision drop </dev/null >"$work/drop.out" 2>&1 || drop_rc=$?
if note_timeout drop "$drop_rc"; then
  tail -n 40 "$work/drop.out"
elif [ "$drop_rc" -ne 0 ]; then
  drop_why=$(tail -n 1 "$work/drop.out" 2>/dev/null || true)
  record FAIL drop "cell did not finish: ${drop_why:-no message}"
  tail -n 40 "$work/drop.out"
else
  hits=""
  search_failed=0
  search_dirs=("${TMPDIR:?}" "${CRUCIBLE_HOME:?}")
  if [ -d /var/lib/machines ]; then
    search_dirs+=(/var/lib/machines)
  fi
  find_rc=0
  set -o pipefail
  hash_hits=$(timeout --kill-after=10s 30s find "${search_dirs[@]}" -xdev -type f -readable -print0 | xargs -0 -r grep -lF -- "$drop_sum") || find_rc=$?
  set +o pipefail
  if [ "$find_rc" -eq 123 ]; then
    find_rc=0
  fi
  name_rc=0
  name_hits=$(timeout --kill-after=10s 30s find "${search_dirs[@]}" -xdev -type f -name dropped.dat -print) || name_rc=$?
  if note_timeout grep "$find_rc"; then
    search_failed=1
  fi
  if note_timeout find "$name_rc"; then
    search_failed=1
  fi
  if [ "$search_failed" -eq 0 ]; then
    find_out="${hash_hits}"$'\n'"${name_hits}"
    while IFS= read -r path; do
      [ -n "$path" ] || continue
      case "$path" in
        */crucible.db) ;;
        *) hits="${hits} $(mask_path "$path")" ;;
      esac
    done <<< "$find_out"
  fi
  units=""
  if command -v machinectl >/dev/null 2>&1; then
    unit_rc=0
    unit_out=$(timeout --kill-after=10s 20s machinectl list --no-legend 2>/dev/null) || unit_rc=$?
    if note_timeout machinectl "$unit_rc"; then
      search_failed=1
    elif printf '%s\n' "$unit_out" | grep -i crucible >/dev/null; then
      units="leftover machine"
    fi
  fi
  if command -v systemctl >/dev/null 2>&1; then
    unit_rc=0
    unit_out=$(timeout --kill-after=10s 20s systemctl list-units --all --no-legend 2>/dev/null) || unit_rc=$?
    if note_timeout systemctl "$unit_rc"; then
      search_failed=1
    elif printf '%s\n' "$unit_out" | grep -i crucible >/dev/null; then
      units="${units} leftover unit"
    fi
  fi
  if [ "$search_failed" -eq 1 ]; then
    record FAIL drop "search timed out"
  elif [ -n "$hits" ] || [ -n "$units" ]; then
    record FAIL drop "${hits# }${units}"
  else
    record PASS drop "no output name, sha256, machine, or unit left"
  fi
fi
wait_for_scope drop
assert_cell_unmounted drop

if command -v script >/dev/null 2>&1; then
  cat > "${work:?}/cell-prompt.sh" << 'EOF'
#!/bin/sh
printf '%s\n' 'prompt-me' > /output/prompt.dat
exit 0
EOF
  cat > "${work:?}/run-prompt.sh" << EOF
#!/bin/bash
exec timeout --kill-after=10s 180s "${bin:?}" run "${work:?}/cell-prompt.sh" --input "${work:?}/input"
EOF
  chmod 755 "${work:?}/run-prompt.sh"
  prompt_rc=0
  printf 'keep\n' | script -q -e -c "${work:?}/run-prompt.sh" /dev/null >"${work:?}/prompt.out" 2>&1 || prompt_rc=$?
  kept=$(find "${CRUCIBLE_HOME:?}/kept" -type f -name 'prompt.dat*' -print -quit 2>/dev/null || true)
  want=$(printf '%s\n' 'prompt-me' | sha256sum | awk 'NR==1 { print $1 }')
  got=""
  if [ -n "$kept" ]; then
    got=$(sha256sum "$kept" | awk 'NR==1 { print $1 }')
  fi
  if [ "$prompt_rc" -ne 0 ] || [ -z "$kept" ] || [ "$got" != "$want" ]; then
    record FAIL prompt "tty keep did not keep the output"
    tail -n 20 "${work:?}/prompt.out"
  else
    record PASS prompt "tty keep stored the output"
  fi
  wait_for_scope prompt
  assert_cell_unmounted prompt

  cat > "${work:?}/cell-enter.sh" << 'EOF'
#!/bin/sh
printf '%s\n' 'enter-me' > /output/enter.dat
exit 0
EOF
  cat > "${work:?}/run-enter.sh" << EOF
#!/bin/bash
exec timeout --kill-after=10s 180s "${bin:?}" run "${work:?}/cell-enter.sh" --input "${work:?}/input"
EOF
  chmod 755 "${work:?}/run-enter.sh"
  enter_rc=0
  printf '\n' | script -q -e -c "${work:?}/run-enter.sh" /dev/null >"${work:?}/enter.out" 2>&1 || enter_rc=$?
  held=$(find "${CRUCIBLE_HOME:?}/quarantine" -type f -name 'enter.dat*' -print -quit 2>/dev/null || true)
  if [ "$enter_rc" -ne 0 ] || [ -z "$held" ] || ! grep -F -q 'holding outputs' "${work:?}/enter.out"; then
    record FAIL prompt "enter did not hold the output"
    tail -n 20 "${work:?}/enter.out"
  else
    record PASS prompt "enter held the output"
  fi
  wait_for_scope prompt
  assert_cell_unmounted prompt
fi

sql_rc=0
before_id=$(timeout --kill-after=10s 20s sqlite3 "$CRUCIBLE_HOME/crucible.db" "SELECT COALESCE(MAX(id), 0) FROM steps;") || sql_rc=$?
if note_timeout sqlite "$sql_rc" || [ -z "${before_id:-}" ]; then
  before_id=0
fi
case "$before_id" in
  *[!0-9]*) before_id=0 ;;
esac
cap=$((4 * 1024 * 1024 * 1024))
mem_rc=0
timeout --kill-after=10s 180s systemd-run --scope -p MemoryMax=4G -- "$bin" run "$work/cell-drop.sh" --input "$work/input" --decision drop </dev/null >"$work/mem.out" 2>&1 || mem_rc=$?
if note_timeout memory "$mem_rc"; then
  tail -n 40 "$work/mem.out"
else
sql_rc=0
peak=$(timeout --kill-after=10s 20s sqlite3 "$CRUCIBLE_HOME/crucible.db" "SELECT peak_ram_bytes FROM steps WHERE id > ${before_id} AND step = 'run' AND peak_ram_bytes IS NOT NULL ORDER BY id DESC LIMIT 1;" 2>/dev/null) || sql_rc=$?
if note_timeout sqlite "$sql_rc"; then
  peak=""
fi
host_gpu=no
if [ -e /dev/dri ]; then
  host_gpu=present
fi
for node in /dev/nvidia*; do
  if [ -e "$node" ]; then
    host_gpu=present
  fi
done
inside=""
if [ -f "$CRUCIBLE_HOME/gpu-inside" ]; then
  inside=$(tr -d '[:space:]' < "$CRUCIBLE_HOME/gpu-inside" || true)
fi
printf '%s\n' "INFO memory: host gpu ${host_gpu}"
if [ -z "$peak" ]; then
  why=$(grep -F 'memory.peak' "$work/mem.out" 2>/dev/null | tail -n 1 || true)
  if [ -z "$why" ]; then
    why=$(tail -n 1 "$work/mem.out" 2>/dev/null || true)
  fi
  record FAIL memory "peak was not read: ${why:-run exit ${mem_rc}}"
elif [ "$mem_rc" -ne 0 ]; then
  record FAIL memory "cell did not complete under MemoryMax"
elif [ "$peak" -gt "$cap" ]; then
  record FAIL memory "peak $((peak / 1000000)) MB is over 4 GiB"
elif [ "$inside" = "no" ]; then
  record PASS memory "completed, peak $((peak / 1000000)) MB, no gpu inside the cell"
elif [ "$inside" = "yes" ]; then
  record FAIL memory "gpu device visible inside the cell"
else
  record FAIL memory "gpu inside the cell was not checked"
fi
fi
wait_for_scope memory
assert_cell_unmounted memory

finish
