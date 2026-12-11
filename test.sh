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
