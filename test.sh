#!/bin/sh
# Integration tests may use external tools. gi itself gets an empty PATH.
set -eu
export LC_ALL=C
gi=$PWD/gi
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT
export HOME="$temp/home" XDG_CONFIG_HOME="$temp/xdg" GIT_CONFIG_NOSYSTEM=1
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG_GLOBAL GIT_COMMON_DIR
mkdir -p "$HOME" "$XDG_CONFIG_HOME/git" "$temp/repo"
cd "$temp/repo"
git init -q
mkdir -p a/cache b/cache a/deep/down a/blocked nested/z \
    .hidden ../empty-path 'dir with spaces' 'quoted'\''dir'
# shellcheck disable=SC2016
for file in 'a/cache/drop' 'b/cache/keep' a/log b/log a/deep/down/a.bin \
    a/a.bin nested/z/a.bin nested/keep.bin nested/b.tmp a/blocked/keep \
    a/anchored anchored x.tmp keep.tmp .hidden/note .hidden/config \
    'dir with spaces/text' 'quoted'\''dir/text' 'a # b' 'foo ' 'trailing ' \
    '#hash' '!bang' 'a*' 'abc' 'a?' 'a[b' 'a\b' 'one'\''two' \
    '$(bad)' '-option' ..more file8 global local UpperCase '
leading' 'a/
leading' 'new
line' 'new
line2'; do
    printf 'content\n' > "$file"
done
printf '%s\n' global > "$XDG_CONFIG_HOME/git/ignore"
printf '%s\n' local '*.tmp' > .git/info/exclude
printf '\357\273\277%s\r\n' '# comment' > .gitignore
printf '%s\n' '/anchored' '*.bin' '!keep.tmp' 'a/cache/' '/a/log' \
    'a/blocked/' '!a/blocked/keep' '**/config' 'trailing\ ' '\#hash' '\!bang' \
    'a\*' 'a\?' 'a\[b' 'a\\b' 'file[[:digit:]]' >> .gitignore
printf '%s\n' '!*.bin' '/**/a.bin' > a/.gitignore
printf '%s\n' '!keep.bin' '!sub/**/visible' > nested/.gitignore
mkdir -p nested/sub/other
printf 'content\n' > nested/sub/other/ignore
printf 'content\n' > nested/sub/other/visible
printf '%s\n' '/nested/**/ignore' 'nested/**/visible' >> .gitignore
printf '%s' 'other/unterminated' > nested/sub/.gitignore
printf 'content\n' > nested/sub/other/unterminated
printf 'other\n' > "$temp/outside"
ln -s "$temp/outside" .hidden/.gitignore
ln -s "$temp/outside" external
ln -s ../b a/symlink

run() {
    case $shell in
        busybox) PATH=$temp/empty-path "$busybox" ash "$gi" "$@" ;;
        *) PATH=$temp/empty-path "$shell" "$gi" "$@" ;;
    esac
}

expected() {
    git ls-files -oz --exclude-standard > "$temp/git"
    # shellcheck disable=SC2016
    xargs -0 -r sh -c '
        for file do
            if [ ! -L "$file" ]; then printf "./%s\0" "$file"; fi
        done
    ' sh < "$temp/git" | sort -z > "$temp/expected"
}

compare() {
    sort -z "$temp/actual" > "$temp/sorted"
    cmp "$temp/expected" "$temp/sorted" || {
        printf 'failed with %s %s\n' "$shell" "$*" >&2
        tr '\0' '\n' < "$temp/sorted" >&2
        exit 1
    }
}

check() {
    run -0 "$@" > "$temp/actual"
    compare "$@"
}

mkdir -p ../simple/.git ../simple/build
printf 'build/\n' > ../simple/.gitignore
printf 'needle\n' > ../simple/source
printf 'needle\n' > ../simple/build/ignored

check_substitution() (
    cd ../simple
    [ "$(run -g)" = '--exclude-dir=build --exclude-dir=.git .' ]
    [ "$(run --quote -g)" = "'--exclude-dir=build' '--exclude-dir=.git' '.'" ]
    # Deliberately exercise unquoted command substitution on simple names.
    # shellcheck disable=SC2046
    grep -rl -e needle $(run -g) > "$temp/hits"
    [ "$(cat "$temp/hits")" = ./source ]
    # shellcheck disable=SC2046
    grep -l -e needle $(run) > "$temp/hits"
    [ "$(cat "$temp/hits")" = ./source ]
)

