#!/bin/sh

# Exercise Kitty image ID allocation, targeted deletion and grid IDs.

[ "x${srcdir}" = "x" ] && srcdir="."
. "${srcdir}/chafa-tool-test-common.sh"

ESC=$(printf '\033')
img1="${top_srcdir}/tests/data/good/card-32c-noalpha.png"
img2="${top_srcdir}/tests/data/good/card-full-noalpha.png"

tmpdir=$(mktemp -d "${TMPDIR:-/tmp}/chafa-kitty-image-XXXXXX")
trap 'rm -rf "$tmpdir"' EXIT HUP INT TERM

mkdir -p "$tmpdir/cache-native" "$tmpdir/home-native" \
         "$tmpdir/cache-tmux" "$tmpdir/home-tmux" \
         "$tmpdir/cache-grid" "$tmpdir/home-grid" \
         "$tmpdir/cache-watch" "$tmpdir/home-watch"

# The new options are part of the CLI and do not disturb help/version.
"$tool" --help >"$tmpdir/help.out" 2>"$tmpdir/help.err" || exit $?
grep -q -- "--image-id=ID" "$tmpdir/help.out" || {
    echo "missing --image-id in help" >&2
    exit 1
}
grep -q -- "--remove-image" "$tmpdir/help.out" || {
    echo "missing --remove-image in help" >&2
    exit 1
}
"$tool" --version >/dev/null || exit $?

# Explicit native output carries the requested image ID.
TERM=xterm-kitty HOME="$tmpdir/home-native" XDG_CACHE_HOME="$tmpdir/cache-native" \
    "$tool" --probe=off -f kitty --image-id 42 -s 4x2 --animate no "$img1" \
    >"$tmpdir/explicit.bin" 2>"$tmpdir/explicit.err" || {
        cat "$tmpdir/explicit.err" >&2
        exit 1
    }
grep -aq "${ESC}_Ga=T,i=42," "$tmpdir/explicit.bin" || {
    echo "explicit Kitty output did not contain i=42" >&2
    exit 1
}

# Removal emits one delete-by-ID command and nothing else.
TERM=xterm-kitty HOME="$tmpdir/home-native" XDG_CACHE_HOME="$tmpdir/cache-native" \
    "$tool" --probe=off -f kitty --image-id 42 --remove-image \
    >"$tmpdir/delete.bin" 2>"$tmpdir/delete.err" || {
        cat "$tmpdir/delete.err" >&2
        exit 1
    }
printf '%s' "${ESC}_Ga=d,d=I,i=42,q=2${ESC}\\" >"$tmpdir/delete.expected"
cmp "$tmpdir/delete.expected" "$tmpdir/delete.bin" || {
    echo "native delete sequence mismatch" >&2
    od -An -tx1c "$tmpdir/delete.bin" >&2
    exit 1
}

# The same targeted delete is escaped and wrapped for tmux.
TERM=tmux-256color HOME="$tmpdir/home-tmux" XDG_CACHE_HOME="$tmpdir/cache-tmux" \
    "$tool" --probe=off -f kitty --passthrough tmux --image-id 7 --remove-image \
    >"$tmpdir/delete-tmux.bin" 2>"$tmpdir/delete-tmux.err" || {
        cat "$tmpdir/delete-tmux.err" >&2
        exit 1
    }
printf '%s' "${ESC}Ptmux;${ESC}${ESC}_Ga=d,d=I,i=7,q=2${ESC}${ESC}\\${ESC}\\" \
    >"$tmpdir/delete-tmux.expected"
cmp "$tmpdir/delete-tmux.expected" "$tmpdir/delete-tmux.bin" || {
    echo "tmux delete sequence mismatch" >&2
    od -An -tx1c "$tmpdir/delete-tmux.bin" >&2
    exit 1
}

