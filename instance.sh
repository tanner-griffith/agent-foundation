#!/usr/bin/env bash
# One machine's copy of the foundation: create it, check it, move it between releases.
#   instance.sh init <new source dir> <tag> <name>   start an instance from starter/ (applies nothing)
#   instance.sh verify                               exit 0 = the pinned release is installed and nothing it tracks drifted
#   instance.sh capabilities                         list what agents can load here beyond the foundation
#   instance.sh upgrade <tag>                        move to a release; an older tag is a rollback
# verify needs only git and standard tools, so it works whatever tool did the installing. It finds drift and
# accidents; someone who can edit this script can also make it lie.
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_OBJECT_DIRECTORY
export GIT_NO_REPLACE_OBJECTS=1   # a locally replaced object must not pass for the released one
here=$(cd "$(dirname "$0")" && pwd)
conf=$HOME/.config/agent-foundation/instance.conf
lock=$HOME/.config/agent-foundation/capabilities.lock
die() { echo "instance: $*" >&2; exit 2; }
get() { sed -n "s/^$1=//p" "$conf" | head -n 1; }
load() {
  [ -f "$conf" ] || die "no instance here ($conf is missing)"
  name=$(get name); version=$(get version); commit=$(get commit)
  runtimes=$(get runtimes); foundation=$(get foundation); source=$(get source)
}
release() { # <clone> <tag>: prints its commit; a release is one commit with no parent, so source tags don't count
  local c
  [[ $2 =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] && c=$(git -C "$1" rev-parse --verify -q "refs/tags/$2^{commit}") &&
    ! git -C "$1" cat-file commit "$c" | sed '/^$/q' | grep -q '^parent ' && echo "$c"
}
write_pin() { # <pin file> <tag> <commit>: chezmoi parses every file in .chezmoidata, so the draft is made outside it
  local draft=${1%/*}/../.foundation-pin.new
  if sed -e "s/^version = .*/version = \"$2\"/" -e "s/^commit = .*/commit = \"$3\"/" "$1" > "$draft" && [ -s "$draft" ] && mv "$draft" "$1"; then return 0; fi
  rm -f "$draft"; return 1
}
skills_in() { git -C "$foundation" ls-tree --name-only "$1:skills"; }
skill_root() { case $1 in claude) echo "$HOME/.claude/skills" ;; codex|gemini) echo "$HOME/.agents/skills" ;; esac; }
instructions() { case $1 in claude) echo "$HOME/.claude/CLAUDE.md" ;; codex) echo "$HOME/.codex/AGENTS.md" ;; gemini) echo "$HOME/.gemini/AGENTS.md" ;; esac; }

