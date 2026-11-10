#!/bin/bash
# shellcheck disable=SC2317
# Unprivileged checks for CRUCIBLE_HOME and the post-copy rescan.
set -u

pass=0
fail=0
repo=$(cd "$(dirname "$0")/../.." && pwd)
CRUCIBLE_INTERNAL_TEST=1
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
trap 'rm -rf --one-file-system -- "$work" "$empty" "$marked"' EXIT
empty=$(mktemp -d /tmp/crucible-empty.XXXXXX)
marked=$(mktemp -d /tmp/crucible-marked.XXXXXX)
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

printf 'SUMMARY: %s pass, %s fail\n' "$pass" "$fail"
if [ "$fail" -ne 0 ]; then
  exit 1
fi
exit 0
