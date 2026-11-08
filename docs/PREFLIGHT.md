# Hardware preflight

`scripts/preflight.sh` reports whether a machine looks able to host Crucible. It is read-only. It does not install anything, does not change settings, does not raise privileges, and does not use the network. Its only output is the lines it prints.

## How to run

From the repository root:

```bash
bash scripts/preflight.sh
```

Stock Ubuntu or Debian already has what it uses: `bash`, `awk`, `df`, `nproc`, and `uname`.

Each check prints `PASS`, `WARN`, `FAIL`, or `UNKNOWN`. The last line is the overall verdict. The exit code is 0 when there is no `FAIL`, and 1 when any check is `FAIL`. `WARN` and `UNKNOWN` do not by themselves make the exit code 1.

The script does not print hostnames, usernames, addresses, or serial numbers. For a command check it prints `present` or `not present`, not the path.

## What each check means

- **OS.** Reads `ID` and `VERSION_ID` from `/etc/os-release`. `PASS` for Ubuntu or Debian, and prints that id and version. `FAIL` for any other id. `UNKNOWN` if the file is not readable.
- **KERNEL.** Prints `uname -r`. `PASS` when a release is returned. `UNKNOWN` otherwise. This check has no minimum version.
- **CPU_VIRT.** Looks for a `vmx` or `svm` flag in `/proc/cpuinfo`. `PASS` and prints which flag it found. `WARN` if neither flag is there. `UNKNOWN` if `cpuinfo` is not readable.
- **KVM_DEV.** `PASS` only when `/dev/kvm` exists and the current user can read and write it. `WARN` if it is missing or not accessible. The script does not load a module or change group membership.
- **CPU_CORES.** `nproc --all`. `FAIL` under 2 cores. `WARN` under 4 cores. `PASS` at 4 or more. "Under" means strictly less than.
- **RAM.** `MemTotal` from `/proc/meminfo`, compared as decimal GB (1 GB = 1000000000 bytes). `FAIL` under 4 GB. `WARN` under 8 GB. `PASS` at 8 GB or more.
- **DISK_FREE.** Free bytes on `/` from `df`, as decimal GB. `FAIL` under 15 GB. `WARN` under 40 GB. `PASS` at 40 GB or more. The device name is not printed.
- **FILESYSTEM.** Type of `/`. `PASS` with that type. When the type is `btrfs`, the line notes that Btrfs enables snapshots. Any other type is still `PASS`. `UNKNOWN` if the type cannot be read.
- **CGROUP_V2.** `PASS` when `/sys/fs/cgroup/cgroup.controllers` is readable, or a `cgroup2` mount is visible in `/proc/mounts`. `WARN` when only cgroup v1 is visible. `UNKNOWN` when neither can be detected.
- **APPARMOR.** Reads `/sys/module/apparmor/parameters/enabled` when that file is readable without elevated access. `PASS` when the flag is `Y`. `WARN` when it is `N`. `UNKNOWN` when it cannot be read. The script does not ask for higher privileges.
- **libvirt, incus, nft, tailscale.** Presence only, by that command name. `PASS` when `command -v` finds the name. `WARN` when it does not. This does not start a service.

## Read-only

The script writes nothing except its standard output. It does not create or edit files, does not change sysctl or service state, and does not contact the network. If a fact cannot be read without elevated access, the check is `UNKNOWN`.
