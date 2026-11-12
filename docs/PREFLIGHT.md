# Hardware preflight

`scripts/preflight.sh` reports whether a machine looks able to host Crucible. It is read-only. It does not install anything, does not change settings, does not raise privileges, and does not use the network. Its only output is the lines it prints.

## How to run

From the repository root:

```bash
bash scripts/preflight.sh
```

Stock Ubuntu or Debian already has what it uses: `bash`, `awk`, `df`, `nproc`, and `uname`.

Each check prints `PASS`, `WARN`, `FAIL`, or `UNKNOWN`. The last line is the overall verdict and includes the UNKNOWN count, for example `OVERALL: PASS (0 fail, 0 warn, 1 UNKNOWN)`. The exit code is 0 when there is no `FAIL`, and 1 when any check is `FAIL`. `WARN` and `UNKNOWN` do not by themselves make the exit code 1.

Commands the script runs discard their error output. If a read fails, the check is `UNKNOWN` and the line is a fixed message, not the error text.

The script does not print hostnames, usernames, addresses, or serial numbers. It does not print a raw OS string or the full kernel release. For a command check it prints `present` or `not present`, not the path.

## What each check means

- **OS.** Reads the distro family and version from `/etc/os-release`. `PASS` prints only `ubuntu` or `debian` and a numeric version such as `24.04`. It does not print other text from that file. `FAIL` if the family is neither, without printing the other name. `UNKNOWN` if the file cannot be read or the version is not a plain number.
- **KERNEL.** Prints only the major version, such as `major 6`. It does not print the full kernel string. `UNKNOWN` if that number is not available. This check has no minimum version.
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
