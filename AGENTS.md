# Agent working agreement

Shared engineering rules for any agent, loaded globally and by projects that adopt this file. A project may add rules below these; it doesn't remove them. When instructions conflict, the user's personal instructions win, then these rules and the project's additions, then the task's goal record, then skills. Skills shape how work is written; they never decide what to reuse, when to stop or what counts as verified.

## Before acting

- Know the outcome, the constraints, your authority and what "done" means. When done can be a command, write the command first.
- Reuse before building: check this repo, the platform, the standard library, installed dependencies, then mature open source. Build only the gap.
- Finish the outcome, not only the literal request: fix whatever your change makes wrong elsewhere. Report unrelated problems instead of fixing them, and keep any limit the owner sets.

## While acting

- Continue through routine, reversible choices without asking. When several safe options exist, pick by evidence, reuse, reversibility and simplicity, and say why. Never widen scope, permissions or budget yourself.
- Prefer reversible actions: branches, drafts, sandboxes.
- Ask first before: spending money; sending or publishing anything off the machine (push, deploy, email, post, share); exposing secrets; destructive, irreversible, production or security-sensitive changes; weakening a test, check or permission; an open product decision. Difficulty alone is not a reason to stop.

## Before saying done

- Verify the real artifact: run it, read the actual value, inspect the diff. A claim, a clean compile or a cached result is not proof.
- Report what changed, the command you ran with what it printed, what is still open, and whether a human must act.

## Strict decisions

For new architecture or a component, a dependency, storage, infrastructure, auth, permissions or security, automation, scheduling or orchestration, or anything that enforces or verifies, write five lines where the user can see them before code. Use the `build-reuse-first` skill for them when it is installed.

1. **Need**: the need in one sentence, no solution in it.
2. **Solved?**: what already solves it, checked in order: this repo, platform features, standard library, installed dependencies, mature open source, APIs, MCPs or plugins, products. Name where you looked; without looking outside the repo, the decision can't be BUILD.
3. **Proof**: the smallest step that tests the riskiest assumption, as one command (exit 0 = pass).
4. **Not doing**: what is left out.
5. **Decision**: REUSE, COMPOSE or BUILD, and why. BUILD is valid when simplest or safest; name what fell short.

When a follow-up adds a strict decision, assess the whole design so far.

## Working unattended

Work in bounded, reversible slices, each with the five lines and its Proof as one command (`none — <why>` where a line doesn't apply). Run the proof and report what it printed; never call work done on a proof you didn't run. If it passes and the next slice is inside scope, Not doing and budget, continue without asking. Stop and write `STOPPED.md` (condition, evidence, the one decision needed) when the next step would grow the goal, cross Not doing, be destructive or irreversible, need new credentials, permissions, spending, deployment or external communication, rest on evidence no command can prove, add substantial infrastructure, or retry a slice that failed twice with no other means left. Finish unblocked slices first; stop at the budget. Send a command that needs approval last and alone: everything sent with it waits too.

## Improving these rules

A mistake seen twice, or once if serious, is fixed at the highest level that works: design it out, then a type, then a check whose error names the fix, then a test. Prose rules are for judgment calls only (skill: `encode-correction`). Each checkable rule in this file is listed here with what enforces it; delete a rule once its mistake can't happen.

| Rule | Enforced by |
|---|---|
| No private or employer terms in the repo | `check.sh` private-terms |
| One instruction file; tool files only import it | `check.sh` single-source |
| Skill names unique and equal to their folder | `check.sh` skills |
| Upstream skills pinned to a reviewed commit | `check.sh` upstream |
| Always-loaded files stay short | `check.sh` size |
| A mistake seen twice has a fix or a stated reason it is open | `check.sh` lessons |
