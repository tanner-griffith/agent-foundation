---
name: encode-correction
description: Turn a repeated agent mistake into something that prevents it. Use when a human corrects the same thing twice, a check keeps catching the same error, or someone asks to make sure a mistake never happens again.
---

# Encode a correction

1. **Evidence.** Name the mistake class and at least two real occurrences (commit, review comment, transcript, log). With only one, fix it and note it, unless it is serious (a false pass, data loss, a safety or privacy breach): then encode it now.
2. **Pick the highest level that works:**
   1. Design: make the mistake impossible (one source of truth, delete the old way).
   2. Type or schema: the bad state can't be written.
   3. Check: a script or lint whose error names the fix.
   4. Test: of behavior, not internals.
   5. Prose rule: only for judgment calls, since nothing fails when it is skipped.
3. **Fit.** Change only what this mistake needs; list other gaps you notice as open items. Before changing an interface, find every caller: new inputs are optional, or every caller changes in the same commit.
4. **Prove.** Run the new check against the real past mistake and show it fails, then show it passes on the fix and that existing tests still pass.
5. **Record.** A rule that belongs to one project or check is recorded by its check: the test name and the error message say it. Add nothing to always-loaded files for it. Only a rule from `AGENTS.md` itself gets a row in that file's table; if it was already there with nothing enforcing it, this is a repeat: move it up a level now. Remove rules whose mistake can no longer happen.

Report the class, the evidence, the level chosen, why a higher level didn't work, and the failing and passing output.
