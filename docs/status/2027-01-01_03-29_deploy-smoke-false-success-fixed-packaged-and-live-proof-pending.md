# Deploy smoke checks: false success fixed in source, packaged and live proof pending

**Scope — 2027-01-01 03:29 CET.** This report covers only the session that traced `deploy.sh` and `post-deploy-check.sh`. It uses the shell syntax checks, 31 exit-record checks, 109 deploy-pipeline assertions, standing-failure fixtures, 15 journal-capture assertions, and documentation link check observed in that session. No packaged Nix check, full flake walk, live smoke run, or live deployment was completed by this session. Snapshot: `4011e988f`.

## a) Fully done

- **Closed the caller-side false success.** Before the change, `deploy.sh` special-cased smoke exit `3` and could return `0` for an aborted check. The December 16 incident report already identified that distinction; the previous agents fixed the journal read that triggered the incident, but the deploy caller still could not distinguish an intentional advisory `1` from an unexpected `1`. This session implemented the missing distinction rather than rediscovering the incident.
- **Preserved existing deploy policy.** The full smoke check writes a caller-supplied receipt immediately before its intentional exit. Deploy accepts only `0:passed`, `1:advisory`, or `3:regression`. A missing, unreadable, or inconsistent receipt yields deploy exit `70` after the profile and boot-entry checks. An unanchored deployment still exits `14` first. The error tells the operator the switch already happened and points to rerunning verification without switching again.
- **Protected both sides of the contract.** The exit-record fixture executes the extracted deploy decision with controlled child outcomes, including a false `0`, unexpected `1` and `3`, interruption, and a removed receipt. The standing-failure fixture runs the real smoke summary block and inspects all three receipt values. The existing deploy-pipeline fixture caught a regression in the test seam: it expected a literal `exit 3` after the anchor check. Preserving that explicit branch restored all 109 assertions; the exit-record harness was then updated to accommodate the longer branch.
- **Updated the historical finding.** The December 16 report now records the source-level fix without claiming a live deploy. The auto-commit daemon carried the script changes across `5a26c5d`, `e6b32db`, and `4011e98`. The middle commit also contains a concurrent `scripts/verify-deployment.sh` edit; that edit is not this session's work. No manual commit or push was made.

## b) Partially done

- **Source verification is green; delivering-layer verification is open.** Shell fixtures used real script blocks but did not prove that the packaged `nix run .#post-deploy-check` app transports the receipt path across the process boundary, or that its closure contains every command on the new path. No broken packaging was observed; it was not tested.
- **Operator diagnosis is improved, not complete.** An aborted child no longer looks like an advisory and the wrapper prints the child status. It still does not identify the last completed section or the line that aborted. `70` is also used for an unfinished deploy log, so automation must currently read the message to distinguish those cases.
- **The existing historical warning was annotated, not promoted into the operational runbook.** The behavior belongs in the deploy exit-code documentation once the packaged seam is proven.

## c) Not started

- Building the named Nix checks for deploy exit recording and standing smoke failures.
- Running the packaged app through an isolated parent-to-child receipt test, without switching the host or touching the live smoke baseline.
- Deliberate fault injection against the combined producer and consumer, including failure after printing the summary, receipt-write failure, receipt setup failure, and anchor-exit precedence while the smoke check is incomplete.
- A real deploy, a post-switch host verdict for this change, and any changes to how known baseline failures are treated.

## d) Totally fucked up

1. **I called the last checklist item “Verify the production path” and marked it complete without verifying the packaged app.** The final answer correctly said no live deploy ran, but it omitted the separate packaging gap. This is the biggest error in the closeout: source tests are not proof of the delivering layer.
2. **I changed the implementation before preserving an executable red baseline.** The historical incident and old branch establish the mechanism, but I did not run the new fixture against the old implementation or preserve a planted-defect result. The subsequent green fixture does not replace that before-and-after evidence.
3. **I shipped the caller and producer edits in separate tool calls.** The shared tree briefly held a caller that required a receipt before the producer could write one. A deploy from that transient state would have reported `70`; none was observed. Future changes to both ends of a process contract belong in one atomic batch.
4. **I ran one pipeline fixture through `tail` without binding the command's status.** Its output clearly showed the one failed assertion and I investigated it, but the invocation was a bad verification pattern. The output and exit status should be captured together from the start.
5. **The first search was wider than the eventual task.** The session-start probe provided context, but the broad queue and unrelated service failures contributed nothing to this fix. The productive evidence was the old incident report, the deploy tail, and the smoke summary. This report does not turn the initial survey into a project-wide audit.

## e) What we should improve

- **Test the boundary that failed.** Keep producer and consumer fixtures for quick diagnosis, but add one packaged proof where the parent invokes a real child through the same wrapper that deploy uses. Test interruption and deliberate outcomes on the same seam.
- **Treat completion as a protocol, not a log pattern.** A progress line, summary heading, or child exit code alone is insufficient. Pair a completed verdict with its exit status and keep the evidence separate from output that may be truncated.
- **Make regressions fail unmistakably.** Establish the old-path failure before changing code, then mutate one contract rule at a time and assert that the fixture rejects the intended failure, not just any nonzero result.
- **Keep exits and operator actions separate.** A host that switched but could not be verified is not a host whose deploy was refused before switching. Recovery should not send the operator into an unnecessary second deployment.
- **Make status vocabulary match the proof.** Use “source-tested,” “package-tested,” and “live-verified” as distinct states. Do not mark the last two done by inference from the first.

## f) Prioritized next work

These are follow-up candidates, deliberately not harvested into the dispatch queue in this report-only turn. The owner asked to stop after reporting; no follow-up work is armed.

1. **Build the two named Nix checks.** Run `deploy-exit-record-selftest` and `post-deploy-standing-fails-selftest` from a fixed revision and record each result independently of a full flake walk.
2. **Prove the packaged receipt handoff without a switch.** Exercise a scratch parent and the production app wrapper, with scratch state, and verify both the verdict bytes and the child exit status.
3. **Demonstrate the old failure and pin a negative leg.** In an isolated fixture, restore the former permissive behavior and show that an aborted `1` goes green there and fails under the current contract. Verify the fixture fails for the intended assertion.
4. **Test anchor precedence directly.** Drive incomplete smoke and a bad boot/profile anchor together; assert the real decision is `14`, not `70`. The existing ordering check is useful but not the combined behavioral proof.
5. **Test receipt I/O failures.** Add deterministic cases for failure to allocate the receipt and failure to write it after the summary. Confirm the deploy neither claims success nor skips anchor verification.
6. **Verify output and cleanup under interruption.** Confirm which evidence survives a killed child and a killed parent, and that no stale receipt can influence the next deploy.
7. **Check automation that interprets deploy exit codes.** Ensure post-switch verification failures stop automated reruns and retain the correct recovery action. Document an exit-code split only if a real consumer needs it.
8. **Improve abort diagnostics.** Report the last completed section or shell line without exposing command arguments or adding noise to the advisory path.
9. **Update the operator runbook after packaged proof.** Document `0`, `3`, `14`, and incomplete `70`, with the standalone verification command and its limits.
10. **Observe the next authorized deployment.** Read the actual smoke outcome and final deploy record alongside the profile and boot-entry anchors. Do not switch a system solely to turn this report green unless the owner wants that.

## g) Owner question

1. Once the packaged checks pass, should live confirmation wait for the next routine evo-x2 deployment, or should this verification fix get a dedicated deployment window?
