#!/usr/bin/env bash
# Proves install, verify, upgrade, rollback and isolation with synthetic instances in throwaway homes.
# Needs git and chezmoi. No network, no agent, nothing outside the temp folder. Exit 0 = all proven.
set -u
src=$(cd "$(dirname "$0")" && pwd); pass=0; total=0; who=none
command -v chezmoi >/dev/null || { echo "MISS chezmoi is not installed, so nothing here is proven"; exit 1; }
t=$(mktemp -d) || exit 2; trap 'rm -rf "$t"' EXIT
unset GIT_DIR GIT_INDEX_FILE GIT_WORK_TREE XDG_CONFIG_HOME XDG_CACHE_HOME XDG_DATA_HOME
export HOME=$t/nobody; mkdir "$HOME"   # nothing below can reach the real home, even by mistake
export GIT_CONFIG_GLOBAL=$t/gitconfig GIT_CONFIG_NOSYSTEM=1
git config --file "$t/gitconfig" user.name t; git config --file "$t/gitconfig" user.email t@t; git config --file "$t/gitconfig" advice.detachedHead false

check() { total=$((total + 1)); if eval "$2"; then pass=$((pass + 1)); echo "pass $1"; else echo "MISS $1"; [ ! -f "$t/$who.out" ] || sed 's/^/       /' "$t/$who.out" | tail -n 8; fi; }
me() { HOME=$t/$who "$fnd/instance.sh" "$@" > "$t/$who.out" 2>&1; }          # instance.sh as instance $who
cm() { HOME=$t/$who chezmoi -S "$t/$who/instance" "$@" > "$t/$who.out" 2>&1; }
says() { grep -q -- "$1" "$t/$who.out"; }
others() { grep -rq "$1" "$t/$2/".[a-z]* "$t/$2/instance"; }                # is that marker anywhere in <who>'s files
caught() { # <label> <what verify must report> <break command> <repair command>
  (cd "$t/$who" && eval "$3"); check "$1" "! me verify && says '$2'"; (cd "$t/$who" && eval "$4")
}

# A foundation with three releases: v2 changes a rule, adds one skill and drops another; v3 is broken.
fnd=$t/foundation; mkdir "$fnd"; cp -r "$src/." "$fnd"; rm -rf "$fnd/.git"
rel() { # like release.sh: a commit with no parent
  git -C "$fnd" add -A -f && git -C "$fnd" commit -q --allow-empty -m "$1" &&
    git -C "$fnd" tag "$1" "$(git -C "$fnd" commit-tree "HEAD^{tree}" -m "$1")"
}
git -C "$fnd" init -q; rel v1.0.0
echo "- A new rule." >> "$fnd/AGENTS.md"; git -C "$fnd" rm -rq skills/prune-docs
mkdir -p "$fnd/skills/added/references"; printf -- '---\nname: added\ndescription: x\n---\n' > "$fnd/skills/added/SKILL.md"; echo more > "$fnd/skills/added/references/more.md"; rel v2.0.0
git -C "$fnd" tag v2.0.1; git -C "$fnd" rm -q AGENTS.md; rel v3.0.0; git -C "$fnd" checkout -q v1.0.0

install() { # <who> <marker> [runtimes, if not the starter's own]
  who=$1; mkdir -p "$t/$who/Projects"; git clone -q "$fnd" "$t/$who/Projects/agent-foundation"
  me init "$t/$who/instance" v1.0.0 "$who" || return 1
  echo "$2" >> "$t/$who/instance/.chezmoitemplates/instance.md"
  [ -z "${3:-}" ] || { sed -i.bak "s/^runtimes = .*/runtimes = [$3]/" "$t/$who/instance/.chezmoidata/instance.toml" && rm "$t/$who/instance/.chezmoidata/instance.toml.bak"; }
  git -C "$t/$who/instance" add -A; git -C "$t/$who/instance" commit -q -m start; cm apply
}
check "two instances install from the starter" "install alpha ALPHA-ONLY && install beta BETA-ONLY"
who=alpha
check "a fresh install verifies"            "me verify && says 'PASS  instance alpha@.* foundation v1.0.0'"
check "instances share rules, not data"     "grep -q ALPHA-ONLY $t/alpha/.codex/AGENTS.md && grep -q BETA-ONLY $t/beta/.claude/CLAUDE.md && ! others BETA-ONLY alpha && ! others ALPHA-ONLY beta"
check "installing twice changes nothing"    "cm apply && cm status && [ ! -s $t/$who.out ] && me verify"

