# agent-foundation

A small, model-agnostic engineering foundation for working with coding agents. Develop the method once, use it in every environment, improve it from real work, and keep each environment's data to itself.

Three parts, never mixed:

- **Foundation** (this repo): generic rules, skills and checks. No names, employers, clients or credentials.
- **Instance** (one private repo per environment, made from `starter/`): who you are, your limits, your settings, and the one foundation release you approved.
- **Project**: its own `AGENTS.md`, tests and state. It needs neither of the others to be understood.

| File | What it is |
|---|---|
| `AGENTS.md`, `CLAUDE.md` | The working agreement; the second only imports the first. |
| `skills/` | `prune-docs`, `classify-comments`, `encode-correction`, `reframe` (SKILL.md format). |
| `upstream.txt` | Upstream skills we recommend, pinned to the commit we reviewed. |
| `check.sh` | Structural and privacy checks for any repo: `./check.sh path/to/repo`. |
| `release.sh` | Cuts a release: one commit of listed generic files, with no history and no author identity. |
| `instance.sh` | Creates an instance, checks what a machine runs, upgrades, rolls back. |
| `starter/` | The [chezmoi](https://www.chezmoi.io/) source a new instance starts from. |
| `*.test.sh` | Prove each of those fails on the mistake it exists for. |
| `NORTH-STAR.md`, `STATE.md`, `OBSERVATIONS.md`, `proof/` | Vision, current position, mistakes seen and agent acceptance proofs. Source repo only, not in releases. |
| `jail.sh`, `lanes/` | One adapter each for Claude, Codex and Gemini, in the sandbox the proofs run them in; and work records. Source repo only, not in releases. |

## Set up an environment

Needs git, bash 3.2 or later, and chezmoi; jq if you use Claude's own MCP servers. Between environments, move only the release artifact, a single file holding one commit and nothing else (`./release.sh vX.Y.Z --artifact <file>` when cutting it, `git bundle create <file> vX.Y.Z` later). Never hand over a clone of this source repo.

```sh
git clone -b v1.2.1 foundation-v1.2.1.bundle ~/Projects/agent-foundation
cd ~/Projects/agent-foundation
./instance.sh init ~/Projects/my-instance v1.2.1 my-instance   # applies nothing
```

1. `init` warns about each file or skill that applying would replace. Move anything you want to keep first.
2. In `my-instance`, write your own rules in `.chezmoitemplates/instance.md`, and set runtimes and paths in `.chezmoidata/instance.toml`. Commit.
3. `chezmoi -S ~/Projects/my-instance diff`, read it, then `apply`.
4. Run `./instance.sh capabilities`, review the list, save it all in the instance as `dot_config/agent-foundation/capabilities.lock`, commit and apply again.
5. `./instance.sh verify` prints one line per check, then the instance and release it found.

Two machines are aligned when `verify` passes on both and prints the same release commit. No data has to move to find out.

- **Upgrade or roll back:** get the release (`git fetch <file> 'refs/tags/*:refs/tags/*'`), then `./instance.sh upgrade <tag>`. It replaces or deletes a file only if it is byte-identical to a release's own copy, so your edits and your own skills stop it before anything changes. If the result is wrong it puts the old release back. If it is interrupted, run the same command again. It changes what your agents read, not this folder: run `git checkout <tag>` here to get that release's own scripts.
- **Add Gemini to an instance made before it was supported:** copy `.chezmoiignore`, `.chezmoiexternal.toml.tmpl` and `dot_gemini/` from `starter/` into the instance, keeping your own lines, add `"gemini"` to `runtimes`, commit, apply. If you already have a `~/.gemini/AGENTS.md` of your own, applying stops and says so; move it outside `~/.gemini` and apply again. It gets the shared rules only, because what it reads goes to Google. It also sees your own skills in `~/.agents/skills`. Before rolling back to a release without it (v1.1.3 or older) and using that release's `instance.sh`, take it out of `runtimes`, commit and apply. That leaves `~/.gemini/AGENTS.md` where it is, with the newer rules, so delete it or put your own back. With Gemini out of `runtimes`, nothing here touches that file.
- **Temp space:** scripts use `$TMPDIR`. Where `/tmp` is in memory (most systemd Linux), point it at `/var/tmp`, which is on disk and cleaned by the system; for Claude Code set `TMPDIR` and `CLAUDE_CODE_TMPDIR` under `env` in its user settings.
- **Another installer:** `verify` needs only git and `~/.config/agent-foundation/instance.conf`, so chezmoi can be replaced without changing what "aligned" means. With no `source=` line it says config was not checked.

What `verify` can't see:

- **Account level:** connectors, and skills or plugins synced from a signed-in account. Synced names are listed, their contents are not checked, and connectors are not listed at all. Files can't separate two environments that share one account; use separate accounts.
- **Project level:** a project's own instructions, settings and MCP servers belong to that project, including the ones Claude keeps per project in `~/.claude.json`.
- **Runtime internals:** `.trash` and other hidden folders a runtime manages inside its synced skills.
- **Tampering:** it finds drift and accidents, not someone determined to fool it.

## Improve it from real work

Lessons travel; the work they came from doesn't.

1. In the project, fix the problem and record it there.
2. If another project could hit it, restate it with nothing from the original: no names, code, data or logs. If it can't be understood that way, it stays local. In an employer or team environment, sharing even the restated lesson needs that environment's permission.
3. In this repo, use `encode-correction`: write the failing test first, with made-up data, then the fix.
4. Pass `./check.sh . && ./check.test.sh && ./instance.test.sh && ./release.test.sh`.
5. `./release.sh vX.Y.Z`, then upgrade one instance and use it before the others.

Once per source clone, run `git config core.hooksPath .githooks` (refuses commits that fail `check.sh`) and list private words one per line in `.git/info/private-terms`. That file stays local; without it the privacy check fails.

## Credits

License: Apache 2.0 (`LICENSE`). Third-party notices: `THIRD-PARTY.md`.

Ideas adapted, in our own words, from MIT-licensed work, compared against the commits named here:

- Van Clief, [icm-architect](https://github.com/RinDig/icm-architect) @ `8bc2f56`: one job, one folder and one check per stage. Compared, not copied.
- Matt Pocock, [mattpocock/skills](https://github.com/mattpocock/skills) @ `349eb10`: skills by pointer, writing for agents, the upstream list.
- Lauren Tan, [pstack](https://github.com/cursor/plugins/tree/37a77f767cd0a409a746e00bff005f6a9166d218/pstack) @ `37a77f7`: comment classification (`no-comments`, formerly `comment-sicko`), prose pruning (`no-prose`), fixing repeat mistakes in structure (`correct`), checking the real artifact (`principle-prove-it-works`), and `reframe`, whose body we keep word for word.

Why copies, not installs: pstack's skills are slash-only and ship as one 60-skill bundle tied to its own subagents. We need small skills any agent can pick up on its own, so we keep short adaptations. For `reframe` that means only a new description (upstream sets `disable-model-invocation`) and a short section on exploring versus delegated work. Re-compare against upstream before changing one.
