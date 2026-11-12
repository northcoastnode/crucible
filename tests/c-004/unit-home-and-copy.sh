#!/bin/bash
# shellcheck disable=SC2317
# Unprivileged checks for CRUCIBLE_HOME and the post-copy rescan.
set -u

pass=0
fail=0
repo=$(cd "$(dirname "$0")/../.." && pwd)
export CRUCIBLE_INTERNAL_TEST=1
# shellcheck disable=SC1091
source "$repo/bin/crucible"

ok() {
  if "$@" >/dev/null 2>&1; then
    printf '%s\n' "PASS $label"
    pass=$((pass + 1))
  else
    printf '%s\n' "FAIL $label"
    fail=$((fail + 1))
  fi
}
bad() {
  if "$@" >/dev/null 2>&1; then
    printf '%s\n' "FAIL $label"
    fail=$((fail + 1))
  else
    printf '%s\n' "PASS $label"
    pass=$((pass + 1))
  fi
}

label="relative path refused"
bad validate_state "relative/path"

label="root refused"
bad validate_state "/"

label="usr refused"
bad validate_state "/usr"

label="home itself refused"
bad validate_state "${HOME:-/}"

work=$(mktemp -d)
empty=$(mktemp -d /tmp/crucible-empty.XXXXXX)
marked=$(mktemp -d /tmp/crucible-marked.XXXXXX)
var_dir=""
deny_dir=""
sib=""
unit_cleaned=0
cleanup_unit() {
  if [ "${unit_cleaned:-0}" -eq 1 ]; then
    return 0
  fi
  unit_cleaned=1
  unset CRUCIBLE_MOUNTINFO
  unset CRUCIBLE_NO_FINDMNT
  safe_remove "$work" || true
  safe_remove "$empty" || true
  safe_remove "$marked" || true
  safe_remove "$var_dir" || true
  safe_remove "$deny_dir" || true
  safe_remove "$sib" || true
}
trap 'cleanup_unit' EXIT
printf '%s\n' 'marker' > "$marked/.crucible"
printf '%s\n' 'keep' > "$marked/keep.txt"

label="temporary directory accepted"
mkdir -p "$work/state"
ok validate_state "$work/state"

label="empty directory accepted"
ok validate_state "$empty"

label="marker file accepted"
ok validate_state "$marked"

label="symlink component refused"
mkdir -p "$work/real/state"
ln -s real "$work/link"
bad validate_state "$work/link/state"

label="trailing-slash symlink refused"
mkdir -p "$work/input-real"
ln -s input-real "$work/input-link"
bad reject_inputs "$work/input-link/"

label="copied symlink refused"
mkdir -p "$work/src-link" "$work/dst-link"
printf '%s\n' 'data' > "$work/src-link/a"
ln -s a "$work/src-link/link"
bad stage_copy "$work/src-link" "$work/dst-link"

label="hard link in inputs refused"
mkdir -p "$work/src-hard"
printf '%s\n' 'data' > "$work/src-hard/a"
ln "$work/src-hard/a" "$work/src-hard/b"
bad reject_inputs "$work/src-hard"

label="post-copy hard link refused"
mkdir -p "$work/dst-hard"
printf '%s\n' 'data' > "$work/dst-hard/a"
ln "$work/dst-hard/a" "$work/dst-hard/b"
bad rescan_stage "$work/dst-hard"

label="plain copy accepted"
mkdir -p "$work/src-ok" "$work/dst-ok"
printf '%s\n' 'data' > "$work/src-ok/a"
ok stage_copy "$work/src-ok" "$work/dst-ok"

label="missing findmnt fails closed"
mkdir -p "$work/nopath"
PATH="$work/nopath" ok anything_mounted "$work"

label="unreadable mount table fails closed"
if CRUCIBLE_MOUNTINFO="$work/no-such-mountinfo" anything_mounted "$work" >/dev/null 2>"$work/mt.err"; then
  if grep -F -q 'cannot read mount table' "$work/mt.err"; then
    printf '%s\n' "PASS $label"
    pass=$((pass + 1))
  else
    printf '%s\n' "FAIL $label"
    fail=$((fail + 1))
  fi
else
  printf '%s\n' "FAIL $label"
  fail=$((fail + 1))
fi
unset CRUCIBLE_MOUNTINFO

sub="$work/mounted"
mkdir -p "$sub"
canon=$(realpath -e -- "$work")
subc=$(realpath -e -- "$sub")
printf '36 35 8:1 / %s rw - ext4 /dev/sda1 rw\n' "$subc" > "$work/fake-mountinfo"
label="same-device mount under target"
CRUCIBLE_MOUNTINFO="$work/fake-mountinfo" ok anything_mounted "$canon"
sib=$(mktemp -d /tmp/crucible-sib.XXXXXX)
label="unrelated path is not that mount"
CRUCIBLE_MOUNTINFO="$work/fake-mountinfo" bad anything_mounted "$sib"
unset CRUCIBLE_MOUNTINFO

label="missing path refused"
bad validate_state "$work/does-not-exist"

label="dotdot path refused"
bad validate_state "$work/state/.."

var_dir=$(mktemp -d /var/tmp/crucible-plain.XXXXXX)
label="var path without marker refused"
bad validate_state "$var_dir"
printf '%s\n' 'x' > "$var_dir/.crucible"
label="var path with marker accepted"
ok validate_state "$var_dir"