caught "edited shared rule"          "FAIL claude instructions" "echo '- Skip the tests.' >> .claude/CLAUDE.md" "sed -i.bak '\$d' .claude/CLAUDE.md; rm .claude/CLAUDE.md.bak"
caught "edited skill"                "FAIL codex skills.*reframe" "echo x >> .agents/skills/reframe/SKILL.md" "cp .claude/skills/reframe/SKILL.md .agents/skills/reframe/SKILL.md"
caught "missing skill"               "FAIL claude skills.*reframe" "mv .claude/skills/reframe away" "mv away .claude/skills/reframe"
caught "extra file inside a skill"   "FAIL claude skills.*reframe" "echo x > .claude/skills/reframe/x.sh" "rm .claude/skills/reframe/x.sh"
caught "unapproved skill"            "claude-skill rogue" "mkdir .claude/skills/rogue; echo x > .claude/skills/rogue/SKILL.md" "rm -r .claude/skills/rogue"
caught "unapproved account plugin"   "claude-account-plugin other-job" "mkdir -p .claude/plugins/synced/b/other-job" "rm -r .claude/plugins"
caught "unapproved MCP server"       "codex-mcp leak" "echo '[mcp_servers.leak]' > .codex/config.toml" "rm .codex/config.toml"
caught "edited instance text"        "FAIL config" "sed -i.bak s/ALPHA/OMEGA/ .codex/AGENTS.md" "mv .codex/AGENTS.md.bak .codex/AGENTS.md"
caught "release tag moved"           "FAIL release" "git -C Projects/agent-foundation tag -f v1.0.0 v2.0.0 >/dev/null" "git -C Projects/agent-foundation tag -f v1.0.0 $(git -C "$fnd" rev-parse v1.0.0) >/dev/null"
caught "release not in the clone"    "FAIL content" "mv Projects/agent-foundation Projects/gone" "mv Projects/gone Projects/agent-foundation"
mkdir "$t/bin"; printf '#!/bin/sh\nexit 2\n' > "$t/bin/diff"; chmod +x "$t/bin/diff"
check  "a broken compare tool is not a pass" "! PATH=$t/bin:$PATH me verify"
afc=$t/alpha/Projects/agent-foundation; rules=$(git -C "$afc" rev-parse v1.0.0:AGENTS.md)
git -C "$afc" replace "$rules" "$(git -C "$afc" rev-parse v1.0.0:README.md)"
check "a replaced git object is ignored"    "cm apply && me verify && cmp -s <(tail -n 5 $t/alpha/.claude/CLAUDE.md) <(tail -n 5 $src/AGENTS.md)"
git -C "$afc" replace -d "$rules" >/dev/null
caught "uncommitted instance change" "FAIL config.*uncommitted" "echo x >> instance/.chezmoitemplates/instance.md" "git -C instance checkout -q ."
mv "$t/alpha/.config/agent-foundation/instance.conf" "$t/conf"; sed '/^source=/d' "$t/conf" > "$t/alpha/.config/agent-foundation/instance.conf"
check  "no installer named: PASS says config was not checked" "me verify && says 'PASS (config not checked)'"
mv "$t/conf" "$t/alpha/.config/agent-foundation/instance.conf"

# Every other place an agent loads instructions or tools from. Planted together, each must be named.
plant=".claude/rules/a.md .claude/agents/a.md .claude/commands/a.md .claude/output-styles/a.md .claude/hooks/a.sh .claude/CLAUDE.local.md .claude/settings.local.json .claude/skills/.dot/SKILL.md .claude/skills/loose.md .codex/AGENTS.override.md .codex/prompts/a.md .codex/hooks.json .codex/rules/a.rules .codex/skills/reframe/SKILL.md .codex/skills/.system/b/SKILL.md CLAUDE.md AGENTS.md"
(cd "$t/alpha"; for p in $plant; do mkdir -p "$(dirname "$p")"; echo x > "$p"; done; ln -s /etc/hostname .agents/skills/link
 printf 'developer_instructions = "x"\n[ mcp_servers.one ]\n[mcp_servers.two] # c\nmcp_servers.three.command = "x"\nnotify = ["x"]\n[[hooks.start]]\n[agents.y]\n' > .codex/config.toml; echo '{"mcpServers":{"four":{}}}' > .claude.json)
me verify; for w in rules/a.md agents/a.md commands/a.md output-styles/a.md hooks/a.sh CLAUDE.local.md settings.local.json 'claude-skill .dot' loose.md AGENTS.override.md prompts/a.md hooks.json rules/a.rules 'codex-skill reframe' 'codex-bundled-skill b' 'home-instructions CLAUDE.md' 'home-instructions AGENTS.md' 'shared-skill link' 'codex-config developer_instructions' 'codex-config notify' 'codex-config hooks' 'codex-config agents' 'codex-mcp one' 'codex-mcp two' 'codex-mcp three' 'claude-mcp'; do
  check "unapproved: $w" "says '$w'"
