#!/bin/bash
# shellcheck disable=SC2016 # awk programs stay single-quoted so the shell does not expand them
# Read-only hardware preflight for Crucible.
# One PASS, WARN, FAIL, or UNKNOWN line per check, then one overall line.
# Does not change the system, does not use the network, and does not print host identity.
# Child commands discard their error stream. A failed read becomes UNKNOWN with a fixed message.

set -u
set -o pipefail

fail=0
warn=0
unknown=0

record() {
  printf '%s: %s %s\n' "$2" "$1" "$3"
  case "$1" in
    FAIL) fail=$((fail + 1)) ;;
    WARN) warn=$((warn + 1)) ;;
    UNKNOWN) unknown=$((unknown + 1)) ;;
  esac
}

quiet() {
  "$@" 2>/dev/null
}

is_uint() {
  case "$1" in
    ''|*[!0-9]*) return 1 ;;
    *) return 0 ;;
  esac
}

is_plain_version() {
  case "$1" in
    ''|*[!0-9.]*) return 1 ;;
    .*|*.) return 1 ;;
    *..*) return 1 ;;
    *.*) return 0 ;;
    [0-9]*) return 0 ;;
    *) return 1 ;;
  esac
}

is_token() {
  case "$1" in
    ''|*[!A-Za-z0-9]*) return 1 ;;
    *) return 0 ;;
  esac
}

if [ ! -r /etc/os-release ]; then
  record UNKNOWN OS "os-release is not readable"
else
  os_id=$(quiet awk -F= '$1=="ID" { gsub(/"/, "", $2); print $2; exit }' /etc/os-release) || os_id=
  os_ver=$(quiet awk -F= '$1=="VERSION_ID" { gsub(/"/, "", $2); print $2; exit }' /etc/os-release) || os_ver=
  case "$os_id" in
    ubuntu|debian)
      if is_plain_version "$os_ver"; then
        record PASS OS "${os_id} ${os_ver}"
      else
        record UNKNOWN OS "version is not a plain number"
      fi
      ;;
    '')
      record UNKNOWN OS "distro family is not available"
      ;;
    *)
      record FAIL OS "not Ubuntu or Debian"
      ;;
  esac
fi

kernel_major=$(quiet uname -r | quiet awk -F. 'NR==1 && $1 ~ /^[0-9]+$/ { print $1; exit }') || kernel_major=
if is_uint "$kernel_major"; then
  record PASS KERNEL "major ${kernel_major}"
else
  record UNKNOWN KERNEL "major version is not available"
fi

if [ -r /proc/cpuinfo ]; then
  virt=$(quiet awk '
    $1 == "flags" {
      for (i = 1; i <= NF; i++) {
        if ($i == "vmx") vmx = 1
        if ($i == "svm") svm = 1
      }
    }
    END {
      if (vmx) { print "vmx"; exit 0 }
      if (svm) { print "svm"; exit 0 }
      print "none"
    }
  ' /proc/cpuinfo) || virt=
  case "$virt" in
    vmx|svm)
      record PASS CPU_VIRT "$virt"
      ;;
    none)
      record WARN CPU_VIRT "no vmx or svm flag"
      ;;
    *)
      record UNKNOWN CPU_VIRT "cpu flags are not available"
      ;;
  esac
else
  record UNKNOWN CPU_VIRT "cpuinfo is not readable"
fi

if [ -e /dev/kvm ]; then
  if [ -r /dev/kvm ] && [ -w /dev/kvm ]; then
    record PASS KVM_DEV "exists and is accessible to the current user"
  else
    record WARN KVM_DEV "exists but is not accessible to the current user"
  fi
else
  record WARN KVM_DEV "does not exist"
fi

cores=$(quiet nproc --all) || cores=
if is_uint "$cores"; then
  if [ "$cores" -lt 2 ]; then
    record FAIL CPU_CORES "${cores} (under 2)"
  elif [ "$cores" -lt 4 ]; then
    record WARN CPU_CORES "${cores} (under 4)"
  else
    record PASS CPU_CORES "$cores"
  fi
else
  record UNKNOWN CPU_CORES "core count is not available"
fi

