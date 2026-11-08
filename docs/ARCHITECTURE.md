# Crucible architecture

Design sketch only. Nothing on this page is built, installed, or verified.

This sketch follows the decisions log. Crucible is a Debian/Ubuntu package, not a separate OS. A standalone OS is a possible later step. The first user is the operator, on their own machines, reaching them from a phone and older laptops over Tailscale.

The picture below is so later contracts share one layout. Agents do work in disposable workspaces. The user sees what came back and decides what is kept. The machine this is aimed at is about three years old and has no GPU.

## 1. Components

**Controller.** The trusted core: systemd services, no AI. It starts and stops work, checks hashes, and appends the event log. Its allow or deny result is deterministic. It does not run a model, and it is not an always-on assistant.

**Cells / Embers.** Disposable workspaces for one piece of agent work. A workspace starts without the user's files, and may then receive only the read-only copies D-003 allows. When the work ends, the workspace is discarded. Nothing from it is kept unless the user says so.

**Privacy filter.** Local scanning of prompt text, plus anonymizing suggestions, before that text is sent to a model. The filter shows suggestions. The user edits and accepts the text. The filter does not send the prompt on by itself.

**Harvest and review.** The path for what the user chooses to keep. A workspace does not copy results onto the host. The user picks artifacts. Those artifacts are scanned and hashed, and only then may they be stored. Anything not chosen is dropped with the workspace.

**Record and analytics.** A SQLite event log of what agents did: which workspace, which task, what was approved, and what was discarded. The log stays on the user's machine. It is not remote telemetry.

**UI.** A local web UI on the machine, meant to be reachable over Tailscale, including from a phone or an older laptop. The user starts work, reads suggestions, and approves what comes back. The UI does not replace the controller's checks.

## 2. Trust boundaries

Only user-approved, hashed artifacts cross from a workspace to the host. Agents may get read-only copies of files the operator approves per task, never the originals. Inputs pass the privacy filter, and copies cannot link back to the host (no escaping symlinks or hard links). Agents do not change the base OS directly. This is D-003.

- Prompt text enters a workspace only after the privacy filter has shown its suggestions and the user has accepted the text.
- A result leaves a workspace only as an artifact the user selected. The controller stores it only when the artifact's hash is recorded and the user's approval is recorded.
- Approved inputs are read-only copies, not the originals. Symlinks and hard links that could point back at the host are rejected. The base OS is not writable from the workspace.
- Host identity, keys, and account sessions stay on the host. They are not part of the workspace by default.
- Egress from a workspace stays off unless the user approves a specific use. The controller would apply that limit. The agent would not.

The controller enforces these checks. The user decides what the work means.

## 3. Isolation tiers

Proposal, not a decision. Proposed by PM, not operator requirements.

- Light cells, for low-risk work: Incus system containers, or systemd-nspawn. This is the lower-overhead tier, for a machine with no GPU.
- KVM virtual machines, through libvirt, for running untrusted code. Heavier. Used when a light cell is not enough.

This page does not decide which tier a task uses.

## 4. Candidate FOSS

Every row has status "candidate, unverified". Tool choices in this table are proposals. Proposed by PM, not operator requirements. Nothing in this table is selected, installed, or tested.

| Component | Tool | Why | Status |
| --- | --- | --- | --- |
| Cells, heavier tier | libvirt/KVM | Run untrusted code in a virtual machine | candidate, unverified |
| Cells, lighter tier | Incus | System containers for low-risk work | candidate, unverified |
| Cell network boundary | nftables | Filter what a workspace can send or receive | candidate, unverified |
| Resource limits | cgroups v2 | Cap CPU and memory of a workspace | candidate, unverified |
| Confinement | AppArmor | Confine a workspace or a host service | candidate, unverified |
| Controller services | systemd | Start, stop, and supervise the trusted core | candidate, unverified |
| Host rollback | Btrfs snapshots (optional) | Snapshot the host if the operator wants that | candidate, unverified |
| Kept artifacts | Git | Candidate store for artifacts the user chose to keep | candidate, unverified |
| Event log | SQLite+FTS5 | Local log of agent actions, with search | candidate, unverified |
| Local search | ripgrep | Search text the user is reviewing | candidate, unverified |
| Privacy filter | Presidio | Candidate detector for sensitive strings in prompts | candidate, unverified |
| Privacy filter | spaCy | Candidate local language tooling for anonymizing suggestions | candidate, unverified |
| Harvest scan | Semgrep | Candidate static checks before an artifact is kept | candidate, unverified |
| Harvest scan | Gitleaks | Candidate scan for secrets in artifacts | candidate, unverified |
| Harvest scan | ClamAV | Candidate malware scan of artifacts | candidate, unverified |
| Remote reach | Tailscale Serve | Reach the local UI from the operator's phone | candidate, unverified |
| UI | Cockpit | UI candidate, or a reference for a smaller local web UI | candidate, unverified |

Presidio and spaCy are candidates for the privacy filter only. They are outside the controller. The controller stays deterministic and does not run a model. This sketch does not add an always-on model service.

## 5. Resource budget targets

Proposed by PM, not operator requirements. The numbers below, including the 300 MB controller RAM target, are proposals, not measurements. The machine they are aimed at, a laptop about three years old without a dedicated GPU, is recorded intent.

- Controller idle CPU: near zero while no workspace is running.
- Controller RAM: under 300 MB, excluding workspaces.
- No GPU, and no requirement for one.
- A workspace exists for a task and is removed afterward.

## 6. Open questions

1. For light cells, is the candidate Incus, systemd-nspawn, or either one depending on the task?
2. What makes a task low-risk enough for a light cell instead of a KVM virtual machine?
3. Is Cockpit the UI, or only a reference for a smaller local web UI?
4. Where would a privacy-filter candidate run so it stays outside the controller and inside the RAM target?
5. Which hash, and which manifest, should mark an artifact that is allowed to cross to the host?
6. How does the user approve that crossing from a phone over Tailscale?
7. Are optional Btrfs snapshots in the package, or out of scope until a later contract?
8. Which candidate tools belong in the package, and which would the operator install?

## Sketch

```mermaid
flowchart LR
  user[User]
  ui[Local UI]
  controller[Controller]
  privacy[Privacy filter]
  cell[Cell or Ember]
  harvest[Harvest and review]
  record[Record and analytics]
  user --> ui
  ui --> controller
  controller --> privacy
  privacy --> user
  controller --> cell
  cell --> harvest
  harvest --> user
  user --> controller
  controller --> record
```

The arrows are the intended conversations, not a running system. A result reaches the host only after the user approves it and a hash is recorded.
