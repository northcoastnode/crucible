#!/bin/bash
# shellcheck disable=SC2317
# Unprivileged checks for CRUCIBLE_HOME and the post-copy rescan.
set -u

take_dir() {
  if [ "$#" -eq 0 ]; then
    created=$(mktemp -d) || return 1
  else
    created=$(mktemp -d "$@") || return 1
  fi
  if [ -z "$created" ] || [ ! -d "$created" ]; then
    printf '%s\n' 'test: temporary directory was not created' >&2
    return 1
  fi
  printf '%s\n' "$created"
}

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

work=$(take_dir) || exit 1
empty=$(take_dir /tmp/crucible-empty.XXXXXX) || exit 1
marked=$(take_dir /tmp/crucible-marked.XXXXXX) || exit 1
if [ ! -d "${work:?}" ] || [ ! -d "${empty:?}" ] || [ ! -d "${marked:?}" ]; then
  printf '%s\n' 'test: temporary directory was not created' >&2
  exit 1
fi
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
sib=$(take_dir /tmp/crucible-sib.XXXXXX) || exit 1
if [ ! -d "${sib:?}" ]; then
  printf '%s\n' 'test: temporary directory was not created' >&2
  exit 1
fi
label="unrelated path is not that mount"
CRUCIBLE_MOUNTINFO="$work/fake-mountinfo" bad anything_mounted "$sib"
unset CRUCIBLE_MOUNTINFO

label="missing path refused"
bad validate_state "$work/does-not-exist"

label="dotdot path refused"
bad validate_state "$work/state/.."

var_dir=$(take_dir /var/tmp/crucible-plain.XXXXXX) || exit 1
if [ ! -d "${var_dir:?}" ]; then
  printf '%s\n' 'test: temporary directory was not created' >&2
  exit 1
fi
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
shim=$(take_dir) || exit 1
if [ ! -d "${shim:?}" ]; then
  printf '%s\n' 'test: temporary directory was not created' >&2
  exit 1
fi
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
scan_dir=$(take_dir) || exit 1
if [ ! -d "${scan_dir:?}" ]; then
  printf '%s\n' 'test: temporary directory was not created' >&2
  exit 1
fi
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
python3 - "${work:?}/hold-run.sh" "$repo/bin/crucible" << 'PY'
import sys
path, crucible = sys.argv[1], sys.argv[2]
dollar = chr(36)
lines = [
    "#!/bin/bash",
    "export CRUCIBLE_INTERNAL_TEST=1",
    "source " + crucible,
    "decide=",
    "decisions_file=",
    "resolve_choice 1",
    "printf %s " + dollar + "CHOICE",
]
open(path, "w", encoding="utf-8").write("\n".join(lines) + "\n")
PY
chmod 755 "${work:?}/hold-run.sh"
hold_msg=$(setsid "${work:?}/hold-run.sh" 2>"$work/hold.err") || true
if [ "$hold_msg" = hold ] && grep -F -q 'holding outputs' "$work/hold.err"; then
  printf '%s\n' "PASS $label"
  pass=$((pass + 1))
else
  printf '%s\n' "FAIL $label"
  fail=$((fail + 1))
fi

label="output name is not overwritten"
mkdir -p "${work:?}/names"
printf x > "${work:?}/names/out.txt"
picked=$(unique_output_name "${work:?}/names" out.txt) || picked=""
if [ "$picked" = "out.txt.1" ]; then
  printf '%s\n' "PASS $label"
  pass=$((pass + 1))
else
  printf '%s\n' "FAIL $label"
  fail=$((fail + 1))
fi

label="stale scan map is removed"
map_state=$(take_dir) || exit 1
if [ ! -d "${map_state:?}" ]; then
  printf '%s\n' 'test: temporary directory was not created' >&2
  exit 1
fi
printf x > "${map_state:?}/scan.map"
printf '36 35 8:1 / /mnt/not-crucible rw - ext4 /dev/sda1 rw\n' > "${work:?}/clean-mountinfo"
STATE="$map_state" CRUCIBLE_MOUNTINFO="${work:?}/clean-mountinfo" sweep_stale
if [ ! -e "${map_state:?}/scan.map" ]; then
  printf '%s\n' "PASS $label"
  pass=$((pass + 1))
