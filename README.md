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

See [Build Notes](#buildnotes)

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

`./test.sh free_memory`

## App Mode

Usage: `layoutz [opts] app [-d | --debug] <command>`

```
(stdin) raw input --> [layoutz] --> (stdout) rendered frames
                       |    ^
         encode events |    |  frame data
                       V    |
                   [subprocess pipe]
```

Like `dashboard` mode, in that `layoutz` communicates with your app as
a separate process.

After processing options, `layoutz app` treats any remaining arguments
as a *command* to invoke.

If you bind any keys in your view (via the `["onKey"...]`, such
messages will be written back to your processe's stdin.

If either stdin or stdout are ttys, then `layoutz` will use them
directly. If they are not, then `layoutz` will open `/dev/tty` to
access the terminal.

### Example

`layoutz app examples/counter.sh`

### Options

| Option | Meaning           |
|--------|-------------------|
| `-d`   | Render Debug Info |

## Form Mode

**NOT IMPLEMENTED!!**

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

| Prompt                                       | Notes                                                                                   |
|----------------------------------------------|-----------------------------------------------------------------------------------------|
| `input`                                      | Args same as for haskell lib.                                                           |
| `confirm`                                    | Default argument is either `0`, `1` or either of the two given labels.                  |
| `choose` [(`-m` \| `--many`) [`-l` *limit*]] | Items specified in pairs: first is the internal string, second is the displayed choice. |

Other prompts are not implemented here -- see tools like `fzf` for more filtering and filechoosing.

### Example

```
$ cabal run -- ask choose -m "Foo Chooser" foo Foo bar Bar baz Baz > save
$ cat save
```

## General Options

| Short | Long       | Arg                         | Description                                                           |
|-------|------------|-----------------------------|-----------------------------------------------------------------------|
| `-a`, | `--align`  | (`left`, `right`, `center`) | Controls global app alignment                                         |
| `-i`, | `--inline` |                             | If given, app will render inline, rather than fullscreen.             |
| `-t`  | `--title ` | *title*                     | Set the application title -- this will set the terminal window title. |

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

### Events (App Mode)

`["onKey", [[<key>, <action>]...], <view>]`

To handle user in a view, wrap it in `onKey`. When a key press is
matched, `layoutz` will peform the given action.

| Action               | Meaning                                                                                      |
|----------------------|----------------------------------------------------------------------------------------------|
| `"quit"`             | Quit the application, exit 0                                                                 |
| `["die", <message>]` | Quit the application, exit nonzero.                                                          |
| `["msg", <message>]` | Send the given messge back to your apps stdin. The message may be an arbitrary json subtree. |
| `["log", <message>]` | Post a log message to the application. Only visible in when (`-d`) is given.                 |

| Keys                 | Arg                                | Example            |
|----------------------|------------------------------------|--------------------|
| `["Char", <chr>]`    | *char*                             | `["Char", "c"]`    |
| `["Char", "$<var>"]` | non-empty string prefixed with `$` | `["Char", "$foo"]` |
| `["Ctrl", <chr>]`    | *char*                             | `["Ctrl", "k"]`    |
| `["Ctrl", "$<var>"]` | non-empty string prefixed with `$` | `["Ctrl", "$key"]` |
| `"Enter"`            |                                    |                    |
| `"Backspace"`        |                                    |                    |
| `"Tab"`              |                                    |                    |
| `"BackTab"`          |                                    |                    |
| `"Escape"`           |                                    |                    |
| `"Delete"`           |                                    |                    |
| `"Up"`               |                                    |                    |
| `"Down"`             |                                    |                    |
| `"Left"`             |                                    |                    |
| `"Right"`            |                                    |                    |
| `"PageUp`            |                                    |                    |
| `"PageDown"`         |                                    |                    |
| `"Home"`             |                                    |                    |
| `"End"`              |                                    |                    |

When using the wildcard form of `Char` or `Ctrl`, the wildcard will be replaced
in the action pattern, anywhere it appears.

Example:

`["onKey", [["Char", "$c"], ["msg", ["omg", "$c"]]], ...]`

If the user were to press 'x', then the message received by the application
would be `["omg", "x"]`.

###  Events (Form Mode)

**This is Not Implemented Yet!"**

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

Whereas inside-out/outside-in mode will accept user-supplied messages,
which will get printed to the output. It is up to the client program
to interpret the events, update its state, and produce the next frame
in response.

### Error Handling

TBD

## Build Notes <a name="buildnotes"></a>

Using GHC2024 as the langauge standard, so this requires a pretty
recent GHC. I'm open to changing this upon request, but this was my
excuse to get a modern GHC toolchain set up.

```
cabal build
```

To run a demo from the source dir:

```
cabal run -- app examples/counter.sh
```

To explore inline mode:

```
cabal run -- -i app examples/counter.sh
```

Try running an app in debug mode.

```
cabal run -- app -d examples/tasklist.py
```

To install as an app:

```
cabal install
```
