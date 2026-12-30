#!/usr/bin/env bash
# Proves release.sh refuses leaks and emits an anonymous, self-contained release. Exit 0 = all proven.
set -u
src=$(cd "$(dirname "$0")" && pwd); pass=0; total=0
t=$(mktemp -d) || exit 2; trap 'rm -rf "$t"' EXIT
export HOME=$t/nobody; mkdir "$HOME"
unset GIT_DIR GIT_INDEX_FILE GIT_WORK_TREE; export GIT_CONFIG_GLOBAL=$t/gitconfig GIT_CONFIG_NOSYSTEM=1
who="Priv$(echo ate) Person"; term="zz-$(echo client)-x"   # built at runtime so this file never contains them
git config --file "$t/gitconfig" user.name "$who"; git config --file "$t/gitconfig" user.email t@t
check() { total=$((total + 1)); if eval "$2"; then pass=$((pass + 1)); echo "pass $1"; else echo "MISS $1"; tail -n 5 "$t/out" | sed 's/^/       /'; fi; }
r=$t/repo; mkdir "$r"; cp -r "$src/." "$r"; rm -rf "$r/.git"; cd "$r" || exit 2
git init -q -b main; printf '%s\n' "$term" "$who" > .git/info/private-terms
echo "zz-internal-note" > INTERNAL.md; git add -A -f; git commit -q -m "history that mentions $term"
rel() { ./release.sh "$@" > "$t/out" 2>&1; }

check "clean source releases"                  "rel v1.0.0 --artifact $t/v1.bundle"
check "release has no author or history"       "[ \$(git rev-list --count v1.0.0) = 1 ] && ! git log -p --format=fuller v1.0.0 | grep -qi -e \"$who\" -e \"$term\""
check "unlisted file stays out"                "! git cat-file -e v1.0.0:INTERNAL.md 2>/dev/null"
check "the bundle alone gives the same commit" "git init -q $t/other && git -C $t/other fetch -q $t/v1.bundle 'refs/tags/*:refs/tags/*' && [ \$(git -C $t/other rev-parse v1.0.0) = \$(git rev-parse v1.0.0) ]"
check "a release number is never reused"       "! rel v1.0.0 && grep -q 'never change' $t/out"
check "an unchanged release is refused"        "! rel v1.0.1 && grep -q 'nothing changed' $t/out"
echo dirt >> README.md
check "uncommitted changes are refused"        "! rel v1.0.1 && grep -q 'commit or stash' $t/out"
echo "for $term" >> README.md; git commit -qam x
check "a private term in a file is refused"    "! rel v1.0.1 && grep -q 'a private term is in the release' $t/out && ! git rev-parse -q --verify refs/tags/v1.0.1"
git revert --no-edit HEAD >/dev/null; echo "- Rule." >> AGENTS.md; git commit -qam y
git branch v1.1.0   # a branch with the tag's name must not confuse the artifact
check "the next release carries no older one" "rel v1.1.0 --artifact $t/v2.bundle && grep -q '(1 commit)' $t/out && [ \$(git rev-list --count refs/tags/v1.1.0) = 1 ] && [ \"\$(git bundle list-heads $t/v2.bundle | cut -d' ' -f2)\" = refs/tags/v1.1.0 ]"
mkdir "$t/bin"; real=$(command -v git)   # a git that fails at one subcommand
broken() { printf '#!/bin/sh\n[ "$1" != %s ] || exit 3\nexec "%s" "$@"\n' "$1" "$real" > "$t/bin/git"; chmod +x "$t/bin/git"; }
echo "- Other rule." >> AGENTS.md; git commit -qam w
broken status; check "a failed git status is refused"  "! PATH=$t/bin:\$PATH rel v8.0.0 && grep -q 'git status failed' $t/out && ! git rev-parse -q --verify refs/tags/v8.0.0"
broken bundle; check "a failed artifact leaves no tag" "! PATH=$t/bin:\$PATH rel v8.0.0 --artifact $t/v8.bundle && grep -q 'could not be written' $t/out && ! git rev-parse -q --verify refs/tags/v8.0.0 && [ ! -e $t/v8.bundle ]"
printf '#!/bin/sh\n[ "$1" != bundle ] || { echo mine > "%s"; exit 3; }\nexec "%s" "$@"\n' "$t/race.bundle" "$real" > "$t/bin/git"   # someone writes there, and ours fails
check "cleaning up never removes a file"       "! PATH=$t/bin:\$PATH rel v8.0.0 --artifact $t/race.bundle && [ \"\$(cat $t/race.bundle)\" = mine ] && ! git rev-parse -q --verify refs/tags/v8.0.0"
echo x > untracked; git config status.showUntrackedFiles no
check "untracked files count even if git hides them" "! rel v8.0.0 && grep -q 'commit or stash' $t/out"; rm untracked; git config --unset status.showUntrackedFiles
refused() { # <label> <expected message> <command that plants it in skills/>
  eval "$3"; git add -A -f; git commit -qm plant; check "$1" "! rel v9.0.0 && grep -q '$2' $t/out && ! git rev-parse -q --verify refs/tags/v9.0.0"; git reset -q --hard HEAD~1; git clean -fdq
}
refused "a binary file is refused"            "only text files"    'printf "\000$term" > skills/x.bin'
refused "a UTF-16 file is refused"            "only text files"    'printf "h\000i\000" > skills/x.txt'
refused "a symlink is refused"                "only regular files" 'ln -s /etc/hostname skills/x'
refused "a home path is refused"              "personal path"      'echo "see /ho""me/someone/notes" > skills/x.md'
refused "an email address is refused"         "personal path"      'echo "ask someone""@mail.test" > skills/x.md'
refused "a wrapped private term is refused"   "wrapped over two"   'printf "Private\nPerson\n" > skills/x.md'
refused "a private term in a file name is refused" "a private term" 'echo x > "skills/$term.md"'
cp .git/info/private-terms "$t/terms"; echo "# none" > .git/info/private-terms
check "an empty term list is refused"         "! rel v9.0.0 && grep -q 'no terms' $t/out"
cp "$t/terms" .git/info/private-terms
check "a missing folder as artifact is refused before tagging" "! rel v9.0.0 --artifact $t/missing/ && grep -q \"can't write\" $t/out && ! git rev-parse -q --verify refs/tags/v9.0.0"
ln -s "$r/inside.bundle" "$t/link"
check "a dangling link as artifact is refused" "! rel v9.0.0 --artifact $t/link && grep -q \"can't write\" $t/out && ! git rev-parse -q --verify refs/tags/v9.0.0"
check "an existing file is never overwritten" "! rel v9.0.0 --artifact $t/v1.bundle && grep -q \"can't write\" $t/out && ! git rev-parse -q --verify refs/tags/v9.0.0"
check "a folder as artifact is refused before tagging" "! rel v9.0.0 --artifact $t && grep -q \"can't write\" $t/out && ! git rev-parse -q --verify refs/tags/v9.0.0"
check "a loose version name is refused"       "! rel v1.0.0-rc1 && grep -q usage $t/out"
sed -i.bak 's/ || fail size.*/ || ok size/' check.sh; rm -f check.sh.bak; git commit -qam z
check "a check that stopped working is refused" "! rel v9.0.0 && grep -q 'check.test.sh fails' $t/out"
echo "$pass/$total proven"; [ "$pass" -eq "$total" ]
