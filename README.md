# layoutz-cli

Command-line wrapper around:
[layouts-hs](https://hackage.haskell.org/package/layoutz) so that it
can be used from shell-scripts.

It will render a UI from data supplied via argv, stdin, or a child
process stdout.

Like `dialog` and `whiptail` but prettier. Like `fzf` but more
flexible. More powerful than any of them.

## Dashboard Mode

Usage: `layoutz dashboard [opts]`

```
(stdin) frame data --> [layoutz] --> (stdout) rendered frames
```

Passive rendering of input frames passed on stdin.

Reads a stream of JSON documents on stdin. Each frame will be
displayed on stdout the next document is read and rendered.

Use `ctrl-c` or sigint to exit the program.

### Example

TBD

## Outside In Mode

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

Like `dashboard` mode, in that it reads frames on stdin, and writes
input events encoded as JSON to stdout. Your program is responsible
for invoking `layoutz` and interpreting the events.

Since stdin / out are used for communication, this will open `/dev/tty`
to get handles to the terminal.

### Example

TBD

## Inside Out Mode

```
(stdin) raw input --> [layoutz] --> (stdout) rendered frames
                       |    ^
         encode events |    |  frame data
                       V    |
                   [subprocess pipe]
```


Usage: `layoutz [opts] outside-in <command>`

Like `inside-out`, but layoutz invokes *command* as a child process,
passing input events encoded as json, and receiving decoded frames
from the child stdout.

If stdin and or stdout are ttys, then `layoutz` will use them
directly. If they are not, then `layoutz` will open `/dev/tty` to
control the terminal.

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

| Option               | Description                                                       |
|----------------------|-------------------------------------------------------------------|
| `--fullscreen`       | Run in fullscreen mode [the default]                              |
| `-w <w>x<h>`         | Run in windowed mode at current cursor position                   |
| `-w <w>x<h>@<x>,<y>` | Run in windowed mode at given cursor position                     |
| `-t`                 | Always open `/dev/tty` for rendering / input, regardless of mode. |
| `-i <path>`          | Stream frames from `<path>` instead stdin                         |
| `-o <path>`          | Stream events to `<path>` instead of stdout                       |

## Build

Run `$ cabal build` to build the project

## Data Format

### Frame Expressions

Defer to the [layoutz documentation](https://github.com/mattlianje/layoutz)
for views / attributes / events.

In general, `layoutz` functoins are expressed as nested JSON
lists. Where a function has a final argument of type list, this is
contracted to consume the remaining elements of the list.

### Events

TBD