mem_kb=$(quiet awk '$1=="MemTotal:" { print $2; exit }' /proc/meminfo) || mem_kb=
if is_uint "$mem_kb"; then
  mem_bytes=$((mem_kb * 1024))
  mem_gb=$((mem_bytes / 1000000000))
  mem_tenth=$((mem_bytes % 1000000000 / 100000000))
  mem_show="${mem_gb}.${mem_tenth} GB"
  if [ "$mem_bytes" -lt 4000000000 ]; then
    record FAIL RAM "${mem_show} (under 4 GB)"
  elif [ "$mem_bytes" -lt 8000000000 ]; then
    record WARN RAM "${mem_show} (under 8 GB)"
  else
    record PASS RAM "$mem_show"
  fi
else
  record UNKNOWN RAM "MemTotal is not readable"
fi

disk_free=$(quiet df -B1 --output=avail / | quiet awk 'NR==2 { print $1 }') || disk_free=
if is_uint "$disk_free"; then
  disk_gb=$((disk_free / 1000000000))
  disk_tenth=$((disk_free % 1000000000 / 100000000))
  disk_show="${disk_gb}.${disk_tenth} GB free"
  if [ "$disk_free" -lt 15000000000 ]; then
    record FAIL DISK_FREE "${disk_show} (under 15 GB)"
  elif [ "$disk_free" -lt 40000000000 ]; then
    record WARN DISK_FREE "${disk_show} (under 40 GB)"
  else
    record PASS DISK_FREE "$disk_show"
  fi
else
  record UNKNOWN DISK_FREE "free space on / is not available"
fi

fstype=$(quiet df -B1 --output=fstype / | quiet awk 'NR==2 { print $1 }') || fstype=
if is_token "$fstype"; then
  case "$fstype" in
    btrfs)
      record PASS FILESYSTEM "btrfs (Btrfs enables snapshots)"
      ;;
    *)
      record PASS FILESYSTEM "$fstype"
      ;;
  esac
else
  record UNKNOWN FILESYSTEM "filesystem type of / is not available"
fi

if [ -r /sys/fs/cgroup/cgroup.controllers ]; then
  record PASS CGROUP_V2 "cgroup.controllers is present"
elif [ -r /proc/mounts ] && quiet awk '$3=="cgroup2" { found=1 } END { exit !found }' /proc/mounts; then
  record PASS CGROUP_V2 "cgroup2 is mounted"
elif [ -r /proc/mounts ] && quiet awk '$3=="cgroup" { found=1 } END { exit !found }' /proc/mounts; then
  record WARN CGROUP_V2 "cgroup v1 only"
else
  record UNKNOWN CGROUP_V2 "cgroup hierarchy is not detectable"
fi

aa_file=/sys/module/apparmor/parameters/enabled
if [ -r "$aa_file" ]; then
  aa_val=$(quiet awk 'NR==1 { print $1; exit }' "$aa_file") || aa_val=
  case "$aa_val" in
    Y)
      record PASS APPARMOR "enabled"
      ;;
    N)
      record WARN APPARMOR "not enabled"
      ;;
    *)
      record UNKNOWN APPARMOR "enabled flag is not Y or N"
      ;;
  esac
else
  record UNKNOWN APPARMOR "not detectable without elevated access"
fi

check_cmd() {
  cmd_path=$(quiet command -v "$1") || cmd_path=
  if [ -n "$cmd_path" ]; then
    record PASS "$1" "present"
  else
    record WARN "$1" "not present"
  fi
}

check_cmd libvirt
check_cmd incus
check_cmd nft
check_cmd tailscale

printf 'OVERALL: '
if [ "$fail" -gt 0 ]; then
  printf 'FAIL (%s fail, %s warn, %s UNKNOWN)\n' "$fail" "$warn" "$unknown"
  exit 1
fi
if [ "$warn" -gt 0 ]; then
  printf 'WARN (%s fail, %s warn, %s UNKNOWN)\n' "$fail" "$warn" "$unknown"
  exit 0
fi
printf 'PASS (%s fail, %s warn, %s UNKNOWN)\n' "$fail" "$warn" "$unknown"
exit 0
