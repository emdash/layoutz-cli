#/usr/bin/env bash

set -euo pipefail

TASKS_DIR="${HOME}/.tasks"
TASKS="${TASKS_DIR}/tasks"
SELECTED="${TASKS_DIR}/selected"
COMPLETED="${TASKS_DIR}/completed"

function initTasks {
  echo "Process data|✅|15"
  echo "Generate reports|📋|20"
  echo "Backup files|📋|12"
  echo "Sync with server|📋|18"
  echo "Clean temp files|📋|8"
  echo "Update documentation|📋|10"
}

function init {
    mkdir -p "${TASKS_DIR}"
    test -e "${TASKS}"   || initTasks > "${TASKS}"
    test -e "${SELECTED}" || echo 0 > "${SELECTED}"
}

function enumerate {
    local -i i=0

    while IFS='' read -r line
    do
        echo "${i}|${line}"
        i="$((${i} + 1))"
    done
}

function taskList {
    local i task emoji _
    read -r selected < "${SELECTED}"

    enumerate < "${TASKS}" | while IFS='|' read i task emoji _
    do
        if test "${i}" = "${selected}"
        then
            jq -n '["fg", "Cyan", ["text", $task]]' --arg task "> ${emoji}${task}"
        else
            jq -n '["text", $task]' --arg task "  ${emoji}${task}"
        fi
    done
}

function taskManager {
    taskList | jq -nc '["section", "Task Manager", inputs]'
}

function status {
    jq -nc \
       '["section", "Status", ["text", "Completed: \($count) / \($total)"]]' \
       --arg count "$(grep '✅' < "${TASKS}" | wc -l)" \
       --arg total "$(wc -l < "${TASKS}")"
}

function controls {
    { echo "↑/↓ or W/S - Navigate"
      echo "Enter - Start task"
      echo "A - Add new task"
    } | jq -nRc '["ul"] + [inputs | ["text", .]]'
}

function render {
    { taskManager
      status
      controls
    } | jq -nc '["vstack", input, ["br"], input, ["br"], input]'
}


"${@}"
