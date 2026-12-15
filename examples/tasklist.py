#! /usr/bin/env python3

import json
import os
import sys

tasks = [
    ("Backup files", 12),
    ("Sync with server", 18),
    ("Clean temp files", 21),
    ("Update documentation", 10)
]
selected = 0
completed = set()
spinFrame = 0
addingTask = False
newTaskName = None
newTaskDuration = None
taskDurations = []
loadProgress = None
loadingTaskIdx = None
isLoading = False

def cursorIf(x):
    if x: return "_"
    else: return ""

def text(s): return ["text", s]
def vstack(*content): return ["vstack", *content]
def box(title, *content): return ["box", title, *content]
def section(title, *content): return ["section", title, *content]
def br(): return ["br"]
def fg(color, content): return ["fg", color, content]
def ul(*items): return ["ul", *items]

def taskEmoji(i):
    if i in completed:
        # return chr(0x2705)
        return chr(0x2611)
    elif isLoading and loadingTaskIdx == i:
        return chr(0x26a1)
    else:
        # XXX: unicode compat issues prevent this codepoint from working.
        #
        # This is caused by round-tripping though JSON, which uses
        # surrogate pair encoding?. The issue only appears when `run`
        # handles rendering. Using `--oneshot` works with
        # `ensure_ascii=True`, but is still broken when `False`. Just
        # in a different way.
        #
        # `ensure_ascii=False` is completely unusable in fullscreen
        # mode.  return chr(0x1f4cb)
        return chr(0x2610)

def taskMarker(i):
    if idx == selected: return
    else: return "  "

def renderTask(i, task):
    if i == selected:
        return fg("Cyan", text(f"► {taskEmoji(i)} {task[0]}"))
    else:
        return text(f"  {taskEmoji(i)} {task[0]}")

def taskManager():
    return section(
        "Task Manager",
        *(renderTask(*t) for t in enumerate(tasks))
    )

def render():
    if addingTask:
        return vstack(
            taskManager(),
            br(),
            box("Add New Task",
                text(f"Task Name: {newTaskName}{cursorIf(not newTaskDuration)}"),
                text(f"Duration (steps): {newTaskDuration}{cursorIf(newTaskDuration)}"),
                br(),
                text("Type name (letters), then duration (digits)"),
                text("Enter/Tab to add, ESC to cancel")
            )
        )
    elif isLoading:
        task = tasks[loadingTaskIdx]
        taskName = task[0]
        duration = task[1]
        try:
            progress = int(loadProgress) / duration
        except ValueError:
            progress = 0

        return vstack(
            taskManager(),
            br(),
            ["spinner", "Processing...", spinFrame, "Dots"],
            ["inlineBar", taskName, progress],
            text(f"Progress: {loadProgress} / {duration}")
        )
    else:
        ncomp = len(completed)
        total = len(tasks)
        if ncomp == total:
            msg = "All Tasks completed!"
        else:
            msg = "Select a task and press enter to start"
        return vstack(
            taskManager(),
            br(),
            section(
                "Status",
                text(f"Completed: {ncomp} / {total}"),
                br(),
                fg("Green", text(msg))
            ),
            br(),
            section(
                "Controls",
                text("↑/↓ or W/S - Navigate"),
                text("Enter - Start task"),
                text("A - Add new task"),
            )
        )

def handlers(content):
    if addingTask:
        handlers = [
            ["Enter",        ["msg", "confirmTask"]],
            ["Tab",          ["msg", "confirmTask"]],
            ["Escape",       ["msg", "cancelAdd"]],
            ["Backspace",    ["msg", "deleteChar"]],
            [["Char", "$c"], ["msg", ["typeChar", "$c"]]],
        ]
    elif isLoading:
        handlers = [
            ["Escape",       ["msg", "cancelLoading"]],
            # We don't have a way to get animation updates. For now,
            # the user can just mash the keyboard to simulate this.
            [["Char", "$_"], ["msg", "advance"]],
        ]
    else:
        handlers = [
            ["Up",          ["msg", "moveUp"]],
            ["Down",        ["msg", "moveDown"]],
            ["Enter",       ["msg", "startTask"]],
            [["Char", "a"], ["msg", "toggleAdd"]],
            [["Char", "A"], ["msg", "toggleAdd"]],
            ["Escape",      "quit"]
        ]
    return ["onKey", handlers, content]

def present():
    json.dump(handlers(render()), sys.stdout, ensure_ascii=True)
    sys.stdout.write('\n')
    sys.stdout.flush()

# Main loop: Update state in respond to messages received on stdin.
present()
for line in sys.stdin:
    cmd = json.loads(line)
    match cmd:
        case "moveUp":
            if not addingTask and not isLoading:
                selected = (selected - 1) % len(tasks)
        case "moveDown":
            if not addingTask and not isLoading:
                selected = (selected + 1) % len(tasks)
        case "startTask":
            if not any((addingTask, isLoading, selected in completed)):
                isLoading = True
                loadProgress = 0
                loadingTaskIdx = selected
                spinFrame = 0
                addingTask = False
                newTaskName = ""
        case "cancelLoading":
            isLoading = False
            loadProgress = 0
        case "advance":
            newProgress = loadProgress + 1
            duration = tasks[selected][1]
            if newProgress >= duration:
                isLoading = False
                loadProgress = 0
                completed.add(loadingTaskIdx)
            else:
                loadProgress = newProgress
                spinFrame += 1
        case "toggleAdd":
            addingTask = True
            newTaskName = ""
            newTaskDuration = ""
            isLoading = False
        case "cancelAdd":
            addingTask = False
            newTaskName = None
            newTaskDuration = None
            isLoading = False
        case ["typeChar", c]:
            if c.isdigit(): newTaskDuration += c
            else: newTaskName += c
        case "deleteChar":
            if newTaskDuration: newTaskDuration = ""
            elif newTaskName: newTaskName = ""
        case "confirmTask":
            tasks.append((newTaskName, newTaskDuration))
            addingTask = False
            newTaskName = None
            newTaskDuration = None
            isLoading = False
    present()
