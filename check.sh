#!/usr/bin/env bash
# Usage: check.sh [repo dir]   Exit 0 = every check passed. The last line says so too, because a pipe drops the exit code.
set -u
dir=${1:-$(dirname "$0")}
cd "$dir" || exit 2
failed=""
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1: $2"; failed="$failed $1"; }

# A broken tool prints nothing, which below reads as "nothing wrong". So first: a planted repeat has to be found.
[ "$(printf 'b 1\na 1\na 2\n' | awk 'NF {print $1}' | sort | uniq -d | tr -d '\n' 2>/dev/null)" = a ] && ok tools || fail tools "awk, sort, uniq or tr doesn't work here, so the results below can't be trusted"

gitdir=.git; [ -f .git ] && gitdir=$(git rev-parse --git-common-dir)   # a worktree shares its repo's list
terms=${PRIVATE_TERMS_FILE:-$gitdir/info/private-terms}
list=$(tr -d '\r' < "$terms" 2>/dev/null | grep -v '^#' | grep '[^[:space:]]')
if [ -n "$list" ]; then
  hits=$(grep -raniF -f <(printf '%s\n' "$list") --exclude-dir=.git --exclude=.git .); rc=$?
  # Only exit 1 means "searched, nothing found". An error also prints nothing, and is not a pass.
  if [ $rc -eq 1 ]; then ok private-terms
  elif [ -n "$hits" ]; then fail private-terms "remove private terms at: $(echo $(cut -d: -f1,2 <<<"$hits"))"
  else fail private-terms "the search itself failed (grep exit $rc), so nothing was checked"; fi
else
  fail private-terms "no terms in $terms; add one term per line (it stays local). A skipped privacy check is not a pass"
fi

bad=""
for f in CLAUDE.md GEMINI.md; do
  [ -f "$f" ] || continue
  if ! grep -q 'AGENTS\.md' "$f" || [ "$(grep -c . "$f")" -gt 3 ]; then bad="$bad $f"; fi
done
[ -z "$bad" ] && ok single-source || fail single-source "replace$bad with one line: @AGENTS.md"

names=""; bad=""
for s in skills/*/SKILL.md; do
  [ -f "$s" ] || continue
  folder=$(basename "$(dirname "$s")")
  name=$(sed -n 's/^name: *//p' "$s" | head -1)
  desc=$(sed -n 's/^description: *//p' "$s" | head -1)
  [ "$name" = "$folder" ] || bad="$bad $s(name '$name' != folder)"
  [ -n "$desc" ] || bad="$bad $s(no description)"
  names="$names $name"
done
[ -f upstream.txt ] && names="$names $(grep -v '^#' upstream.txt | awk 'NF{n=split($2,p,"/"); print p[n]}')"
dups=$(echo $names | tr ' ' '\n' | grep . | sort | uniq -d | tr '\n' ' ')
[ -n "$dups" ] && bad="$bad duplicate skill name: $dups"
[ -z "$bad" ] && ok skills || fail skills "$bad"

if [ -f upstream.txt ]; then
  bad=$(grep -v '^#' upstream.txt | awk 'NF && (NF != 3 || $3 !~ /^[0-9a-f]{40}$/) {print NR": "$0}')
  [ -z "$bad" ] && ok upstream || fail upstream "pin to a 40-char commit sha: $bad"
fi

bad=""
lines() { local n; n=$(grep -c "" "$1"); case $n in ""|*[!0-9]*) n=999999 ;; esac; echo "$n"; }   # counts a last line without a newline; no count is not a pass
[ -f AGENTS.md ] && [ "$(lines AGENTS.md)" -gt 60 ] && bad="AGENTS.md > 60 lines;"
for s in skills/*/SKILL.md; do
  [ -f "$s" ] && [ "$(lines "$s")" -gt 150 ] && bad="$bad $s > 150 lines;"
done
[ -f STATE.md ] && [ "$(lines STATE.md)" -gt 25 ] && bad="$bad STATE.md > 25 lines (move finished history to the lane or release it belongs to);"
words() { local n; n=$(wc -w < "$1" | tr -d ' '); case $n in ""|*[!0-9]*) n=999999 ;; esac; echo "$n"; }   # long lines can't hide a long card
[ -f STATE.md ] && [ "$(words STATE.md)" -gt 500 ] && bad="$bad STATE.md > 500 words (keep the current position; move history and lessons to their own file and point to it);"
[ -z "$bad" ] && ok size || fail size "$bad run the prune-docs skill"

if [ -f OBSERVATIONS.md ]; then   # a mistake seen twice needs a fix that still exists, or a stated reason it has none
  bad=""; n=0
  while IFS= read -r l || [ -n "$l" ]; do
    n=$((n + 1)); case $l in "- "*) ;; *) continue ;; esac
    count=${l#- }; count=${count%%×*}
    case $count in ""|*[!0-9]*) bad="$bad line $n: start with '- <count>× <date>';"; continue ;; esac
    case $l in
      *"Fixed by: "*) fix=${l#*Fixed by: }; fix=${fix%% *}; [ -f "$fix" ] || bad="$bad line $n: its fix '$fix' is gone, so fix it again or write 'Open: <why>';" ;;
      *"Open: "[![:space:]]*) ;;
      *) [ "$count" -lt 2 ] || bad="$bad line $n: seen $count times, so use encode-correction and end it with 'Fixed by: <file>' or 'Open: <why>';" ;;
    esac
  done < OBSERVATIONS.md
  [ -z "$bad" ] && ok lessons || fail lessons "$bad"
fi

[ -z "$failed" ] || { echo "NOT READY:$failed"; exit 1; }
echo "PASSED: every check"