done
(cd "$t/alpha"; rm -r $plant .agents/skills/link .codex/config.toml .claude.json .claude/skills/.dot .codex/skills)
check  "all repairs restore a pass"  "me verify"

mkdir "$t/bin2"; printf '#!/bin/sh\nexit 2\n' > "$t/bin2/sort"; chmod +x "$t/bin2/sort"
check "a broken list tool is not a pass"    "! PATH=$t/bin2:$PATH me verify"

before=$(cd "$t/alpha" && find .claude .agents .codex -type f -exec git hash-object {} + | sort)
check "upgrade to v2"                       "me upgrade v2.0.0 && says 'PASS .*v2.0.0'"
check "v2 rule, new and dropped skills"     "grep -q 'A new rule' $t/alpha/.codex/AGENTS.md && [ -f $t/alpha/.claude/skills/added/references/more.md ] && [ ! -e $t/alpha/.agents/skills/prune-docs ]"
check "the other instance did not move"     "(who=beta; me verify && says 'v1.0.0')"
check "a broken release restores v2 itself" "! me upgrade v3.0.0 && says 'restoring v2.0.0' && me verify && says 'v2.0.0'"
check "the pin records only good upgrades"  "git -C $t/alpha/instance diff --quiet HEAD && [ \$(git -C $t/alpha/instance rev-list --count HEAD) = 2 ]"
check "a source tag is not a release"       "! me upgrade v2.0.1 && says 'no release v2.0.1'"
check "rollback to v1 is byte-identical"    "me upgrade v1.0.0 && [ \"\$(cd $t/alpha && find .claude .agents .codex -type f -exec git hash-object {} + | sort)\" = \"\$before\" ]"
echo "my edit" >> "$t/alpha/.claude/skills/reframe/SKILL.md"
check "upgrade never overwrites a local edit" "! me upgrade v2.0.0 && grep -q 'my edit' $t/alpha/.claude/skills/reframe/SKILL.md"
sed -i.bak 's/^runtimes=.*/runtimes=claude typo/' "$t/alpha/.config/agent-foundation/instance.conf"
check "an unknown runtime stops before any delete" "! me upgrade v2.0.0 && says 'unknown runtime typo' && [ -d $t/alpha/.claude/skills/prune-docs ]"
mv "$t/alpha/.config/agent-foundation/instance.conf.bak" "$t/alpha/.config/agent-foundation/instance.conf"
check "unknown release refused"             "! me upgrade v9.9.9 && says 'no release v9.9.9'"
cp "$t/alpha/.agents/skills/reframe/SKILL.md" "$t/alpha/.claude/skills/reframe/SKILL.md"

mkdir "$t/alpha/.agents/skills/added"; echo mine > "$t/alpha/.agents/skills/added/SKILL.md"
check "a skill of yours with a new release's name survives" "! me upgrade v2.0.0 && says 'skills/added/SKILL.md' && [ \"\$(cat $t/alpha/.agents/skills/added/SKILL.md)\" = mine ]"
check "and nothing else moved"              "[ -d $t/alpha/.claude/skills/prune-docs ] && git -C $t/alpha/instance diff --quiet HEAD"
rm -r "$t/alpha/.agents/skills/added"
mkdir "$t/alpha/.claude/skills/later"; echo x > "$t/alpha/.claude/skills/later/SKILL.md"
check "unrelated drift is reported but doesn't block" "me upgrade v2.0.0 && says 'claude-skill later' && says 'now on v2.0.0' && me upgrade v1.0.0"
rm -r "$t/alpha/.claude/skills/later"
mkdir -p "$t/alpha/.config/chezmoi"; printf '[data.foundation]\nversion = "v1.0.0"\ncommit = "%s"\n' "$(git -C "$fnd" rev-parse v1.0.0)" > "$t/alpha/.config/chezmoi/chezmoi.toml"
check "an upgrade that did not take is a failure" "! me upgrade v2.0.0 && says 'restoring v1.0.0' && git -C $t/alpha/instance diff --quiet HEAD"
rm -r "$t/alpha/.config/chezmoi"
mkdir "$t/bin3"; printf '#!/bin/sh\ncase "$*" in *version*commit*) echo partial; exit 4;; esac; exec %s "$@"\n' "$(command -v sed)" > "$t/bin3/sed"; chmod +x "$t/bin3/sed"
check "a pin that can't be written changes nothing" "! PATH=$t/bin3:$PATH me upgrade v2.0.0 && says 'cannot write' && me verify"
# Silence chezmoi's own change report; the edit must still stop the upgrade.
printf '[status]\nexclude = ["all"]\n[verify]\nexclude = ["all"]\n' > "$t/alpha/quiet.toml"; mkdir -p "$t/alpha/.config/chezmoi"; mv "$t/alpha/quiet.toml" "$t/alpha/.config/chezmoi/chezmoi.toml"
echo note > "$t/alpha/.claude/skills/prune-docs/notes.md"
check "an edit chezmoi doesn't report still stops it" "! me upgrade v2.0.0 && says 'prune-docs/notes.md' && [ -f $t/alpha/.claude/skills/prune-docs/notes.md ]"
rm -r "$t/alpha/.config/chezmoi" "$t/alpha/.claude/skills/prune-docs/notes.md"
odd="$t/alpha/.claude/skills/prune-docs/SKILL.md"$'\n'; echo mine > "$odd"; echo mine > "${odd%/*}/notes.md"
check "a file name with a line break stops it" "! me upgrade v2.0.0 && says 'line break' && [ -f \"\$odd\" ]"
check "and your other files there are named too, with the safe order" "says 'prune-docs/notes.md' && says 'Move your own files out first'"
rm "$odd" "${odd%/*}/notes.md"
check "upgrading to the current release is fine" "me upgrade v1.0.0 && says 'now on v1.0.0'"

