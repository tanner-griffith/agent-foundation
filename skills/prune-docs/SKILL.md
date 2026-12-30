---
name: prune-docs
description: Shrink agent-facing Markdown (AGENTS.md, CLAUDE.md, skills, docs) to what earns its place. Use when asked to prune, trim or audit instructions, or when an instruction file grows past its size limit.
---

# Prune docs

Every always-loaded line costs attention in every session. Keep only what an agent can't get from the code, the tools or a check.

1. List the files in scope with their line counts.
2. Sort each claim, not each file, into one bucket:
   - **Restates**: repeats code, config, a script or an existing check. Delete it.
   - **Duplicate or stale**: says what another line says, or names something that no longer exists. Keep one current copy.
   - **Enforceable**: a machine could check it. Write the check, show it failing on a real violation, then delete the prose. If you can't write the check now, keep the prose and list it as open.
   - **Judgment**: needs a call no check can make. Keep it as one plain sentence; move it into an on-demand skill if it applies only to some tasks.
3. Never delete a safety, security or approval rule unless a working check replaces it.
4. Report lines before and after per file, each new check with its failing and passing output, and any kept prose you were unsure about.

For disputed text, the stronger test is an ablation: run the same real task with and without it in fresh sessions, grade the results blind, and keep the text only if it measurably helps.
