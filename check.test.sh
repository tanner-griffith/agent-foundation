#!/usr/bin/env bash
# Proves each check in check.sh fails on the mistake it exists for. Exit 0 = all proven.
set -u
src=$(cd "$(dirname "$0")" && pwd)
pass=0; total=0
export FAKE_TERM="acme-$(echo secret)-co"   # built at runtime so this file never contains it

expect() { # <label> <expected check name or "clean"> <mutation command>
  local label=$1 want=$2 mutation=$3 tmp out rc
  tmp=$(mktemp -d) || exit 2; cp -r "$src/." "$tmp"; rm -rf "$tmp/.git"; mkdir -p "$tmp/.git/info"
  echo "$FAKE_TERM" > "$tmp/.git/info/private-terms"
  (cd "$tmp" && eval "$mutation")
  out=$(PATH="$(cat "$tmp/.git/path" 2>/dev/null):$PATH" bash "$tmp/check.sh" "$tmp" 2>&1); rc=$?
  total=$((total + 1))
  if [ "$want" = clean ]; then
    [ $rc -eq 0 ] && ! grep -q FAIL <<<"$out" && pass=$((pass + 1)) && echo "pass $label" || echo "MISS $label: $out"
  else
    [ $rc -ne 0 ] && grep -q "FAIL $want" <<<"$out" && pass=$((pass + 1)) && echo "pass $label" || echo "MISS $label: $out"
  fi
  rm -rf "$tmp"
}

expect "clean copy passes"                     clean          ":"
expect "employer named in instructions"        private-terms  'echo "I work at $(echo "$FAKE_TERM" | tr a-z A-Z)" >> AGENTS.md'
expect "privacy check cannot run"              private-terms  "rm .git/info/private-terms"
expect "term list has only comments"           private-terms  'echo "# none yet" > .git/info/private-terms'
expect "term list saved with Windows line ends" private-terms 'printf "%s\r\n" "$FAKE_TERM" > .git/info/private-terms; echo "$FAKE_TERM" >> AGENTS.md'
expect "private term inside a binary file"     private-terms  'printf "\000\001%s\000" "$FAKE_TERM" > skills/logo.bin'
expect "a term that looks like an option"      private-terms  'printf "%s\n" -n > .git/info/private-terms; echo "x -n y" >> AGENTS.md'
expect "privacy search tool is broken"         private-terms  'mkdir "$PWD/.git/bin"; printf "#!/bin/sh\nexit 2\n" > .git/bin/grep; chmod +x .git/bin/grep; echo "$PWD/.git/bin" > .git/path'
expect "line counter is broken"                size           'mkdir "$PWD/.git/bin"; printf "#!/bin/sh\nexit 2\n" > .git/bin/grep; chmod +x .git/bin/grep; echo "$PWD/.git/bin" > .git/path'
for b in awk sort uniq tr; do
  expect "$b is broken, nothing else wrong"    tools          "mkdir \"\$PWD/.git/bin\"; printf '#!/bin/sh\nexit 2\n' > .git/bin/$b; chmod +x .git/bin/$b; echo \"\$PWD/.git/bin\" > .git/path"
done
expect "CLAUDE.md is a full copy of AGENTS.md" single-source  "cp AGENTS.md CLAUDE.md"
expect "same skill installed twice"            skills         "mkdir -p skills/tdd && printf -- '---\nname: tdd\ndescription: x\n---\n' > skills/tdd/SKILL.md"
expect "skill name differs from its folder"    skills         "sed -i.bak 's/^name: prune-docs/name: prune/' skills/prune-docs/SKILL.md"
expect "upstream skill tracks a branch"        upstream       "echo 'someone/skills skills/x main' >> upstream.txt"
expect "instruction file bloats"               size           "seq 70 >> AGENTS.md"
expect "status card bloats"                     size           "seq 26 > STATE.md"
expect "26 lines, the last without a newline"   size           'printf %s "$(seq 26)" > STATE.md'
expect "status card hides its length in long lines" "size: .*STATE.md > 500 words" 'echo $(seq 501) > STATE.md'
expect "word counter is broken"                "size: .*STATE.md > 500 words" 'echo short > STATE.md; mkdir "$PWD/.git/bin"; printf "#!/bin/sh\nexit 2\n" > .git/bin/wc; chmod +x .git/bin/wc; echo "$PWD/.git/bin" > .git/path'