if [ -n "${HOME:-}" ] && [ "${HOME#/home/}" != "$HOME" ] && [ -w "$HOME" ]; then
  deny_dir=$HOME/crucible-c004-unit
  mkdir -p "$deny_dir"
  label="home path without marker refused"
  bad validate_state "$deny_dir"
  printf '%s\n' 'x' > "$deny_dir/.crucible"
  label="home path with marker accepted"
  ok validate_state "$deny_dir"
fi

label="default directory gets a marker"
saved_home=$HOME
HOME=$work/fakehome
mkdir -p "$HOME"
unset CRUCIBLE_HOME
unset SUDO_UID
ok prepare_default_state
if [ -f "$HOME/crucible/.crucible" ]; then
  printf '%s\n' "PASS default marker created"
  pass=$((pass + 1))
else
  printf '%s\n' "FAIL default marker created"
  fail=$((fail + 1))
fi
HOME=$saved_home

label="mktemp failure is refused"
shim=$(mktemp -d)
printf '%s\n' '#!/bin/sh' 'exit 1' > "$shim/mktemp"
chmod 755 "$shim/mktemp"
outside="$work/outside"
mkdir -p "$outside"
before=$(find "$outside" -mindepth 1 -print | wc -l)
rc=0
PATH="$shim:/usr/bin:/bin" new_temp_dir 'crucible-stage.XXXXXX' >/dev/null 2>"$work/mk.err" || rc=$?
after=$(find "$outside" -mindepth 1 -print | wc -l)
if [ "$rc" -ne 0 ] && [ "$before" = "$after" ] && [ ! -e /input ] && [ ! -e /output ] && [ ! -e /work ]; then
  printf '%s\n' "PASS $label"
  pass=$((pass + 1))
else
  printf '%s\n' "FAIL $label"
  fail=$((fail + 1))
fi
safe_remove "$shim" || true

label="missing scanner is refused"
scan_dir=$(mktemp -d)
cp "$repo/bin/crucible" "$scan_dir/crucible"
mkdir -p "$work/scan-in"
printf '%s\n' 'data' > "$work/scan-in/a"
rc=0
CRUCIBLE_INTERNAL_TEST=1 bash -c 'source "$1"; privacy_filter "$2"' _ "$scan_dir/crucible" "$work/scan-in" >/dev/null 2>"$work/scan.err" || rc=$?
if [ "$rc" -ne 0 ] && grep -F -q 'crucible-scan is missing' "$work/scan.err"; then
  printf '%s\n' "PASS $label"
  pass=$((pass + 1))
else
  printf '%s\n' "FAIL $label"
  fail=$((fail + 1))
fi
safe_remove "$scan_dir" || true

label="hold is the default without a tty"
decide=""
decisions_file=""
export decide decisions_file
CHOICE=""
resolve_choice 1 </dev/null >/dev/null
if [ "$CHOICE" = hold ]; then
  printf '%s\n' "PASS $label"
  pass=$((pass + 1))
else
  printf '%s\n' "FAIL $label"
  fail=$((fail + 1))
fi

label="decisions file keep is honored"
printf '%s\n' keep > "$work/choices"
decide=""
decisions_file="$work/choices"
CHOICE=""
resolve_choice 1 </dev/null >/dev/null
if [ "$CHOICE" = keep ]; then
  printf '%s\n' "PASS $label"
  pass=$((pass + 1))
else
  printf '%s\n' "FAIL $label"
  fail=$((fail + 1))
fi

label="decisions file drop is honored"
printf '%s\n' drop > "$work/choices"
decide=""
decisions_file="$work/choices"
CHOICE=""
resolve_choice 1 </dev/null >/dev/null
if [ "$CHOICE" = drop ]; then
  printf '%s\n' "PASS $label"
  pass=$((pass + 1))
else
  printf '%s\n' "FAIL $label"
  fail=$((fail + 1))
fi

if command -v script >/dev/null 2>&1; then
  label="tty enter defaults to drop"
  tty_out="$work/tty-drop"
  printf '\n' | script -q -e -c "CRUCIBLE_INTERNAL_TEST=1 bash -c 'source \"\$1\"; decide=; decisions_file=; resolve_choice 1; printf %s \"\$CHOICE\" > \"\$2\"' _ \"$repo/bin/crucible\" \"$tty_out\"" /dev/null >/dev/null 2>&1 || true
  if [ "$(cat "$tty_out" 2>/dev/null || true)" = drop ]; then
    printf '%s\n' "PASS $label"
    pass=$((pass + 1))
  else
    printf '%s\n' "FAIL $label"
    fail=$((fail + 1))
  fi
  label="tty keep is kept"
  tty_out="$work/tty-keep"
  printf 'keep\n' | script -q -e -c "CRUCIBLE_INTERNAL_TEST=1 bash -c 'source \"\$1\"; decide=; decisions_file=; resolve_choice 1; printf %s \"\$CHOICE\" > \"\$2\"' _ \"$repo/bin/crucible\" \"$tty_out\"" /dev/null >/dev/null 2>&1 || true
  if [ "$(cat "$tty_out" 2>/dev/null || true)" = keep ]; then
    printf '%s\n' "PASS $label"
    pass=$((pass + 1))
  else
    printf '%s\n' "FAIL $label"
    fail=$((fail + 1))
  fi
fi

printf 'SUMMARY: %s pass, %s fail\n' "$pass" "$fail"
if [ "$fail" -ne 0 ]; then
  cleanup_unit
  exit 1
fi
cleanup_unit
exit 0