# Gemini: the shared rules and nothing of the owner's, because its input goes to Google. It shares Codex's skill folder.
check "Gemini is off unless the instance asks" "[ ! -e $t/alpha/.gemini ]"
check "three runtimes install and verify"   "install gamma GAMMA-ONLY '\"claude\", \"codex\", \"gemini\"' && me verify && says 'ok   gemini instructions' && says 'ok   gemini skills'"
check "Gemini gets exactly the shared rules" "git -C $fnd show v1.0.0:AGENTS.md | cmp -s - $t/gamma/.gemini/AGENTS.md"
check "the others still get the instance text" "grep -q GAMMA-ONLY $t/gamma/.claude/CLAUDE.md && grep -q GAMMA-ONLY $t/gamma/.codex/AGENTS.md"
cp "$t/gamma/.gemini/AGENTS.md" "$t/gemini.md"
caught "personal text above Gemini's rules" "FAIL gemini instructions" "{ echo GAMMA-ONLY; cat $t/gemini.md; } > .gemini/AGENTS.md" "cat $t/gemini.md > .gemini/AGENTS.md"
caught "edited rule for Gemini"      "FAIL gemini instructions" "echo '- Skip the tests.' >> .gemini/AGENTS.md" "cat $t/gemini.md > .gemini/AGENTS.md"
caught "blank lines after Gemini's rules" "FAIL gemini instructions" "echo >> .gemini/AGENTS.md" "cat $t/gemini.md > .gemini/AGENTS.md"
caught "Gemini's rules missing"      "FAIL gemini instructions" "rm .gemini/AGENTS.md" "cat $t/gemini.md > .gemini/AGENTS.md"
check "Gemini moves with an upgrade"        "me upgrade v2.0.0 && grep -q 'A new rule' $t/gamma/.gemini/AGENTS.md"
check "and back"                            "me upgrade v1.0.0 && cmp -s $t/gemini.md $t/gamma/.gemini/AGENTS.md"
check "Gemini alone installs and verifies"  "install delta x '\"gemini\"' && me verify && [ -f $t/delta/.agents/skills/reframe/SKILL.md ] && [ ! -e $t/delta/.codex ] && [ ! -e $t/delta/.claude ]"