# Missing ID and non-Kitty formats are rejected.
if TERM=xterm-kitty "$tool" --probe=off -f kitty --remove-image \
        >"$tmpdir/no-id.out" 2>"$tmpdir/no-id.err"; then
    echo "--remove-image without --image-id unexpectedly succeeded" >&2
    exit 1
fi
grep -q -- "--image-id=ID" "$tmpdir/no-id.err" || {
    echo "missing useful error for --remove-image without ID" >&2
    exit 1
}
if TERM=xterm-kitty "$tool" --probe=off -f symbols --image-id 3 --animate no "$img1" \
        >"$tmpdir/bad-format.out" 2>"$tmpdir/bad-format.err"; then
    echo "--image-id with symbols unexpectedly succeeded" >&2
    exit 1
fi
grep -q "Kitty graphics format" "$tmpdir/bad-format.err" || {
    echo "missing format validation error" >&2
    exit 1
}

# Two concurrent native previews sharing one cache must receive different IDs.
pids=""
for i in 1 2; do
    TERM=xterm-kitty HOME="$tmpdir/home-native" XDG_CACHE_HOME="$tmpdir/cache-native" \
        "$tool" --probe=off -f kitty -s 4x2 --animate no "$img1" \
        >"$tmpdir/concurrent-$i.bin" 2>"$tmpdir/concurrent-$i.err" &
    pids="$pids $!"
done

wait_status=0
for pid in $pids; do
    wait "$pid" || wait_status=1
done
[ "$wait_status" -eq 0 ] || {
    cat "$tmpdir/concurrent-1.err" "$tmpdir/concurrent-2.err" >&2
    exit 1
}

id1=$(grep -a -o "${ESC}_Ga=T,i=[0-9]*," "$tmpdir/concurrent-1.bin" | head -n 1 \
      | sed 's/.*i=//; s/,//')
id2=$(grep -a -o "${ESC}_Ga=T,i=[0-9]*," "$tmpdir/concurrent-2.bin" | head -n 1 \
      | sed 's/.*i=//; s/,//')
[ -n "$id1" ] && [ -n "$id2" ] || {
    echo "concurrent native output lacked explicit IDs" >&2
    exit 1
}
[ "$id1" != "$id2" ] || {
    echo "concurrent native previews reused ID $id1" >&2
    exit 1
}

# Two concurrent tmux/Unicode previews use distinct 8-bit placeholder IDs.
pids=""
for i in 1 2; do
    TERM=tmux-256color HOME="$tmpdir/home-tmux" XDG_CACHE_HOME="$tmpdir/cache-tmux" \
        "$tool" --probe=off -f kitty --passthrough tmux -s 4x2 --animate no "$img1" \
        >"$tmpdir/concurrent-tmux-$i.bin" 2>"$tmpdir/concurrent-tmux-$i.err" &
    pids="$pids $!"
done

wait_status=0
for pid in $pids; do
    wait "$pid" || wait_status=1
done
[ "$wait_status" -eq 0 ] || {
    cat "$tmpdir/concurrent-tmux-1.err" "$tmpdir/concurrent-tmux-2.err" >&2
    exit 1
}

tid1=$(grep -a -o "i=[0-9]*" "$tmpdir/concurrent-tmux-1.bin" | head -n 1 | cut -d= -f2)
tid2=$(grep -a -o "i=[0-9]*" "$tmpdir/concurrent-tmux-2.bin" | head -n 1 | cut -d= -f2)
[ -n "$tid1" ] && [ -n "$tid2" ] || {
    echo "concurrent tmux output lacked IDs" >&2
    exit 1
}
[ "$tid1" != "$tid2" ] || {
    echo "concurrent tmux previews reused ID $tid1" >&2
    exit 1
}
[ "$tid1" -ge 1 ] && [ "$tid1" -le 255 ] \
    && [ "$tid2" -ge 1 ] && [ "$tid2" -le 255 ] || {
        echo "tmux placeholder IDs out of range: $tid1 $tid2" >&2
        exit 1
    }

