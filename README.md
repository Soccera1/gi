# gi

Use Git ignore rules with `grep`, `find`, `tar`, and other command-line tools.
`gi` prints the arguments to pass to a command. You decide when to run it.

`gi` is a single executable POSIX shell script. It uses only shell builtins
and works without Git installed.

## Quick start

Put [gi](gi) on your `PATH`, or use `./gi` from this checkout.

```sh
grep -rn -e TODO $(gi -g)          # Search with GNU grep
gi -1                              # List regular files that pass the ignore rules
gi -1 --match '*.c'                # Only C files, at any depth
gi -1 -C src -e 'generated/'       # Start in src and skip generated directories
gi --xargs --match '*.c' | xargs -0 -r wc -l
```

`$(gi -g)` works when the generated arguments contain no whitespace or
shell glob characters. For arbitrary filenames, use [quoted output](#run-a-command).
The last command counts lines with GNU or BusyBox `xargs`. It preserves
spaces and newlines in filenames and skips empty input.

## Exclude or include?

Use the lowercase utility name, such as `--wc` or `--dd`. Only the six
tools in the table below also accept a capitalized name.

Suppose your project contains `.git/`, `.gitignore`, `build/`, and `src/`,
and `.gitignore` contains `build/`. Both commands below let you search
`src/` and `.gitignore`.

```console
$ gi -g
--exclude-dir=build --exclude-dir=.git .
$ gi -G
./src ./.gitignore
```

**Lowercase** asks the tool to skip ignored entries. **Uppercase** names
the paths to visit. Use `-G` with BusyBox grep, which may lack `--exclude-dir`.

| Tool | Exclude | Include |
| --- | --- | --- |
| grep | `-g` / `--grep` | `-G` / `--Grep` |
| find | `-f` / `--find` | `-F` / `--Find` |
| du | `-d` / `--du` | `-D` / `--Du` |
| ls | `-l` / `--ls` | `-L` / `--Ls` |
| tar | `-t` / `--tar` | `-T` / `--Tar` |
| diff | `-x` / `--diff` | `-X` / `--Diff` |

Run `gi --list-tools` for the full list. The [tool reference](REFERENCE.md#tool-flags)
shows which options require GNU utilities and how to use each argument list.

## Run a command

By default, `gi` prints raw arguments separated by spaces. In POSIX sh,
use `-q` to preserve spaces, newlines, and glob characters in filenames.
The parentheses keep your script's own arguments intact.

```sh
(
    args=$(gi -q -G) || exit
    eval "set -- $args"
    [ "$#" -gt 0 ] || exit 0
    grep -rn -e 'TODO' "$@"
)
```

**Never pass the raw default output to `eval`.** If you used the earlier
shell-quoted default, add `-q` to those calls before running them again.
For an option without `eval`, see [NUL output and Bash arrays](REFERENCE.md#output).

## Which rules apply?

From highest to lowest priority, `gi` reads command-line rules (`-e` and
`--exclude-from`), nested `.gitignore` files, `.git/info/exclude`, and your
global ignore file. A deeper `.gitignore` takes precedence over its parents.
To include a file inside an ignored directory, first re-include the directory.

`gi` walks the filesystem and skips `.git`. **Ignore rules also apply to
tracked files** because `gi` doesn't read Git's index. See the
[ignore reference](REFERENCE.md#ignore-rules) for worktrees, configuration,
and limitations.
