# Contract C-001: Repository groundwork

Status: Approved by operator
Date: 2026-11-07
Budget: one small PR, no trial-and-error loops, stop and report if stuck twice.

## Operator's words (verbatim, do not edit)

"Crucible is meant to be an os to install on a Linux machine (Ubuntu/debian base) that uses available FOSS to create virtual environments for ai agents to work in without affecting the base os and the users files. The user retains agency over what he or she decides to keep from the ai agent cell that did work for the user. Crucible would utilize grammar check style FOSS to catch sensitive info in prompts and offer suggestions for anonymizing or privatizing the information before it is sent to the ai agent/frontier model. All this work to try to preserve system integrity, document progress and collect analytics on ai agents in cells as they work, protect the users files and data, remove as many chances as possible for ai to corrupt data or weaken the system. Crucible is user protection that won't melt a 3 year old computer with no fancy graphics card."

"I think if it's doable as a package that would make it easier and more available for others to use." (Operator agreed: ship as a package.)

## Goal

Set up the repo's structure so that every future task has a home, and the operator's intent is preserved separately from any AI interpretation. Documentation only, no product code.

## Deliverables

1. `README.md`: replace with a short overview: one-paragraph description, the North Star line "Let AI do ambitious work in a disposable jail. Show the human exactly what came back. The human decides.", current status ("design stage, no working software yet"), and links to the files below.
2. `docs/intent/OPERATOR-INTENT.md`: copy the verbatim section above exactly, with date and the label "Operator's words. Only the operator edits this file."
3. `docs/decisions/DECISIONS.md`: an append-only log with this format per entry: ID, date, decision, reason, supersedes. Add D-001 "Ship as a Debian/Ubuntu package, not a separate OS; standalone OS is a possible later step," 2026-11-07, and D-002 "First user is the operator on their own machines, reached by phone over Tailscale," 2026-11-07.
4. `contracts/TEMPLATE.md`: blank contract template with sections: Status, Date, Budget, Operator's words (verbatim), Goal, Deliverables, Acceptance criteria, May touch, Must not touch.
5. `docs/reviews/README.md`: one paragraph saying review reports for each PR go here, named `R-<contract id>.md`.

## Acceptance criteria

- All five files exist at the exact paths above.
- The verbatim text in `OPERATOR-INTENT.md` is character-for-character identical to the verbatim section of this contract.
- No product code, scripts, dependencies, or CI config were added.
- No secrets, hostnames, IPs, or personal details appear anywhere.
- Work is on a branch named `c-001-groundwork`, with one PR to `main` whose description lists each criterion as pass, fail, or unknown.

## May touch

`README.md`, `docs/`, `contracts/TEMPLATE.md`

## Must not touch

`LICENSE`, this contract file, anything outside the paths above