expected
for shell in /bin/sh /bin/bash busybox; do
    if [ "$shell" = busybox ]; then
        busybox=$(command -v busybox) || continue
    fi
    printf 'Testing %s\n' "$shell"
    check_substitution
    check
    check --wc
    for option in -f --find -F --Find -g --grep -G -Grep --Grep --files; do
        quoted=$(run -q "$option")
        eval "set -- $quoted"
        printf '%s\0' "$@" > "$temp/quoted"
        run -0 "$option" > "$temp/raw"
        cmp "$temp/quoted" "$temp/raw"
        case $option in
            -f|--find|-F|--Find) find "$@" -type f -print0 ;;
            --files) printf '%s\0' "$@" ;;
            *) grep -rlZ . "$@" ;;
        esac > "$temp/actual"
        compare "$option"
    done
    (cd a && expected && check)
    check -C a
    expected
done

if command -v busybox > /dev/null; then
    quoted=$(run -q --Grep)
    eval "set -- $quoted"
    busybox grep -rl content "$@" > "$temp/busybox"
    grep -Fx ./b/cache/keep "$temp/busybox"
    if grep -F ./a/cache/drop "$temp/busybox"; then exit 1; fi
    quoted=$(run -q --find)
    eval "set -- $quoted"
    busybox find "$@" -type f -print0 > "$temp/actual"
    compare 'busybox find'
fi

shell=/bin/sh
# shellcheck disable=SC2088
git config core.excludesFile '~/custom rules'
printf '%s\n' 'abc' > "$HOME/custom rules"
expected
check
run -1 --exclude=/b/log --exclude-from - <<'EOF' > "$temp/list"
!a/log
EOF
grep -Fx ./a/log "$temp/list"
if grep -Fx ./b/log "$temp/list"; then exit 1; fi
git config core.ignoreCase true
printf '%s\n' 'ABC' > "$HOME/custom rules"
expected
check
git config core.ignoreCase false
expected
if run -C a/blocked > /dev/null 2>&1; then
    printf 'entered an ignored directory\n' >&2
    exit 1
fi
[ "$(run -C b -1 -e '*' -e '!log')" = ./log ]
[ "$(run -C b -1 -e '!log' -e '*')" = '' ]

# Compare archive contents and disk usage for both modes.
for option in -t -T; do
    quoted=$(run -q "$option")
    eval "set -- $quoted"
    tar -cf "$temp/archive" "$@"
    mkdir "$temp/$option"
    tar -xf "$temp/archive" -C "$temp/$option"
    (cd "$temp/$option" && find . -type f -print0) > "$temp/actual"
    compare "$option"
done
for option in -d -D; do
    quoted=$(run -q "$option")
    eval "set -- $quoted"
    du -a "$@" > "$temp/usage"
    grep -F ./b/cache/keep "$temp/usage"
    if grep -F ./a/cache/drop "$temp/usage"; then exit 1; fi
done
for option in -l -L; do
    quoted=$(run -q "$option")
    eval "set -- $quoted"
    ls -1AR "$@" > "$temp/listing"
    grep -F keep "$temp/listing" > /dev/null
    if grep -F drop "$temp/listing"; then exit 1; fi
done
if command -v pax > /dev/null; then
    quoted=$(run -q -p)
    eval "set -- $quoted"
    pax -w -f "$temp/archive.pax" "$@"
    mkdir "$temp/pax"
    (cd "$temp/pax" && pax -r -f "$temp/archive.pax" && find . -type f -print0) > "$temp/actual"
    compare -p
fi

# A linked worktree uses the common repository's config and info/exclude.
mkdir -p .git/worktrees/linked ../linked
printf 'gitdir: ../repo/.git/worktrees/linked\n' > ../linked/.git
printf '../..\n' > .git/worktrees/linked/commondir
touch ../linked/local ../linked/visible
[ "$(run -C ../linked -1)" = ./visible ]
git config extensions.worktreeConfig true
printf '[include]\n    path = overrides\n' > .git/worktrees/linked/config.worktree
printf '[core]\n    excludesFile = ~/linked-rules\n' > .git/worktrees/linked/overrides
printf '%s\n' visible > "$HOME/linked-rules"
touch ../linked/abc
[ "$(run -C ../linked -1)" = ./abc ]