else
  printf '%s\n' "FAIL $label"
  fail=$((fail + 1))
fi
safe_remove "$map_state" || true

label="stale mount sweep fails closed"
printf '36 35 8:1 / /tmp/crucible-root.fake/sub rw - ext4 /dev/sda1 rw\n' > "${work:?}/stale-mountinfo"
if STATE="$work" CRUCIBLE_MOUNTINFO="${work:?}/stale-mountinfo" sweep_stale >/dev/null 2>&1; then
  printf '%s\n' "FAIL $label"
  fail=$((fail + 1))
else
  printf '%s\n' "PASS $label"
  pass=$((pass + 1))
fi

label="symlink output is refused"
host_secret="${work:?}/host-secret"
printf '%s\n' 'untouched' > "$host_secret"
mkdir -p "${work:?}/fake-out" "${work:?}/fake-dest"
ln -s "$host_secret" "${work:?}/fake-out/link"
if copy_hostile "${work:?}/fake-out/link" "${work:?}/fake-out" "${work:?}/fake-dest" link >/dev/null 2>"$work/link.err"; then
  printf '%s\n' "FAIL $label"
  fail=$((fail + 1))
elif [ "$(cat "$host_secret")" = untouched ] && grep -F -q 'refusing a symlink output' "$work/link.err"; then
  printf '%s\n' "PASS $label"
  pass=$((pass + 1))
else
  printf '%s\n' "FAIL $label"
  fail=$((fail + 1))
fi

label="fifo output is refused"
mkfifo "${work:?}/fake-out/pipe"
python3 - "${work:?}/fifo-run.sh" "$repo/bin/crucible" "${work:?}/fake-out/pipe" "${work:?}/fake-out" "${work:?}/fake-dest" << 'PY'
import sys
path, crucible, src, out_dir, dest = sys.argv[1:6]
open(path, "w", encoding="utf-8").write(
    "#!/bin/bash\n"
    "export CRUCIBLE_INTERNAL_TEST=1\n"
    "source " + crucible + "\n"
    "copy_hostile " + src + " " + out_dir + " " + dest + " pipe\n"
)
PY
chmod 755 "${work:?}/fifo-run.sh"
fifo_rc=0
timeout --kill-after=2s 5s "${work:?}/fifo-run.sh" >/dev/null 2>"$work/fifo.err" || fifo_rc=$?
if [ "$fifo_rc" -eq 124 ] || [ "$fifo_rc" -eq 137 ]; then
  printf '%s\n' "FAIL $label"
  fail=$((fail + 1))
elif grep -F -q 'refusing a fifo output' "$work/fifo.err"; then
  printf '%s\n' "PASS $label"
  pass=$((pass + 1))
else
  printf '%s\n' "FAIL $label"
  fail=$((fail + 1))
fi

label="hard link output is refused"
printf '%s\n' 'linked' > "${work:?}/fake-out/a"
ln "${work:?}/fake-out/a" "${work:?}/fake-out/b"
if copy_hostile "${work:?}/fake-out/a" "${work:?}/fake-out" "${work:?}/fake-dest" a >/dev/null 2>"$work/hard.err"; then
  printf '%s\n' "FAIL $label"
  fail=$((fail + 1))
elif grep -F -q 'refusing a hard link output' "$work/hard.err"; then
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
export decide decisions_file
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
  label="tty enter defaults to hold"
  tty_out="$work/tty-hold"
  printf '\n' | script -q -e -c "CRUCIBLE_INTERNAL_TEST=1 bash -c 'source \"\$1\"; decide=; decisions_file=; resolve_choice 1; printf %s \"\$CHOICE\" > \"\$2\"' _ \"$repo/bin/crucible\" \"$tty_out\"" /dev/null >/dev/null 2>&1 || true
  if [ "$(cat "$tty_out" 2>/dev/null || true)" = hold ]; then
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