# A single-process grid must give each tile a distinct ID.
TERM=xterm-kitty HOME="$tmpdir/home-grid" XDG_CACHE_HOME="$tmpdir/cache-grid" \
    "$tool" --probe=off -f kitty --grid 2x1 -s 20x10 --animate no \
    "$img1" "$img2" >"$tmpdir/grid.bin" 2>"$tmpdir/grid.err" || {
        cat "$tmpdir/grid.err" >&2
        exit 1
    }
grid_ids=$(grep -a -o "${ESC}_Ga=T,i=[0-9]*," "$tmpdir/grid.bin" \
           | sed 's/.*i=//; s/,//' | sort -n)
grid_count=$(printf '%s\n' "$grid_ids" | wc -l)
grid_unique=$(printf '%s\n' "$grid_ids" | sort -u | wc -l)
[ "$grid_count" -ge 2 ] || {
    echo "grid did not contain at least two Kitty images: $grid_count" >&2
    exit 1
}
[ "$grid_count" -eq "$grid_unique" ] || {
    echo "grid reused image IDs: $grid_ids" >&2
    exit 1
}

# Explicit grid IDs ascend from the requested base.
TERM=xterm-kitty HOME="$tmpdir/home-grid" XDG_CACHE_HOME="$tmpdir/cache-grid" \
    "$tool" --probe=off -f kitty --grid 2x1 --image-id 10 -s 20x10 --animate no \
    "$img1" "$img2" >"$tmpdir/grid-explicit.bin" 2>"$tmpdir/grid-explicit.err" || {
        cat "$tmpdir/grid-explicit.err" >&2
        exit 1
    }
grep -aq "${ESC}_Ga=T,i=10," "$tmpdir/grid-explicit.bin" || {
    echo "explicit grid did not start at ID 10" >&2
    exit 1
}
grep -aq "${ESC}_Ga=T,i=11," "$tmpdir/grid-explicit.bin" || {
    echo "explicit grid did not allocate ascending ID 11" >&2
    exit 1
}

# A --watch session reuses one ID for all refreshes and releases that ID
# when terminated gracefully.
TERM=xterm-kitty HOME="$tmpdir/home-watch" XDG_CACHE_HOME="$tmpdir/cache-watch" \
    "$tool" --probe=off -f kitty -s 4x2 --animate no --duration 5 --watch "$img1" \
    >"$tmpdir/watch.bin" 2>"$tmpdir/watch.err" &
watch_pid=$!

sleep 1
kill -TERM "$watch_pid" 2>/dev/null || true
wait "$watch_pid" || {
    echo "watch process did not exit cleanly after SIGTERM" >&2
    cat "$tmpdir/watch.err" >&2
    exit 1
}

watch_id_count=$(grep -a -o "${ESC}_Ga=T,i=[0-9]*," "$tmpdir/watch.bin" | wc -l)
watch_unique_ids=$(grep -a -o "${ESC}_Ga=T,i=[0-9]*," "$tmpdir/watch.bin" \
                   | sed 's/.*i=//; s/,//' | sort -u)
watch_unique_count=$(printf '%s\n' "$watch_unique_ids" | wc -l)
[ "$watch_id_count" -ge 2 ] || {
    echo "watch did not redraw multiple frames: $watch_id_count" >&2
    cat "$tmpdir/watch.err" >&2
    exit 1
}
[ "$watch_unique_count" -eq 1 ] || {
    echo "watch reused multiple IDs: $watch_unique_ids" >&2
    exit 1
}

watch_id=$(printf '%s\n' "$watch_unique_ids" | head -n 1)
watch_delete=$(printf '%s' "${ESC}_Ga=d,d=I,i=$watch_id,q=2${ESC}\\")
grep -aqF "$watch_delete" "$tmpdir/watch.bin" || {
    echo "watch exit did not delete its stable image ID $watch_id" >&2
    tail -c 200 "$tmpdir/watch.bin" | od -An -tx1c >&2
    exit 1
}

exit 0