# Capabilities: anything here that an agent may load and the release did not supply. One line each: kind, name
# and, where it is editable here, a hash. Account-synced and bundled items change upstream at any time, so only
# their names are tracked.
sig() { # <path>: hash of a file, link or folder, links included as links
  { if [ -d "$1" ] && [ ! -L "$1" ]; then (cd "$1" && find . \( -type f -o -type l \) | LC_ALL=C sort)
    else echo "$1"; fi | while IFS= read -r f; do
      [ ! -d "$1" ] || [ -L "$1" ] || f=$1/$f
      if [ -L "$f" ]; then echo "link $(readlink "$f")"; [ ! -d "$f" ] || (cd "$f" && find -L . -type f -exec git hash-object {} + | LC_ALL=C sort); fi
      if [ -f "$f" ]; then echo "file ${f#"$1"} $(git hash-object "$f")"; fi
    done; } | git hash-object --stdin | cut -c1-12
}
named() { # <kind> <path...>: name only
  local kind=$1 p; shift
  for p in "$@"; do p=${p%/}; [ ! -e "$p" ] || echo "$kind ${p##*/}"; done
}
hashed() { # <kind> <prefix> <path...>: name and hash
  local kind=$1 pre=$2 p; shift 2
  for p in "$@"; do case ${p##*/} in .|..) continue ;; esac; if [ -e "$p" ] || [ -L "$p" ]; then echo "$kind $pre${p##*/} $(sig "$p")"; fi; done
}
skills() { # <kind> <root>: everything in it except what verify already compares, in a root one of our runtimes uses
  local p n r ours=""
  for r in $runtimes; do [ "$(skill_root "$r")" != "$2" ] || ours=1; done
  for p in "$2"/* "$2"/.*; do
    n=${p##*/}; case $n in .|..|synced|.trash|.system) continue ;; esac
    [ -z "$ours" ] || ! git -C "$foundation" cat-file -e "$commit:skills/$n" 2>/dev/null || continue
    hashed "$1" "" "$p"
  done
}
list_capabilities() {
  local c=$HOME/.claude x=$HOME/.codex d
  {
    skills claude-skill "$c/skills"
    skills shared-skill "$HOME/.agents/skills"
    skills codex-skill "$x/skills"
    named claude-account-skill "$c"/skills/synced/*/*/
    named claude-account-plugin "$c"/plugins/synced/*/*/
    named codex-bundled-skill "$x"/skills/.system/*/
    named codex-plugin "$x"/plugins/cache/*/*/
    [ ! -f "$c/plugins/installed_plugins.json" ] ||
      sed -n 's|.*"installPath": *".*/\([^/]*/[^/]*/[^/"]*\)".*|claude-plugin \1|p' "$c/plugins/installed_plugins.json"
    for d in rules agents commands output-styles hooks; do hashed claude-extra "$d/" "$c/$d"/*; done
    hashed claude-extra "" "$c/CLAUDE.local.md" "$c/settings.local.json"
    for d in prompts rules agents; do hashed codex-extra "$d/" "$x/$d"/*; done
    hashed codex-extra "" "$x/AGENTS.override.md" "$x/hooks.json"
    hashed home-instructions "" "$HOME/CLAUDE.md" "$HOME/CLAUDE.local.md" "$HOME/AGENTS.md" "$HOME/AGENTS.override.md"
    if [ -f "$x/config.toml" ]; then
      sed -n -e 's/^[[:space:]]*\[*[[:space:]]*"*mcp_servers"*[[:space:]]*\.[[:space:]]*"*\([A-Za-z0-9_-]*\).*/codex-mcp \1/p' \
        -e 's/^[[:space:]]*\[*[[:space:]]*"*mcp_servers"*[[:space:]]*[]=].*/codex-mcp (inline table)/p' \
        -e 's/^[[:space:]]*\([a-z_]*instructions[a-z_]*\)[[:space:]]*=.*/codex-config \1/p' "$x/config.toml"
      grep -oE '^[[:space:]]*\[*[[:space:]]*(hooks|notify|skills|agents|project_doc_fallback_filenames)([].= ]|$)' "$x/config.toml" | tr -cd 'a-z_\n' | sed 's/^/codex-config /'
    fi
    if [ -f "$HOME/.claude.json" ]; then
      if command -v jq >/dev/null 2>&1; then jq -r '.mcpServers // {} | keys[] | "claude-mcp " + .' "$HOME/.claude.json" || echo "claude-mcp (unreadable)"
      else echo "claude-mcp (unknown: jq is not installed)"; fi
    fi
    true
  } | sed 's|/* *$||' | LC_ALL=C sort -u
}

