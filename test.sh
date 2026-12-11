#!/usr/bin/env bash

set -euo pipefail

function layoutz {
    # [3]<&0
    # [4]>&1
    cabal run -- "${@}"
    #
}

function oneshot {
    find tests/ -name '*.json' | xargs jq -c '.' -- | cabal run oneshot
}

function seconds {
    date '+%s'
}

function memFree {
    grep MemFree </proc/meminfo | sed 's/^MemFree:\s\+\([0-9]\+\) kB$/\1/'
}

function free_memory {
    local -a pts
    hexdump -d /dev/urandom | while IFS='  ' read offset i x
    do
        pts+=("[$(seconds), $(memFree)]")

        if test "${#pts[@]}" -gt 100
        then
            pts=("${pts[@]:1}")
        fi

        for i in "${pts[@]}"
        do
            echo "${i}"
        done | jq \
          -nc \
          '["plotLine", 50, 5, [[inputs], "Free Memory", "Red"]]'
        sleep 0.25
    done | layoutz dashboard
}

function spintest_dashboard {
    seq 100 \
        | \
    while read i
    do
        jq -nc '["spinner", "Test", $phase, "Dots"]' --argjson phase "${i}"
        sleep 0.1
    done | layoutz dashboard
}

"${@}"
