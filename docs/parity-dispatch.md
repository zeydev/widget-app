# Parity-loop delegate dispatch protocol

How eval batches (generation, revision, judging, finals scoring) are dispatched so stages finish fast without losing rigor. Added in cycle 18 after repeated delegate stalls and one rate-limit wipeout.

## Brief rules (every delegate)

1. The file write is the delegate's last action. No verification shells, no parse checks, no background commands: the coordinator verifies on disk. Ending a turn on a "verification running" note is the known stall trigger and is explicitly forbidden in the brief.
2. If a delegate cannot finish, it writes its best current JSON immediately instead of ending mid-work. A partial file the checker can judge beats a missing file.
3. Final message is exactly one line naming the written file (generation/revision) or the scores (judges/scorers). No progress notes as the final message.

## Launch rules

4. Launch in waves of 8 delegates, not 16, to halve peak rate-limit pressure on the mandated model. Disk-check between waves.
5. Pipeline per item where the stage allows it: judges for finished items launch while other items' last versions are still running; only genuinely blocked items wait.

## Coordinator rules

6. Disk-check after every few completions (file presence + parse), not only at stage end. Relaunch only missing or malformed files, immediately, with the current brief template. Never relaunch files that are present and parse.
7. Deterministic repairs are allowed for mechanical file damage only (e.g. truncating trailing bytes after a complete JSON document), verified by re-parse. Content defects get a fresh delegate, never a hand edit.
8. Checker + contact sheets run per stage in one shell batch; checker-invalid versions are excluded from judge pools and named in the cycle report. The next revision round starts from the latest checker-valid version of that chain.

## Why

Observed stall/failure modes, cycles 12-18: delegates ending turns on self-started verification commands (files unwritten), one full-batch rate-limit cooldown (16 simultaneous heavy sessions), Playwright screenshot crashes (retry the one command), one malformed JSON with trailing bytes (truncate repair). Quality is unchanged by this protocol: same briefs' craft instructions, same checker gates, same dual-judge ensemble and independent finals; only the stall triggers and idle waiting are removed.
