#!/usr/bin/env bash
# Cut a release: one commit with no parent, holding only the generic files below, tagged <tag>.
# Usage: release.sh <vX.Y.Z> [--artifact <file>]   Publishes nothing; pushing or handing over a release is a
# separate, approved step. <file> is what crosses into another environment: a git bundle of that single commit.
# A release carries no source history, no earlier release and no personal identity, so every instance, whoever
# owns it, can pin and check the same commit hash. New files stay out until they are added to this list:
files="AGENTS.md CLAUDE.md LICENSE README.md THIRD-PARTY.md upstream.txt check.sh check.test.sh instance.sh instance.test.sh release.sh release.test.sh skills starter .githooks/commit-msg"
set -euo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE; export GIT_NO_REPLACE_OBJECTS=1
start=$PWD; cd "$(dirname "$0")"
usage() { echo "usage: release.sh <vX.Y.Z> [--artifact <file>]" >&2; exit 2; }
tag=${1:-}; [[ $tag =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || usage
[ $# -eq 1 ] || { [ $# -eq 3 ] && [ "$2" = --artifact ] && [ -n "$3" ]; } || usage
out=${3:-}; case $out in ""|/*) ;; *) out=$start/$out ;; esac
no() { echo "not released: $*" >&2; exit 1; }
changes=$(git status --porcelain --untracked-files=normal) || no "git status failed, so uncommitted changes can't be ruled out"
[ -z "$changes" ] || no "commit or stash your changes first"
! git rev-parse -q --verify "refs/tags/$tag" >/dev/null || no "$tag exists; releases never change, pick a new number"
if [ -n "$out" ]; then
  dir=$(cd "$(dirname "$out")" 2>/dev/null && pwd) && [ -w "$dir" ] && [ ! -e "$out" ] && [ ! -L "$out" ] && [[ $out != */ ]] || no "can't write $out: it must be a new file in an existing folder"
  case $dir/ in "$PWD"/*) no "put the artifact outside this repo" ;; esac
fi
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
{ tr -d '\r' < "$(git rev-parse --path-format=absolute --git-common-dir)/info/private-terms" | grep -v '^#' | grep '[^[:space:]]' > "$tmp/terms"; } 2>/dev/null || no "no terms in .git/info/private-terms, so privacy can't be checked"

mkdir "$tmp/tree"; git archive HEAD $files | tar xf - -C "$tmp/tree"
export GIT_AUTHOR_NAME=agent-foundation GIT_AUTHOR_EMAIL=release@localhost GIT_COMMITTER_NAME=agent-foundation GIT_COMMITTER_EMAIL=release@localhost
GIT_INDEX_FILE=$tmp/index git --work-tree="$tmp/tree" add -A -f
tree=$(GIT_INDEX_FILE=$tmp/index git write-tree)
for t in $(git tag -l 'v*'); do [ "$(git rev-parse "$t^{tree}")" != "$tree" ] || no "nothing changed since $t"; done
# Content that can't be read line by line can't be checked, so it isn't shipped.
bad=$(git ls-tree -r "$tree" | awk '$1 != "100644" && $1 != "100755"'); [ -z "$bad" ] || no "only regular files: $bad"
bad=$(git diff --numstat "$(git hash-object -t tree /dev/null)" "$tree" | awk '$1 == "-"'); [ -z "$bad" ] || no "only text files: $bad"
commit=$(git commit-tree "$tree" -m "$tag" -m "Source: $(git rev-parse HEAD)")

search() { # <label> <grep options...>: refuse on a hit or on a search that failed; only exit 1 means "not there"
  local label=$1 rc=0 hits; shift
  hits=$(cat "$tmp/all" | grep -na "$@" | cut -c1-200) || rc=$?
  [ $rc -eq 1 ] || no "$label is in the release, or the search failed (exit $rc): $hits"
}
git -c core.quotePath=false log -p -a --format=fuller "$commit" > "$tmp/all"
search "a private term" -iF -f "$tmp/terms"
search "a personal path, email address or key" -E '(/home/|/Users/)[A-Za-z0-9]|[A-Za-z0-9][A-Za-z0-9._%+-]*@[A-Za-z0-9-]+\.[A-Za-z]{2,}|(ghp|gho|github_pat|sk|xoxb|xoxp)[-_][A-Za-z0-9_-]{16,}|AKIA[0-9A-Z]{16}|BEGIN [A-Z ]*PRIVATE KEY'
sed 's/^[+]//' "$tmp/all" | tr -s '[:space:]' ' ' > "$tmp/flat"; mv "$tmp/flat" "$tmp/all"
search "a private term wrapped over two lines" -oiF -f "$tmp/terms"

mkdir -p "$tmp/tree/.git/info"; cp "$tmp/terms" "$tmp/tree/.git/info/private-terms"
pids=""; for t in "check.sh $tmp/tree" check.test.sh instance.test.sh; do   # the exported copy, not this one, has to pass
  bash "$tmp/tree/"$t > "$tmp/${t%% *}.out" 2>&1 & pids="$pids $!:${t%% *}"
done
for p in $pids; do
  wait "${p%%:*}" || { o=$tmp/${p#*:}.out; grep -E 'FAIL|MISS' "$o" >&2 || tail -n 5 "$o" >&2; no "${p#*:} fails on the exported files"; }
done
git tag "$tag" "$commit"
if [ -n "$out" ]; then   # on failure only our own tag goes; whatever is at $out may be someone else's, so it is never removed
  git bundle create -q "$out" "refs/tags/$tag" || { git tag -d "$tag" >/dev/null; no "the artifact could not be written, so the tag was removed too"; }
  echo "artifact $out ($(git rev-list --count "refs/tags/$tag") commit)"
fi
echo "released $tag $commit (local only)"
