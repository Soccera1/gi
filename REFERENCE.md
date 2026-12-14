# gi reference

[Quick start](README.md) · [Tool flags](#tool-flags) · [Other utilities](#other-utilities) · [Ignore rules](#ignore-rules)

```text
gi [-0 | -1 | -q] [-C DIR] [-e PATTERN] [--exclude-from FILE] [--match GLOB] [TOOL]
```

## Output

| Flag | Output | Use |
| --- | --- | --- |
| Default | Raw space-separated arguments | `$(gi -g)` for simple arguments without whitespace or glob characters. Never use with `eval`. |
| `-q`, `--quote` | Shell-quoted arguments | POSIX sh example in the [quick start](README.md#run-a-command) |
| `-1`, `--lines` | One raw argument per line | Preview only. A filename can contain a newline. |
| `-0`, `--null` | One NUL after each argument | Arrays and programs that accept NUL-delimited input |

`--xargs` always selects NUL output. Use `xargs -0` only for independent
inputs. It can split a long argument list across commands, separating
exclusions from the paths they apply to.

In Bash, an array keeps the arguments together without using `eval`.

```bash
mapfile -d '' -t args < <(gi -0 -G)
if (( ${#args[@]} )); then
    grep -r -e TODO "${args[@]}"
fi
```

Process substitution doesn't propagate the exit status of `gi` to
`mapfile`. Use the POSIX sh example when the caller needs to check it.

## Tool flags

Single-mode utilities accept only lowercase names, such as `--pax` or `--dd`.
For the six tools below, lowercase selects exclusions and a capital
selects inclusions. These six also accept `-Grep` style shortcuts.
Supply the command itself, actions, search pattern, and other options.

| Exclude | Include | How to use the arguments |
| --- | --- | --- |
| `-g`, `--grep` | `-G`, `--Grep` | `grep -r -e PATTERN "$@"`. GNU exclusions use `--exclude-dir` and `--exclude`. Use `-G` with BusyBox grep. |
| `-f`, `--find` | `-F`, `--Find` | `find "$@" -type f -print`. Exclusion mode supplies the start path and any `-path` / `-prune` expression. Always append a test or action. |
| `-d`, `--du` | `-D`, `--Du` | `du -a "$@"`. Exclusions use GNU `--exclude`. |
| `-l`, `--ls` | `-L`, `--Ls` | `ls -AR "$@"`. Exclusions use GNU `--ignore`. |
| `-t`, `--tar` | `-T`, `--Tar` | `tar -cf ../out.tar "$@"`. Exclusions use GNU anchored literal patterns. |
| `-x`, `--diff` | `-X`, `--Diff` | `diff -r "$@" . ../other` uses GNU exclusion options. Include mode supplies individual files to compare in a loop. |

`--diff` derives exclusions from entries present on the current side. It
cannot see ignored files unique to the other tree. It fails if ignoring a
basename globally would hide a visible entry. Use `--Diff` for a comparison
driven solely by visible regular files on this side.

## Other utilities

Run `./gi --list-tools` for the full index. Prefix a name with `--` to
select it. The first column describes the arguments generated. `gi` never
executes the selected utility. For utilities with no pathname inputs,
such as `tr`, use `--files` and redirect each file into the utility.

Use `--match 'GLOB'` to narrow individual operands by basename after
ignore processing. Quote the pattern to prevent expansion in your shell.
It doesn't filter by content, validate formats, or restrict traversal to
matching directories. Recursive modes require complete subtrees and
reject this filter.

| Operand type | What `gi` generates |
| --- | --- |
| `files` | Regular files. This is the default. Covers tools such as `awk`, `ctags`, `iconv`, `msgfmt`, `sed`, `vi`, and `wc`. Supply options, programs, archives and destinations separately. |
| `one-file`, `paired` | One candidate input per argument. Loop over these for `uniq`, `nl`, `tail`, etc. Supply the other operand for `cmp`, `comm`, `join`, `Diff`, `link`, and `uuencode`. |
| `paths`, `one-path` | Every visible entry, including directories and links. Use one per call for `basename`, `dirname`, `test`, and similar tools. |
| `leaves` | Non-directories, including symlinks. `--rm` omits directories. `--unlink` requires one call per entry. |
| `directories`, `child-first` | Directories in parent-first order for `--dirs`, `--mkdir`, and `--cd`. `--rmdir` lists children first. It doesn't check emptiness. |
| `symlinks`, `executable` | Symbolic links for `--readlink` or executable regular files for `--executables` and command wrappers. Use one at a time. |
| `if=`, `local-file` | `if=./path` for `dd` (one input per call) and `!./path` for `uux`. |
| `-f`, `-i` | An option and path per match. `--make` accepts repeated `-f` pairs. Use one pair per call for `at`, `mailx`, `localedef`, and `patch`. |
| `nul` | `--xargs` always writes NUL-delimited regular files for `xargs -0`. |
| `sources` | `--mv` groups complete directories but never emits the starting directory itself. Append the destination directory. |

- `-p` / `--pax` supplies `-d` and each visible entry for `pax -w -f ../out.pax "$@"`.
- `--tree`, `--cp`, `--chmod`, `--chgrp`, and `--chown` supply recursive
  operands. Pass the utility's recursion flag as appropriate. A split
  directory contributes its visible children, so copying the operands
  directly can flatten paths. Use `pax` to preserve the hierarchy.
- `--mkdir` and `--mkfifo` provide relative names for recreating a layout
  in a separate destination. The names already exist in the source.

**Check the operand count before running a command.** Some tools interpret a
second path as an output file. For example, use a loop for `uniq` so it
can't overwrite a second input.

```sh
(
    args=$(./gi -q --uniq --match '*.txt') || exit
    eval "set -- $args"
    for input do
        uniq "$input"
    done
)
```

Recursive modes collapse fully included subtrees to one operand. When a
basename is ignored in one directory and visible in another, `-g` and
`-l` split the affected paths to avoid hiding the visible entry. This takes
three walks. `gi` never follows symlinks during traversal. Choose consumer
options that also avoid following them. Check for empty operand lists
before invoking tools that default to the current directory or stdin.

## Ignore rules

`-C DIR` changes the starting directory. Run the consumer there too.
Inside a repository, `gi` inherits ancestor rules from the worktree root.
Outside one, it starts at the selected directory. A starting directory
excluded by an ancestor produces an error.

Rules have the following priority, highest first. Later rules win within
each level. Traversal stops at an excluded directory, so re-include the
directory before trying to re-include its children.

1. Repeatable `-e PATTERN` / `--exclude PATTERN` and `--exclude-from FILE`
   in argument order, relative to the starting directory. Use `-` for stdin.
2. Nested `.gitignore` files, deepest first. Symlinked ignore files are skipped.
3. The common Git directory's `info/exclude`.
4. `core.excludesFile`, defaulting to `$XDG_CONFIG_HOME/git/ignore` or
   `$HOME/.config/git/ignore`.

Patterns support comments, backslash escapes, negation, trailing space
handling, directory-only rules, anchored paths, `*`, `?`, bracket expressions
and recursive `**`. Matching uses the C locale and supports ASCII folding
with `core.ignoreCase`. Gitfiles, linked worktrees, `GIT_DIR`,
`GIT_COMMON_DIR`, and `GIT_WORK_TREE` are supported.

The config reader handles ordinary system, XDG, home, repository and
enabled worktree config files, `[include]` paths and `~/` expansion. It
doesn't implement Git's full config language, including conditional
includes, multiline values, or command-scope configuration overrides.
Bracket and escape behavior for unusual patterns depends on the shell.

The result is a filesystem snapshot. `.git` is always skipped. Ignore
rules apply even to tracked files because `gi` does not read the index.
Nested repositories are walked as directories. Regenerate arguments
after changes. Very large trees may exceed shell recursion, memory, or
system argument-size limits.

## Tests

Run `sh test.sh` from the project root. The suite uses Git and GNU utilities
as references, runs `gi` with an empty `PATH` under sh and Bash, and checks
BusyBox ash, grep, find and `pax` when installed. Git may warn about an
intentionally symlinked `.gitignore` in the fixture.
