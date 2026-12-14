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
    if x:
        return "_"
    else:
        return ""

def text(s): return ["text", s]
def vstack(*content): return ["vstack", *content]
def box(title, *content):
    return ["box", title, *content]
def section(title, *content):
    return ["section", title, *content]
def br(): return ["br"]
def fg(color, content): return ["fg", color, content]
def ul(*items): return ["ul", *items]

def taskEmoji(i):
    global isLoading, loadingTaskIdx
    if i in completed:
        return chr(0x2705)
    elif isLoading and loadingTaskIdx == i:
        return chr(0x26a1)
    else:
        return chr(0x1f4cb)

def taskMarker(i):
    global selected
    if idx == selected:
        return
    else:
        return "  "

def renderTask(i, task):
    global selected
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
    global addingTask, isLoading, tasks, taskDurations, loadingTaskIdx
    if addingTask:
        return vstack(
            taskManager(),
            br(),
            box("Add New Task",
                text(f"Task Name: {newTaskName} {cursorIf(newTaskDuration)}"),
                text(f"Duration (steps): {newTaskDuration}{cursorIf(not newTaskDuration)}"),
                br(),
                text("Type name (letters), then duration (digits)"),
                text("Enter/Tab to add, ESC to cancel")
            )
        )
    elif isLoading:
        task = tasks[loadingTaskIdx]
        taskName = task[0]
        duration = task[1]
        progress = int(loadProgress) / duration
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
    global isLoading
    if isLoading:
        handlers = [
            ["Enter",        ["msg", "confirmTask"]],
            ["Tab",          ["msg", "confirmTask"]],
            ["Escape",       ["msg", "cancelAdd"]],
            ["Backspace",    ["msg", "deleteChar"]],
            # ["$Char",        ["msg", ["typeChar", "$"]]],
        ]
    else:
        handlers = [
            ["Up",          ["msg", "moveUp"]],
            ["Down",        ["msg", "moveDown"]],
            ["Enter",       ["msg", "startTask"]],
            ["a",           ["msg", "addTask"]],
            ["A",           ["msg", "addTask"]]
        ]
    return ["onKey", handlers, content]

def present():
    json.dump(handlers(render()), sys.stdout)
    sys.stdout.write('\n')
    sys.stdout.flush()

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
                loadProgress = True
                loadingTaskIdx = selected
                spinFrame = 0
                addingTask = False
        case "advance":
            newProgress = loadProgress + 1
            duration = task[selected][1]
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
            newTaskName += c
        case ["typeDigit", d]:
            newTaskDuration += d
        case "deleteChar":
            if newTaskDuration:
                newTaskDuration = ""
            elif newTaskName:
                newTaskName = ""
        case "confirmTask":
            tasks.append((newTaskName, newTaskDuration))
            addingTask = False
            newTaskName = None
            newTaskDuration = None
            isLoading = False
    present()