verify() { # sets core = failures in what the release itself supplies; other drift doesn't block an upgrade
  local fails=0 tmp r f want got s d bad unchecked=""
  ok()   { echo "ok   $1"; }
  fail() { echo "FAIL $1: $2"; fails=$((fails + 1)); }
  tmp=$(mktemp -d) || return 2
  if [ -n "$commit" ] && [ "$(release "$foundation" "$version")" = "$commit" ]; then ok release
  else fail release "tag $version in $foundation is not release commit $commit; fetch the release or fix the pin"; fi

  if git -C "$foundation" archive "$commit" AGENTS.md skills instance.sh 2>/dev/null | tar xf - -C "$tmp" 2>/dev/null && [ -s "$tmp/AGENTS.md" ]; then
    [ -n "$runtimes" ] || fail runtimes "none listed in $conf"
    for r in $runtimes; do
      f=$(instructions "$r"); s=$(skill_root "$r")
      [ -n "$f" ] || { fail "$r" "unknown runtime; add it to instance.sh"; continue; }
      # The shared rules must be the whole tail of the file: from their own heading to the end.
      want=$(cat "$tmp/AGENTS.md")
      got=$(awk -v h="$(head -n 1 "$tmp/AGENTS.md")" '$0 == h { on = 1 } on' "$f" 2>/dev/null)
      # Gemini's input goes to Google, so its file must hold the shared rules and nothing else.
      [ "$r" != gemini ] || { got=""; ! cmp -s "$tmp/AGENTS.md" "$f" || got=$want; }
      [ "$got" = "$want" ] && ok "$r instructions" || fail "$r instructions" "$f does not $([ "$r" = gemini ] && echo "hold exactly" || echo "end with") the $version rules"
      bad=""
      for d in "$tmp"/skills/*; do diff -r "$d" "$s/${d##*/}" >/dev/null 2>&1 || bad="$bad ${d##*/}"; done
      [ -z "$bad" ] && ok "$r skills" || fail "$r skills" "missing or edited in $s:$bad"
    done
    cmp -s "$tmp/instance.sh" "$here/instance.sh" || echo "note this instance.sh is not the one in $version"
  else
    fail content "cannot read $commit from $foundation"
  fi
  core=$fails

  if [ ! -f "$lock" ]; then fail capabilities "no $lock"
  elif ! got=$(list_capabilities); then fail capabilities "listing them failed, so nothing was compared"
  else
    want=$(grep -v '^#' "$lock" | grep . | LC_ALL=C sort -u)
    # Compare the lists themselves; diff only describes the difference.
    [ "$got" = "$want" ] && ok capabilities || fail capabilities "differs from the approved list; review, then update capabilities.lock
$(diff <(echo "$want") <(echo "$got") | grep '^[-+<>]')"
  fi

  if [ -z "$source" ]; then echo "none config: no source= in $conf, so instance text and settings were not checked"; unchecked=" (config not checked)"
  elif ! command -v chezmoi >/dev/null 2>&1; then fail config "chezmoi is not installed, so config drift is unknown"
  elif ! bad=$(git -C "$source" status --porcelain -- "$(chezmoi -S "$source" source-path)" 2>&1) || [ -n "$bad" ]; then fail config "the instance source has uncommitted changes
$bad"
  elif ! grep -qx "commit = \"$commit\"" "$(pin_file)"; then fail config "$(pin_file) does not pin the installed release"
  elif bad=$(chezmoi -S "$source" status 2>/dev/null) && [ -z "$bad" ] && chezmoi -S "$source" verify >/dev/null 2>&1; then ok config
  else fail config "run: chezmoi diff
$bad"; fi
  rm -rf "$tmp"
  echo "$([ $fails -eq 0 ] && echo "PASS$unchecked" || echo NOT READY)  instance $name$([ -z "$source" ] || echo "@$(git -C "$source" rev-parse --short HEAD 2>/dev/null)") · foundation $version ($(printf %.12s "$commit"))"
  [ $fails -eq 0 ]
}

