---
name: classify-comments
description: Classify code comments in a diff or files as keep, delete, reshape or encode. Use when reviewing a change, cleaning up a file, or when asked about comments.
---

# Classify comments

Scope: the files or diff you were given; otherwise the current diff against the default branch.

A comment is **keep** only if it is one of:

- A license or legal header.
- A doc comment that defines a public API.
- An explanation of behavior forced by something outside the repo (vendor, platform, protocol, upstream bug), ideally with a link.
- A tool directive (formatter or linter ignore) where the rule is wrong for that line. If the rule protects correctness, fix the code instead.

Every other comment is one of:

- **Delete**: narrates the code, banners, commented-out code. For a TODO or "later", first move the work to an explicit task, then delete it.
- **Reshape**: explains a surprise in our own code. The fix is to remove the surprise (rename, extract, add a type or a test), then delete the comment.
- **Encode**: a "do not change X" warning. Propose a test or check that fails when X changes; ask before adding it.

Before judging a warning comment, read the code it guards and confirm the claim is true today. If you can't confirm a keep reason, it isn't a keep.

Report one line per comment: `file:line`, class, reason. By default, change nothing but deleting comments; list reshapes and encodings as proposals.
