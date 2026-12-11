#!/usr/bin/env bash
# Workspaces: private copies of the project so agents can work in parallel
# without a repository.
#
#   tools/ws.sh new <name>      copy the project to work/<name>/ and keep a
#                               base snapshot in work/.base/<name>/
#   tools/ws.sh merge <name>    bring the workspace's changes into the main copy
#   tools/ws.sh update <name>   bring the main copy's changes into the workspace
#   tools/ws.sh status <name>   list files the workspace changed
#   tools/ws.sh list            list workspaces
#   tools/ws.sh rm <name>       delete a workspace and its snapshot
#
# merge / update are 3-way per file: a file changed only on one side is
# copied; a file changed on both sides is merged with `git merge-file`.
# If ANY file conflicts nothing is applied: the merged files with conflict
# markers are written to work/.conflicts/<name>/ and listed. After a
# successful merge or update the snapshot is moved forward.
# Not copied: work/ build/ saves/ .locks/ and *.exe *.obj files.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MAIN="${HERE%%/work/*}"
WORK="$MAIN/work"

die() { echo "ws.sh: $*" >&2; exit 2; }

# new / merge / update / rm run one at a time (several agents call this)
case "${1:-}" in
    new|merge|update|rm)
        mkdir -p "$MAIN/.locks"
        waited=0
        until mkdir "$MAIN/.locks/ws.lock" 2>/dev/null; do
            sleep 1
            waited=$((waited + 1))
            [ "$waited" -ge 150 ] && die "workspace lock still held: $MAIN/.locks/ws.lock"
        done
        trap 'rmdir "$MAIN/.locks/ws.lock" 2>/dev/null' EXIT INT TERM
        ;;
esac

# list project files of directory $1, relative, sorted
files_of() {
    ( cd "$1" && find . -type f \
        -not -path './work/*' -not -path './build/*' -not -path './saves/*' -not -path './play/*' \
        -not -path './.locks/*' -not -name '*.exe' -not -name '*.obj' \
        | sed 's|^\./||' | sort )
}

# copy the project files of $1 into $2 (which is emptied first)
snapshot() {
    rm -rf "$2"
    mkdir -p "$2"
    files_of "$1" | while IFS= read -r f; do
        mkdir -p "$2/$(dirname "$f")"
        cp -p "$1/$f" "$2/$f"
    done
}

same() { cmp -s "$1" "$2"; }

# merge3 TARGET BASE OTHER NAME: apply OTHER's changes since BASE to TARGET
merge3() {
    local target="$1" base="$2" other="$3" name="$4"
    local stage conflicts
    stage="$(mktemp -d)"
    conflicts="$WORK/.conflicts/$name"
    rm -rf "$conflicts"
    : > "$stage/.ops"
    : > "$stage/.conflicts"
    { files_of "$base"; files_of "$other"; } | sort -u | while IFS= read -r f; do
        local b="$base/$f" o="$other/$f" t="$target/$f"
        if [ -f "$o" ] && [ -f "$b" ] && same "$o" "$b"; then
            continue                                   # untouched in OTHER
        fi
        if [ ! -f "$o" ]; then                         # OTHER deleted it
            if [ ! -f "$t" ]; then continue; fi
            if same "$t" "$b"; then echo "delete $f" >> "$stage/.ops"
            else echo "$f (deleted on one side, changed on the other)" >> "$stage/.conflicts"; fi
            continue
        fi
        if [ -f "$t" ] && same "$t" "$o"; then continue; fi   # already equal
        if [ ! -f "$t" ]; then
            if [ -f "$b" ]; then
                echo "$f (changed on one side, deleted on the other)" >> "$stage/.conflicts"
            else
                echo "copy $f" >> "$stage/.ops"          # new file
            fi
            continue
        fi
        if [ -f "$b" ] && same "$t" "$b"; then
            echo "copy $f" >> "$stage/.ops"              # only OTHER changed it
            continue
        fi
        # both changed (or both added): 3-way text merge on LF copies
        mkdir -p "$stage/$(dirname "$f")"
        tr -d '\r' < "$t" > "$stage/.t"
        tr -d '\r' < "$o" > "$stage/.o"
        if [ -f "$b" ]; then tr -d '\r' < "$b" > "$stage/.b"; else : > "$stage/.b"; fi
        if git merge-file -p -L target -L base -L "$name" "$stage/.t" "$stage/.b" "$stage/.o" > "$stage/$f" 2>/dev/null; then
            echo "merged $f" >> "$stage/.ops"
        else
            mkdir -p "$conflicts/$(dirname "$f")"
            cp "$stage/$f" "$conflicts/$f"
            echo "$f" >> "$stage/.conflicts"
        fi
    done
    if [ -s "$stage/.conflicts" ]; then
        echo "ws.sh: CONFLICTS - nothing was applied. Files with conflict markers are in"
        echo "  $conflicts/"
        sed 's/^/  conflict: /' "$stage/.conflicts"
        rm -rf "$stage"
        return 1
    fi
    while read -r op f; do
        case "$op" in
            delete) rm -f "$target/$f"; echo "  deleted $f" ;;
            copy)   mkdir -p "$target/$(dirname "$f")"; cp -p "$other/$f" "$target/$f"; echo "  copied  $f" ;;
            merged) cp "$stage/$f" "$target/$f"; echo "  merged  $f" ;;
        esac
    done < "$stage/.ops"
    [ -s "$stage/.ops" ] || echo "  nothing to apply"
    rm -rf "$stage"
    return 0
}

cmd="${1:-}"
name="${2:-}"
case "$cmd" in
    new)
        [ -n "$name" ] || die "usage: ws.sh new <name>"
        [ -e "$WORK/$name" ] && die "work/$name already exists"
        snapshot "$MAIN" "$WORK/.base/$name"
        snapshot "$WORK/.base/$name" "$WORK/$name"
        echo "ws.sh: created work/$name ($(files_of "$WORK/$name" | wc -l) files)"
        ;;
    merge)
        [ -d "$WORK/$name" ] || die "no workspace work/$name"
        echo "ws.sh: merging work/$name into the main copy"
        merge3 "$MAIN" "$WORK/.base/$name" "$WORK/$name" "$name" || exit 1
        snapshot "$WORK/$name" "$WORK/.base/$name"
        ;;
    update)
        [ -d "$WORK/$name" ] || die "no workspace work/$name"
        echo "ws.sh: bringing main changes into work/$name"
        merge3 "$WORK/$name" "$WORK/.base/$name" "$MAIN" "main" || exit 1
        snapshot "$MAIN" "$WORK/.base/$name"
        ;;
    status)
        [ -d "$WORK/$name" ] || die "no workspace work/$name"
        { files_of "$WORK/.base/$name"; files_of "$WORK/$name"; } | sort -u | while IFS= read -r f; do
            if [ ! -f "$WORK/$name/$f" ]; then echo "deleted  $f"
            elif [ ! -f "$WORK/.base/$name/$f" ]; then echo "added    $f"
            elif ! same "$WORK/$name/$f" "$WORK/.base/$name/$f"; then echo "changed  $f"; fi
        done
        ;;
    list)
        [ -d "$WORK" ] && find "$WORK" -mindepth 1 -maxdepth 1 -type d -not -name '.*' -printf '%f\n'
        ;;
    rm)
        [ -n "$name" ] || die "usage: ws.sh rm <name>"
        rm -rf "$WORK/$name" "$WORK/.base/$name" "$WORK/.conflicts/$name"
        echo "ws.sh: removed work/$name"
        ;;
    *)
        sed -n '2,20p' "$0"
        exit 2
        ;;
esac