pin_file() { echo "$(chezmoi -S "$source" source-path 2>/dev/null)/.chezmoidata/foundation.toml"; }
owned() { # <commit>: sets targets to every path that release supplies
  local r s
  targets=("$HOME/.config/agent-foundation")
  for r in $runtimes; do
    targets+=("$(instructions "$r")")
    for s in $(skills_in "$1"); do targets+=("$(skill_root "$r")/$s"); done
  done
}
render() { # <version> <commit> <dir>: what this instance would install for that release, whatever the pin says
  owned "$2"; mkdir -p "$3"
  chezmoi -S "$source" --override-data "{\"foundation\":{\"version\":\"$1\",\"commit\":\"$2\"}}" \
    archive --format tar "${targets[@]}" | tar xmf - -C "$3"
}
install_release() { # <commit>: delete skills it lacks, write everything it supplies. Only after replaceable() passed
  local c s r root
  for c in $known; do for s in $(skills_in "$c"); do
    git -C "$foundation" cat-file -e "$1:skills/$s" 2>/dev/null || for r in $runtimes; do root=$(skill_root "$r"); rm -rf "${root:?}/${s:?}"; done
  done; done
  owned "$1"; chezmoi -S "$source" apply --no-tty --force "${targets[@]}" </dev/null
}
replaceable() { # <rendered releases>: every file in the way must be byte-identical to one of their copies
  local all=$1 c p f files d hit
  for c in $known; do owned "$c"; printf '%s\n' "${targets[@]}"; done | sort -u > "$all.paths"
  while IFS= read -r p; do
    [ -e "$p" ] || [ -L "$p" ] || continue
    [ -z "$(find "$p" -name $'*\n*' 2>/dev/null)" ] || { echo "$p has a file name with a line break"; }
    files=$(find "$p" ! -type d) || { echo "$p can't be read"; continue; }
    while IFS= read -r f; do
      hit=""
      for d in "$all"/*; do [ -L "$f" ] || ! cmp -s "$d/${f#"$HOME"/}" "$f" || hit=1; done
      [ -z "$f" ] || [ -n "$hit" ] || echo "$f"
    done <<<"$files"
  done < "$all.paths"
}

upgrade() { # <tag>. Safe to interrupt: run the same command again
  local tag=$1 new pin was old mid midv bad tmp p core=0 known
  local -a targets
  new=$(release "$foundation" "$tag") || die "no release $tag in $foundation; fetch it first"
  [ -n "$source" ] || die "no source in $conf; upgrade with the tool that installed it, then run verify"
  for p in $runtimes; do [ -n "$(skill_root "$p")" ] || die "unknown runtime $p in $conf"; done
  pin=$(pin_file)
  field() { sed -n "s/^$1 = \"\(.*\)\"$/\1/p"; }
  # The committed pin is the last good release; the file may name another if an upgrade was interrupted.
  was=$(git -C "$source" show "HEAD:./${pin#"$source"/}" | field commit); old=$(git -C "$source" show "HEAD:./${pin#"$source"/}" | field version)
  mid=$(field commit < "$pin"); midv=$(field version < "$pin")
  [ -n "$was" ] && [ "$(release "$foundation" "$old")" = "$was" ] || die "the committed pin in $pin is not a release in $foundation"
  [ "$(release "$foundation" "$midv")" = "$mid" ] || die "$pin was edited by hand; undo that first"
  known=$(printf '%s\n' "$was" "$mid" "$new" | sort -u)

  tmp=$(mktemp -d) || die "no temp folder"; trap "rm -rf '$tmp'" EXIT   # expanded now: $tmp is local
  render "$old" "$was" "$tmp/r/was" && render "$midv" "$mid" "$tmp/r/mid" || die "can't render the installed release; run: chezmoi diff"
  render "$tag" "$new" "$tmp/r/new" || echo "note: $tag does not render completely" >&2
  bad=$(replaceable "$tmp/r")
  [ -z "$bad" ] || die "these files are yours or were edited, and $tag would replace them. Nothing was changed. Move your own files out first: chezmoi apply deletes extra files in these skill folders without asking. If what is left comes from your change to the instance, check chezmoi diff, then run chezmoi apply:
$bad"

  write_pin "$pin" "$tag" "$new" || die "cannot write $pin; nothing was changed"
  if install_release "$new" && load; then
    verify >/dev/null
    if [ "$core" -eq 0 ] && [ "$version" = "$tag" ] && [ "$commit" = "$new" ]; then
      git -C "$source" diff --quiet HEAD -- "$pin" || git -C "$source" commit -q -m "foundation $old -> $tag" -- "$pin" ||
        die "$tag is installed, but git could not record it (see above); fix that, then run this again"
      verify || echo "$tag itself is installed correctly; the drift above is separate"
      echo "now on $tag"; return 0
    fi
  fi
  echo "instance: $tag failed; restoring $old" >&2
  git -C "$source" checkout -q HEAD -- "$pin"
  install_release "$was" && load; verify
  [ "$core" -eq 0 ] && [ "$commit" = "$was" ] || die "restore failed; run: chezmoi diff"
  exit 1
}

init() { # <dir> <tag> <name>
  local commit p; local -a targets
  [ ! -e "$1" ] || die "$1 already exists"
  [[ $3 =~ ^[A-Za-z0-9_-]+$ ]] || die "use letters, digits, - and _ in the name"
  commit=$(release "$here" "$2") || die "no release $2 in $here"
  mkdir -p "$1" && git -C "$here" archive "$commit" starter | tar xf - -C "$1" --strip-components 1 || die "could not copy starter/"
  write_pin "$1/.chezmoidata/foundation.toml" "$2" "$commit" || die "could not write the pin"
  sed "s/^name = .*/name = \"$3\"/" "$1/.chezmoidata/instance.toml" > "$1/n" && mv "$1/n" "$1/.chezmoidata/instance.toml"
  git -C "$1" init -q && echo "created $1; next: edit .chezmoitemplates/instance.md, commit, then chezmoi -S $1 diff"
  foundation=$here; runtimes="claude codex"; owned "$commit"
  for p in "${targets[@]:1}"; do
    [ ! -e "$p" ] || echo "WARNING: applying will replace $p; move anything you want to keep first"
  done
}

case ${1:-} in
  verify) load; verify ;;
  capabilities) load; echo "# What agents can load on this machine beyond the foundation. Listed means reviewed."; list_capabilities ;;
  upgrade) [ $# -eq 2 ] || die "usage: instance.sh upgrade <tag>"; load; upgrade "$2" ;;
  init) [ $# -eq 4 ] || die "usage: instance.sh init <new source dir> <tag> <name>"; init "$2" "$3" "$4" ;;
  *) sed -n '2,8s/^# \{0,1\}//p' "$0"; exit 2 ;;
esac
