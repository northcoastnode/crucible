# Contract C-005: Privacy filter, rule-based pass 1

Status: APPROVED by operator 2026-11-09
Date: 2026-11-09
Budget: bin/crucible-scan, tests/c-005/, docs/C-005-SCAN.md. Hook wiring in bin/crucible is TODO until that file is on this branch.

## Operator's words (verbatim)

No verbatim operator text is stored in this repo (2026-11-08). This is an approved summary.

## Goal

The first deterministic pass of the grammar-check-style privacy filter. It flags sensitive information in text headed to a model and suggests anonymized wording. No AI or ML. NLP or Presidio is a later contract.

## Deliverables

The command is implemented in bin/crucible-scan.

`crucible scan <file|->` is a local, offline command. It reports each finding with line, column, category, and a suggested replacement.

Categories:

- Email addresses.
- Phone numbers.
- IPv4 and IPv6 addresses.
- MAC addresses.
- API keys and tokens. Reuse public gitleaks-style patterns and note their license. Proposed by PM, not operator requirements.
- Private key blocks.
- Home-directory paths that contain a username.
- Hostnames on `.local`, `.lan`, and a tailnet (`*.ts.net`).
- Credit-card-like numbers, checked with the Luhn algorithm.
- A user-editable custom term list at `~/.config/crucible/private-terms`. Its contents are never logged.

Suggestions are reversible placeholders such as `<EMAIL_1>` and `<HOST_2>`. That placeholder format is proposed by PM, not operator requirements. The mapping is kept only in memory, or in one mode `0600` file per task, and is never sent anywhere.

The operator accepts, edits, or overrides each finding. The default is to suggest, never to rewrite silently. The exit code is nonzero while any finding is unresolved, so the command can gate sending.

Integration plugs into the C-004 `privacy_filter` hook stub. The scan covers approved input copies (D-003) and prompts.

Logging uses SQLite. Proposed by PM, not operator requirements. A row records only the category, the count, and the user's action, never the matched text.

Resources: pure bash, awk, and grep, or the Python standard library. That choice is proposed by PM, not operator requirements. No daemon and zero idle cost. A 1 MB scan finishes in under 1 second on a 4-core laptop. That target is proposed by PM, not operator requirements.

Fixture samples, if any are shown, use only reserved examples: `alice@example.com`, `555-0100`, `192.0.2.1`, `2001:db8::1`, a documentation MAC, the test card `4111 1111 1111 1111`, and the placeholder username `alice`.

## Non-goals

NER or ML, network access, auto-send, and a UI.

## Acceptance criteria

- A fixture with one sample per category is fully detected.
- A clean fixture gives zero findings.
- Matched text never appears in logs.
- The mapping file is mode `0600` and is deleted at task end.
- shellcheck or pyflakes is clean.

## May touch

For the later implementation, once approved: `bin/crucible` (scan subcommand and hook wiring), a new `lib/` or `bin/crucible-scan` file, `tests/c-005/`, `docs/C-005-SCAN.md`.

## Must not touch

`docs/intent/`, `docs/decisions/`, `docs/ARCHITECTURE.md`, `LICENSE`.

## Open questions

- How strict should the defaults be?
- Where should the custom term list live?
