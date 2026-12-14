#!/usr/bin/env bash

set -euo pipefail

# echo lines from stdin to stdout with given delay between each line.
function delay {
    while IFS='' read -r i
    do
        echo "${i}"
        sleep "${1}"
    done
}

# run layoutz-cli via cabal
function layoutz {
    cabal run -- "${@}"
}

# run one shot tests
function oneshot {
    local ex
    find tests/ -name '*.json' | while IFS='' read -r ex
    do
        layoutz oneshot < "${ex}"
    done
}

# get the epoch time in seconds
function seconds {
    date '+%s'
}

# get the current free memory usage
function memFree {
    grep MemFree </proc/meminfo | sed 's/^MemFree:\s\+\([0-9]\+\) kB$/\1/'
}

# run the free_memory graph example.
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
    done | layoutz -a center dashboard
}

# Run the spinner example.
function spinner {
    seq 100 \
        | delay 0.1 \
        | jq --unbuffered -c '["spinner", "Test", ., "Dots"]' \
        | layoutz dashboard
}

if test -v 1
then
    "${@}"
else
    echo "Usage: $0 spinner     - spinner example"
    echo "       $0 free_memory - free memory usage chart"
    echo "       $0 oneshot     - oneshot render all test files in 'tests/'"
fi
