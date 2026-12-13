#!/usr/bin/env bash

set -euo pipefail

declare renderpid

# JQ script to generate the next frame of the UI.
#
# Each line of input is expected to be a single integer representing
# the current count.
#
# Pressing Enter will send an "inc" message back to layoutz.
# Pressing Delete or Backspace will send a "dec" messge.
function jqprog { cat <<EOF
    ["onKey",
     [
       ["Enter",  ["Msg", "inc"]],
       ["Delete", ["Msg", "dec"]]
     ],
     ["row", ["text", "Count:"], ["text", "\(.)"]]
    ]
EOF
}

# Mainloop
function main {
    local -i count=0
    local line

    # Output the initial frame
    echo "${count}"

    # Read messages from stdin.
    while IFS='' read -r line
    do
        # Update state in response to message
        case "${line}" in
             "\"inc\"") count="$(("${count}" + 1))";;
             "\"dec\"") count="$(("${count}" - 1))";;
        esac

        # Output the next state.
        echo "${count}"
    done
}

# Run the mainloop, passing the output through JQ, which expands the
# single integer into the entire UI.
main | jq --unbuffered -c -f <(jqprog)
