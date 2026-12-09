# layoutz-cli

Command-line wrapper around:
[layouts-hs](https://hackage.haskell.org/package/layoutz) so that it
can be used from scripts.

It will render a UI from data supplied via argv, stdin, or a child
process stdout.

Like `dialog` and `whiptail` but prettier. Like `fzf` but more
flexible. More powerful than any of them.

`layoutz` can be used in a few different ways depending on your needs
and / or how much detail feels appropriate.

**Note: this is work in progress, much of this is not implemented yet.**

## Dashboard Mode

Usage: `layoutz dashboard [opts]`

```
(stdin) frame data --> [layoutz] --> (stdout) rendered frames
```

Passive rendering of input frames passed on stdin.

Reads a stream of JSON documents on stdin. Each frame will be
displayed on stdout the next document is read and rendered.

Use `ctrl-c` (SIGINT) to exit the program.

### Example

TBD

## Inside Out Mode

Usage: `layoutz inside-out [opts]`

```
                (/dev/tty) raw events
                           |
                           V
(stdin) frame data --> [layoutz] --> (stdout) encoded events
                           |
                           V
                 (/dev/tty) rendered frames
```

Like `dashboard` mode, in that `layoutz` is a child process, reading
frames its stdin, but it also writes JSON-encoded events to its
stdout.

Your program is responsible for invoking `layoutz`, interpreting
the events, and generating the next input frame.

Since stdin / out are used for communication, this will open `/dev/tty`
to get handles to the terminal.

### Example

TBD

## Outside In Mode

```
(stdin) raw input --> [layoutz] --> (stdout) rendered frames
                       |    ^
         encode events |    |  frame data
                       V    |
                   [subprocess pipe]
```


Usage: `layoutz [opts] outside-in <command>`

This is the dual of `inside-out`: `layoutz` invokes *command* as the
parent process, passing events and receiving decoded frames over the
pipe to the child process.

If either stdin or stdout are ttys, then `layoutz` will use them
directly. If they are not, then `layoutz` will open `/dev/tty` to
access the terminal.

### Example

TBD

## Form Mode

Usage: `layoutz [opts] form [-f <json file>]`

Interprets JSON as a one-shot form to be displayed. In this mode
layoutz handles all communication. Programs can bind the `accept` and
`cancel` actions to control program flow.

On `accept`, the values of all the input elements in the form will be
serialized to a json document and written to stdout. Exit status 0.

On `cancel`, the program exits with status code 1.

On errors, may exit with status code 1, or other arbitrary status code.

If stdin is not a tty, then it is assumed to contain frame data. Use
`-f` if you would prefer to load the form from a file.

## Ask Prompts

Usage `layoutz [opts] ask <prompt>`.

Layoutz will run the given ask prompt, printing the result to the
output and exiting with status 0 on success.

On cancel, or on error, will print nothing and exit with 0.

Like with `form` and `outside-in` mode, will use `/dev/tty` to take
control of the terminal if `stdin` is not a tty.

TBD

## General Options

| Option               | Description                                                           |
|----------------------|-----------------------------------------------------------------------|
| `--fullscreen`       | Run in fullscreen mode [the default]                                  |
| `-w <w>x<h>`         | Run in windowed mode at current cursor position                       |
| `-w <w>x<h>@<x>,<y>` | Run in windowed mode at given cursor position                         |
| `-t`                 | Always open `/dev/tty` for rendering / input, regardless of mode.     |
| `-i <path>`          | Stream frames from `<path>` instead stdin                             |
| `-o <path>`          | Stream events to `<path>` instead of stdout                           |
| `--title <title>`    | Set the application title -- this will set the terminal window title. |

## Build

Run `$ cabal build` to build the project

## Data Format

### Frame Expressions

Defer to the [layoutz documentation](https://github.com/mattlianje/layoutz)
for views / attributes / events.

In general, `layoutz` functions are expressed as nested JSON lists
with the function name as the first element, and any arguments
following. Function applications can nest aribtrarily, as with
S-expresions.

Where a function has a final list argument, this is contracted to
consume any remaining elements of the list. For example:

```json
box "Title" [text "Child 1", text "Child 2"]
```

Would be encoded as:

```json
["box", "Title", ["text", "Child 1"], ["text", "Child 2"]]
```

Attributes are expressed as functions which return a modified version
of the inner view, e.g:

```json
["border", "Round", ["box", "Title", "Child 1"]]
```

There is no `&` shorthand.

### Events

This is not yet implemented or fully designed.

- `["onKey", <keymap>]`
- `["onClick", <action>]`

Where `<keymap>` is a dictionary of key -> action values. Unhandled
keys are ignored.

In "form mode", `layoutz` supplies reasonable default behavior,
allowing binding to a limited set of actions, similar to what `fzf`
provides:
- `cancel`
- `accept`
- `transform`
- `execute`
- `execute-silent`
- `focus`
- `select`
- `deselect`
- `toggle-select`
- `message`

In "inside-out/outside-in" mode, the only the `message` action is allowed.
- `message(...)`

Whereas inside-out/outside-in mode will accept user-supplied messages,
which will get printed to the output. It is up to the client program
to interpret the events, update its state, and produce the next frame
in response.

### Error Handling

TBD