expect_last() { # <label> <expected last line> <mutation>: the verdict survives a pipe, which drops the exit code
  local label=$1 want=$2 mutation=$3 tmp last
  tmp=$(mktemp -d) || exit 2; cp -r "$src/." "$tmp"; rm -rf "$tmp/.git"; mkdir -p "$tmp/.git/info"
  echo "$FAKE_TERM" > "$tmp/.git/info/private-terms"
  (cd "$tmp" && eval "$mutation")
  last=$(bash "$tmp/check.sh" "$tmp" 2>/dev/null | tail -n 1)
  total=$((total + 1)); [ "$last" = "$want" ] && pass=$((pass + 1)) && echo "pass $label" || echo "MISS $label: last line was '$last'"
  rm -rf "$tmp"
}

expect_last "last line of a clean run says passed"        "PASSED: every check"          ":"
expect_last "last line names an early failure"            "NOT READY: private-terms"      "rm .git/info/private-terms"
expect_last "last line names every failure"               "NOT READY: private-terms size" "rm .git/info/private-terms; seq 26 > STATE.md"

expect "repeated lesson with no fix or reason" lessons        'echo "- 2× 2026-01-01 it broke again" > OBSERVATIONS.md'
expect "repeated lesson, reason left empty"    lessons        'echo "- 3× 2026-01-01 it broke again. Open: " > OBSERVATIONS.md'
expect "lesson whose fix was deleted"          lessons        'echo "- 2× 2026-01-01 it broke. Fixed by: gone.test.sh" > OBSERVATIONS.md'
expect "lesson with no count"                  lessons        'echo "- it broke" > OBSERVATIONS.md'
expect "last lesson has no newline"            lessons        'printf %s "- 12× 2026-01-01 it broke" > OBSERVATIONS.md'
expect "single, fixed and open lessons pass"   clean          'printf "%s\n" "- 1× a" "- 2× b. Fixed by: check.sh" "- 2× c. Open: judgment call" > OBSERVATIONS.md'

expect_commit() { # <label> <accepted|refused> <commands run in a fresh repo before the commit-msg hook>
  local label=$1 want=$2 setup=$3 tmp rc
  tmp=$(mktemp -d) || exit 2; cp -r "$src/." "$tmp"; rm -rf "$tmp/.git"
  (cd "$tmp" && git init -q && mkdir -p .git/info && echo "$FAKE_TERM" > .git/info/private-terms && git add -A && echo "clean message" > .git/MSG && eval "$setup" && .githooks/commit-msg .git/MSG) >/dev/null 2>&1; rc=$?
  total=$((total + 1))
  { [ "$want" = accepted ] && [ $rc -eq 0 ]; } || { [ "$want" = refused ] && [ $rc -ne 0 ]; } && pass=$((pass + 1)) && echo "pass $label" || echo "MISS $label: exit $rc"
  rm -rf "$tmp"
}

expect_commit "commit hook: clean commit accepted"            accepted ":"
expect_commit "commit hook: private term staged"              refused  'echo "$FAKE_TERM" >> STATE.md && git add STATE.md'
expect_commit "commit hook: staged term, clean working tree"  refused  'echo "$FAKE_TERM" >> STATE.md && git add STATE.md && git show :STATE.md >/dev/null && sed -i.bak "\$d" STATE.md'
expect_commit "commit hook: private term in message"          refused  'echo "fix for $FAKE_TERM" > .git/MSG'

echo "$pass/$total proven"
[ $pass -eq $total ]
