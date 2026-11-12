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

printf 'SUMMARY: %s pass, %s fail\n' "$pass" "$fail"
if [ "$fail" -ne 0 ]; then
  cleanup_unit
  exit 1
fi
cleanup_unit
exit 0