# Exercise every named selector without running commands that modify files.
mkdir -p ../operands/.git/info ../operands/src/sub ../operands/cache
cd ../operands
printf '%s\n' 'cache/' '*.tmp' > .git/info/exclude
touch cache/hidden src/a.c src/sub/b.c src/sub/skip.tmp
chmod +x src/a.c
ln -s src/a.c alias
printf '%s\0' ./src/a.c ./src/sub/b.c > "$temp/files"
printf '%s\0' ./alias ./src ./src/a.c ./src/sub ./src/sub/b.c > "$temp/paths"
printf '%s\0' ./alias ./src/a.c ./src/sub/b.c > "$temp/leaves"
printf '%s\0' ./src ./src/sub > "$temp/dirs"
printf '%s\0' ./src/sub ./src > "$temp/reverse"
printf '%s\0' ./alias > "$temp/links"
printf '%s\0' ./src/a.c > "$temp/executable"
printf '%s\0' if=./src/a.c if=./src/sub/b.c > "$temp/dd"
printf '%s\0' '!./src/a.c' '!./src/sub/b.c' > "$temp/uux"
printf '%s\0' -d ./alias ./src ./src/a.c ./src/sub ./src/sub/b.c > "$temp/archive-args"
printf '%s\0' ./alias ./src/a.c ./src/sub/b.c > "$temp/tree"
run --list-tools > "$temp/index"
check_hint() {
    if run "$1" > "$temp/output" 2> "$temp/error"; then
        printf 'unexpected alias %s\n' "$1" >&2
        exit 1
    else
        [ "$?" -eq 2 ]
    fi
    [ ! -s "$temp/output" ]
    grep -Fq -- "$2" "$temp/error"
}

check_hint --DD 'try --dd'
check_hint -Dd 'try --dd'
check_hint --UnknownTool 'see --list-tools'
while read -r group names; do
    for utility in $names; do
        run -0 "--$utility" > "$temp/actual"
        capitalized=$(printf '%s\n' "$utility" | awk '{print toupper(substr($0, 1, 1)) substr($0, 2)}')
        case $utility in
            grep|find|du|ls|tar|diff)
                run -0 "--$capitalized" > "$temp/capitalized"
                case $utility in
                    grep) short=-G ;;
                    find) short=-F ;;
                    du) short=-D ;;
                    ls) short=-L ;;
                    tar) short=-T ;;
                    diff) short=-X ;;
                esac
                run -0 "$short" > "$temp/include"
                cmp "$temp/include" "$temp/capitalized"
                uppercase=$(printf '%s' "$utility" | tr '[:lower:]' '[:upper:]')
                check_hint "--$uppercase" "--$utility to exclude or --$capitalized to include" ;;
            Diff) ;; # Already tested as the include form of diff.
            *) check_hint "--$capitalized" "try --$utility)" ;;
        esac
        for alternate in /bin/bash busybox; do
            if [ "$alternate" = busybox ] && [ -z "${busybox-}" ]; then continue; fi
            shell=$alternate run -0 "--$utility" > "$temp/alternate"
            cmp "$temp/actual" "$temp/alternate"
        done
        case $group in
            files|one-file|paired|nul) reference=files ;;
            paths|one-path) reference=paths ;;
            leaves) reference=leaves ;;
            symlinks) reference=links ;;
            directories) reference=dirs ;;
            child-first) reference=reverse ;;
            executable) reference=executable ;;
            if=) reference='dd' ;;
            local-file) reference='uux' ;;
            archive) reference=archive-args ;;
            sources|tree) reference=tree ;;
            -f|-i)
                printf '%s\0' "$group" ./src/a.c "$group" ./src/sub/b.c > "$temp/options"
                reference=options ;;
            recursive|exclusions)
                [ -s "$temp/actual" ]
                continue ;;
            *) exit 1 ;;
        esac
        cmp "$temp/$reference" "$temp/actual" || {
            printf 'failed with --%s\n' "$utility" >&2
            exit 1
        }
    done
done < "$temp/index"
run --xargs > "$temp/actual"
cmp "$temp/files" "$temp/actual"
[ "$(run --match 'b.*' --c17 -1)" = ./src/sub/b.c ]
[ "$(run -C src --executables -1)" = ./a.c ]
[ "$(run -C src/sub --mv -1)" = ./b.c ]
[ "$(run --match='*.tmp' --files)" = '' ]
mkdir -p ../other/src/sub
touch ../other/src/a.c ../other/src/sub/b.c
ln -s src/a.c ../other/alias
quoted=$(run -q --diff)
eval "set -- $quoted"
diff -r "$@" . ../other
printf '%s\n' 'src/a.c' >> .git/info/exclude
touch a.c
if run -x > /dev/null 2>&1; then exit 1; fi
[ "$(run -X --match a.c -1)" = ./a.c ]
printf 'All tests passed\n'
