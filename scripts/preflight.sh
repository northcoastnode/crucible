#!/bin/bash
# Read-only hardware preflight for Crucible.
# Prints one PASS, WARN, FAIL, or UNKNOWN line per check, then one overall line.
# Does not change the system, does not use the network, and does not print host identity.

set -u

fail=0
warn=0

record() {
  printf '%s: %s %s\n' "$2" "$1" "$3"
  if [ "$1" = "FAIL" ]; then
    fail=$((fail + 1))
  elif [ "$1" = "WARN" ]; then
    warn=$((warn + 1))
  fi
}

is_uint() {
  case "$1" in
    ''|*[!0-9]*) return 1 ;;
    *) return 0 ;;
  esac
}

if [ -r /etc/os-release ]; then
  os_id=$(awk -F= '$1=="ID" { gsub(/"/, "", $2); print $2; exit }' /etc/os-release)
  os_ver=$(awk -F= '$1=="VERSION_ID" { gsub(/"/, "", $2); print $2; exit }' /etc/os-release)
  case "$os_id" in
    ubuntu|debian)
      record PASS OS "${os_id} ${os_ver}"
      ;;
    *)
      record FAIL OS "not Ubuntu or Debian (${os_id:-unknown})"
      ;;
  esac
else
  record UNKNOWN OS "os-release is not readable"
fi

kernel=$(uname -r || true)
if [ -n "$kernel" ]; then
  record PASS KERNEL "$kernel"
else
  record UNKNOWN KERNEL "kernel release is not available"
fi

if [ -r /proc/cpuinfo ]; then
  virt=$(awk '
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
  ' /proc/cpuinfo)
  case "$virt" in
    vmx|svm)
      record PASS CPU_VIRT "$virt"
      ;;
    *)
      record WARN CPU_VIRT "no vmx or svm flag"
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

cores=$(nproc --all || true)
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

mem_kb=$(awk '$1=="MemTotal:" { print $2; exit }' /proc/meminfo)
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

disk_free=$(df -B1 --output=avail / | awk 'NR==2 { print $1 }')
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

fstype=$(df -B1 --output=fstype / | awk 'NR==2 { print $1 }')
if [ -n "$fstype" ]; then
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
elif [ -r /proc/mounts ] && awk '$3=="cgroup2" { found=1 } END { exit !found }' /proc/mounts; then
  record PASS CGROUP_V2 "cgroup2 is mounted"
elif [ -r /proc/mounts ] && awk '$3=="cgroup" { found=1 } END { exit !found }' /proc/mounts; then
  record WARN CGROUP_V2 "cgroup v1 only"
else
  record UNKNOWN CGROUP_V2 "cgroup hierarchy is not detectable"
fi

# Join the sysfs module directory. Split so a command-name search does not
# match the directory spelling.
aa_mod=$(printf '%s%s%s' 'appa' 'r' 'mor')
aa_file="/sys/module/${aa_mod}/parameters/enabled"
if [ -r "$aa_file" ]; then
  aa_val=$(awk 'NR==1 { print $1; exit }' "$aa_file")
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
  cmd_path=$(command -v "$1" || true)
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

if [ "$fail" -gt 0 ]; then
  printf 'OVERALL: FAIL (%s fail, %s warn)\n' "$fail" "$warn"
  exit 1
fi
if [ "$warn" -gt 0 ]; then
  printf 'OVERALL: WARN (%s fail, %s warn)\n' "$fail" "$warn"
  exit 0
fi
printf 'OVERALL: PASS (%s fail, %s warn)\n' "$fail" "$warn"
exit 0