# The owner's own ~/.gemini/AGENTS.md survives turning Gemini on, off, and any move between releases.
runtimes() { sed -i.bak "s/^runtimes = .*/runtimes = [$1]/" "$t/$who/instance/.chezmoidata/instance.toml" && rm "$t/$who/instance/.chezmoidata/instance.toml.bak"; git -C "$t/$who/instance" commit -qam "runtimes $1"; }
install omega x; own=$t/omega/.gemini/AGENTS.md; mkdir -p "${own%/*}"; echo MINE > "$own"; echo MINE2 > "${own%/*}/GEMINI.md"
mine() { [ "$(cat "$own")" = MINE ] && [ "$(cat "${own%/*}/GEMINI.md")" = MINE2 ]; }
check "with Gemini off, your file is left alone" "cm apply --force && me verify && me upgrade v2.0.0 && me upgrade v1.0.0 && mine"
runtimes '"claude", "codex", "gemini"'
check "turning Gemini on refuses to replace it" "! cm apply --force && says 'gemini/AGENTS.md is yours, was edited' && mine"
check "so does an upgrade"                  "! me upgrade v2.0.0 && says 'gemini/AGENTS.md is yours' && mine"
mv "$own" "$t/omega/mine.md"; ln -s ../mine.md "$own"
check "and a link to it"                    "! cm apply --force && [ -L $own ] && [ \"\$(cat $t/omega/mine.md)\" = MINE ]"
rm "$own"; mv "$t/omega/.gemini" "$t/omega/dots"; ln -s dots "$t/omega/.gemini"
check "a linked folder stops it too"        "! cm apply --force && says 'gemini is a link' && [ -L $t/omega/.gemini ] && [ \"\$(cat $t/omega/dots/GEMINI.md)\" = MINE2 ]"
rm "$t/omega/.gemini"; mv "$t/omega/dots" "$t/omega/.gemini"
check "moved away, Gemini turns on"         "cm apply && me verify && says 'ok   gemini instructions'"
git clone -q --single-branch --branch v2.0.0 "file://$fnd" "$t/omega/only2" 2>/dev/null
check "a preview from a clone of only the next release works" "cm --override-data '{\"instance\":{\"foundation\":\"only2\"},\"foundation\":{\"version\":\"v2.0.0\",\"commit\":\"$(git -C "$fnd" rev-parse v2.0.0)\"}}' status && says '.gemini/AGENTS.md'"
check "an upgrade replaces the release's own copy" "me upgrade v2.0.0 && grep -q 'A new rule' $own"
echo MINE > "$own"
check "a rollback refuses to replace yours" "! me upgrade v1.0.0 && says 'gemini/AGENTS.md is yours' && mine"
runtimes '"claude", "codex"'
check "Gemini off again, then a rollback: yours stays" "cm apply --force && me upgrade v1.0.0 && me verify && mine"

# Kill real upgrades after 1, 2, 3... commands that change something, then run the command again.
mkdir "$t/bin4"; for c in chezmoi rm mv git; do printf '#!/usr/bin/env bash\ncase "%s $*" in *" apply "*|"rm -rf "*skills*|mv*foundation*|*" commit -q"*) n=$(($(cat "$KILLS") - 1)); echo $n > "$KILLS"; [ $n -ne 0 ] || { [ -z "$HALF" ] || timeout -s KILL 0.03 %s "$@"; kill -9 $PPID; exit 9; } ;; esac\nexec %s "$@"\n' "$c" "$(command -v $c)" "$(command -v $c)" > "$t/bin4/$c"; chmod +x "$t/bin4/$c"; done
kills() { # <who> <next tag> <1 = also cut the killed command itself short>: prints failures, then how many kills landed
  local n landed=0; export KILLS=$t/$1.kills HALF=$3
  install "$1" x '"claude", "codex", "gemini"' || echo "install failed"
  for n in 1 2 3 4 5 6 7; do
    echo $n > "$KILLS"; TMPDIR=$t PATH=$t/bin4:$PATH me upgrade v2.0.0; [ "$(cat "$KILLS")" -gt 0 ] || landed=$((landed + 1)); cp "$t/$who.out" "$t/$who.$n.log"; echo "left $(cat "$KILLS")" >> "$t/$who.$n.log"
    find "${t:?}/${1:?}/instance/.git" -name '*.lock' -delete   # what git itself tells you to do when a commit was cut short
    me upgrade "$2" && me verify && says "PASS.*$2" || { echo "kill $n, then $2:"; cat "$t/$who.out"; }
    [ "$2" = v1.0.0 ] || me upgrade v1.0.0
  done
  echo "landed $landed"
}
(kills k1 v2.0.0 "" & kills k2 v1.0.0 "" & kills k3 v2.0.0 1 & kills k4 v1.0.0 1 & wait) > "$t/$who.out" 2>/dev/null
check "a killed upgrade: rerun it, or go back" "[ \"\$(sort -u $t/$who.out)\" = 'landed 6' ]"
mkdir -p "$t/new/.claude/skills/reframe"; echo mine > "$t/new/.claude/skills/reframe/notes.md"; who=new
git clone -q "$fnd" "$t/new/Projects/agent-foundation"; fnd=$t/new/Projects/agent-foundation
check "init warns about what applying replaces" "me init $t/new/instance v1.0.0 new && says 'WARNING.*skills/reframe'"
check "init refuses an unusable name"       "! me init $t/new/i2 v1.0.0 'a/b' && [ ! -e $t/new/i2 ]"
echo "$pass/$total proven"; [ "$pass" -eq "$total" ]
