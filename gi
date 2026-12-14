#!/bin/sh
LC_ALL=C
export LC_ALL
unset CDPATH
set +f
nl='
'
cr=$(printf '\r')
tab=$(printf '\t')
bom=$(printf '\357\273\277')
space=" $tab$cr"

die() {
    printf 'gi: %s\n' "$*" >&2
    exit 2
}

usage() {
    printf '%s\n' \
        'Usage: gi [-0|-1|-q] [-C directory] [-e pattern] [tool flag]' \
        'Use lowercase names for single-mode tools. Only these six accept both forms.' \
        '  Exclude             Include' \
        '  -g, --grep          -G, --Grep    recursive grep' \
        '  -f, --find          -F, --Find    find starting paths and pruning' \
        '  -d, --du            -D, --Du      disk usage' \
        '  -l, --ls            -L, --Ls      recursive directory listing' \
        '  -t, --tar           -T, --Tar     archive creation' \
        '  -x, --diff          -X, --Diff    directory exclusions or individual files' \
        '  -p, --pax           non-recursive pax operands' \
        '  --tree              recursive operands' \
        '  --files, --wc, ...  regular file operands (default)' \
        '  --list-tools        show utility names grouped by operand type' \
        '  --match GLOB        filter individual operands by basename' \
        '  -e, --exclude PATTERN   add a highest-priority ignore rule' \
        '  --exclude-from FILE     read additional rules (- for stdin)' \
        '  -0, --null   NUL-separated arguments' \
        '  -1, --lines  one raw argument per line' \
        '  -q, --quote  shell-quoted arguments for POSIX sh' \
        'Default: raw space-separated arguments. See README.md.'
}

emit() {
    for arg do
        case $format in
            raw)
                printf '%s%s' "$sep" "$arg"
                sep=' ' ;;
            null) printf '%s\0' "$arg" ;;
            lines) printf '%s\n' "$arg" ;;
            shell)
                printf "%s'" "$sep"
                while :; do
                    case $arg in
                        *"'"*)
                            printf "%s%s" "${arg%%\'*}" "'\\''"
                            arg=${arg#*\'} ;;
                        *) break ;;
                    esac
                done
                printf "%s'" "$arg"
                sep=' ' ;;
        esac
    done
}

# Rules are newline-separated, newest first. A lone slash is a scope
# boundary. Ignore files cannot contain a newline in an individual rule.
add_rule() {
    line=${1%"$cr"}
    case $line in ''|'#'*) return ;; esac
    while [ "${line% }" != "$line" ]; do
        tail=${line% }
        while [ "${tail%\\\\}" != "$tail" ]; do tail=${tail%\\\\}; done
        case $tail in *\\) break ;; esac
        line=${line% }
    done
    case $line in ''|'!'|'/'|'!/') return ;; esac
    tail=$line
    while [ "${tail%\\\\}" != "$tail" ]; do tail=${tail%\\\\}; done
    case $tail in *\\) return ;; esac
    if [ "$fold" = yes ]; then
        lowercase "$line"
        line=$lower
    fi
    rules=$line$nl$rules
}

read_rules() {
    first=yes
    while IFS= read -r line || [ -n "$line" ]; do
        if [ "$first" = yes ]; then
            line=${line#"$bom"}
            first=no
        fi
        add_rule "$line"
    done
}

lowercase() {
    lower=
    rest=$1
    while [ -n "$rest" ]; do
        char=${rest%"${rest#?}"}
        rest=${rest#?}
        case $char in
            [A-Z])
                upper=ABCDEFGHIJKLMNOPQRSTUVWXYZ
                alphabet=abcdefghijklmnopqrstuvwxyz
                before=${upper%%"$char"*}
                while [ -n "$before" ]; do
                    before=${before#?}
                    alphabet=${alphabet#?}
                done
                char=${alphabet%"${alphabet#?}"} ;;
        esac
        lower=$lower$char
    done
}

format=raw
list_tools=no
match='*'
sep=
mode=include
tool=files
rules=
fold=no
while [ "$#" -gt 0 ]; do
    # Tool names are data, never commands.
    # shellcheck disable=SC2209
    case $1 in
        -h|--help) usage; exit 0 ;;
        --list-tools) list_tools=yes ;;
        -0|--null) format=null ;;
        -1|--lines) format=lines ;;
        -q|--quote) format=shell ;;
        -g|--grep) mode=exclude; tool=grep ;;
        -G|-Grep|--Grep) mode=include; tool=grep ;;
        -f|--find) mode=exclude; tool=find ;;
        -F|-Find|--Find) mode=include; tool=find ;;
        -d|--du) mode=exclude; tool=du ;;
        -D|-Du|--Du) mode=include; tool=du ;;
        -l|--ls) mode=exclude; tool=ls ;;
        -L|-Ls|--Ls) mode=include; tool=ls ;;
        -t|--tar) mode=exclude; tool=tar ;;
        -T|-Tar|--Tar) mode=include; tool=tar ;;
        -x|--diff) mode=exclude; tool=diff ;;
        -X|-Diff|--Diff) mode=include; tool=Diff ;;
        -p|--pax) mode=include; tool=pax ;;
        --exclude=*|--exclude-from=*|--match=*) option=${1%%=*}; value=${1#*=}; shift
            set -- "$option" "$value" "$@"; continue ;;
        -C|-e|--exclude|--exclude-from|--match)
            [ "$#" -ge 2 ] || die "missing value for $1"
            case $1 in
                -C) cd -P -- "$2" || exit 2 ;;
                --match) match=$2 ;;
                -e|--exclude) add_rule "$2" ;;
                --exclude-from)
                    if [ "$2" = - ]; then read_rules
                    else read_rules < "$2" || die "cannot read $2"
                    fi ;;
            esac
            shift ;;
        --?*) mode=include; tool=${1#--} ;;
        -[A-Z]?*) tool=$1 ;;
        *) die "unknown argument '$1' (try --help)" ;;
    esac
    shift
done
cli=$rules

# Keep the command-line index and operand selection in sync. For fixed
# arities each emitted operand is a candidate for a separate invocation.
profile=
suggestion=
lowercase "${tool#-}"
register() {
    group=$1
    shift
    if [ "$list_tools" = yes ]; then
        printf '%-14s %s\n' "$group" "$*"
    fi
    for utility do
        if [ "$tool" = "$utility" ]; then
            profile=$group
        elif [ "$lower" = "$utility" ]; then
            suggestion=--$utility
        fi
    done
}

register recursive find grep du ls tar
register exclusions diff
register archive pax
register tree tree cp chmod chgrp chown
register sources mv
register files files ar asa awk bc c17 c99 cat cflow cksum compress ctags cut cxref \
    ex expand file fold fort77 gencat head iconv lex lp m4 more msgfmt nm od paste \
    pr sed sort strings strip tee touch uncompress unexpand vi wc what xgettext zcat
register files admin delta get prs rmdel sact sccs unget val
register files ln uucp mkfifo
register one-file crontab csplit dot ed nl qsub sh split tail tsort uniq uudecode who yacc
register paired cmp comm Diff join link uuencode
register paths paths df echo fuser logger pathchk printf
register one-path basename dirname expr getconf realpath test
register executable executables command env exec nice nohup time timeout type
register leaves leaves rm unlink
register directories dirs cd mkdir
register child-first rmdir
register symlinks links readlink
register if= dd
register local-file uux
register -f make at mailx
register -i localedef patch
register nul xargs
if [ "$list_tools" = yes ]; then exit 0; fi
case $profile in
    '')
        case $suggestion in
            '') die "unknown tool '$tool' (see --list-tools)" ;;
            --grep) include_flag=--Grep ;;
            --find) include_flag=--Find ;;
            --du) include_flag=--Du ;;
            --ls) include_flag=--Ls ;;
            --tar) include_flag=--Tar ;;
            --diff) include_flag=--Diff ;;
            *) die "unknown tool '$tool' (try $suggestion)" ;;
        esac
        die "unknown tool '$tool' (try $suggestion to exclude or $include_flag to include)" ;;
    recursive|archive|exclusions|tree|sources)
        [ "$match" = '*' ] || die "--match requires individual operands (try --files)" ;;
    nul) format=null ;;
esac

# Resolve administrative paths without changing the working directory.
cd -P . || exit 2
start=$PWD
root=$start
gitdir=${GIT_DIR-}
if [ -n "${GIT_WORK_TREE-}" ]; then
    cd -P -- "$GIT_WORK_TREE" || exit 2
    root=$PWD
    cd -P -- "$start" || exit 2
elif [ -z "$gitdir" ]; then
    while [ ! -d "$root/.git" ] && [ ! -f "$root/.git" ]; do
        if [ "$root" = / ]; then root=$start; break; fi
        root=${root%/*}
        root=${root:-/}
    done
fi
case $start/ in "${root%/}/"*) ;; *) die 'outside work tree' ;; esac
scope=${start#"$root"}
scope=${scope#/}
gitdir=${gitdir:-$root/.git}
if [ -f "$gitdir" ]; then
    IFS= read -r pointer < "$gitdir" || [ -n "$pointer" ] || die 'empty gitfile'
    case $pointer in
        'gitdir: '*) pointer=${pointer#gitdir: }; pointer=${pointer%"$cr"} ;;
        *) die "invalid gitfile $gitdir" ;;
    esac
    case $pointer in
        /*) gitdir=$pointer ;;
        *) case $gitdir in */*) gitdir=${gitdir%/*}/$pointer ;; *) gitdir=$pointer ;; esac ;;
    esac
fi
common=${GIT_COMMON_DIR:-$gitdir}
if [ -z "${GIT_COMMON_DIR-}" ] && [ -f "$gitdir/commondir" ]; then
    IFS= read -r common < "$gitdir/commondir" || [ -n "$common" ] || die 'empty commondir'
    common=${common%"$cr"}
    case $common in /*) ;; *) common=$gitdir/$common ;; esac
fi

trim() {
    trimmed=${1#"${1%%[!"$space"]*}"}
    trimmed=${trimmed%"${trimmed##*[!"$space"]}"}
}

config() {
    [ -f "$1" ] || return 0
    [ "$2" -lt 10 ] || die "config include loop at $1"
    section=
    while IFS= read -r entry || [ -n "$entry" ]; do
        trim "$entry"
        case $trimmed in
            '['*']'*) lowercase "${trimmed%%]*}"; section=${lower#?}; continue ;;
            *=*) key=${trimmed%%=*}; value=${trimmed#*=} ;;
            *) continue ;;
        esac
        trim "$key"
        lowercase "$trimmed"
        key=$section.$lower
        trim "$value"
        case $trimmed in
            \"*) value=${trimmed#\"}; value=${value%%\"*} ;;
            *) trim "${trimmed%%[;#]*}"; value=$trimmed ;;
        esac
        case $value in \~/*) value=$HOME/${value#??} ;; esac
        case $key in
            core.excludesfile) global=$value ;;
            core.ignorecase|extensions.worktreeconfig)
                lowercase "$value"
                case $lower in
                    true|yes|on|1) enabled=yes ;;
                    *) enabled=no ;;
                esac
                case $key in
                    core.ignorecase) fold=$enabled ;;
                    extensions.worktreeconfig) worktree_config=$enabled ;;
                esac ;;
            include.path)
                case $value in
                    /*) ;;
                    *) case $1 in */*) value=${1%/*}/$value ;; esac ;;
                esac
                config "$value" "$(($2 + 1))"
                section=include ;;
        esac
    done < "$1"
}

xdg=${XDG_CONFIG_HOME:-$HOME/.config}/git
global=$xdg/ignore
worktree_config=no
if [ -z "${GIT_CONFIG_NOSYSTEM-}" ]; then config "${GIT_CONFIG_SYSTEM:-/etc/gitconfig}" 0; fi
if [ "${GIT_CONFIG_GLOBAL+x}" ]; then
    config "$GIT_CONFIG_GLOBAL" 0
else
    config "$xdg/config" 0
    config "$HOME/.gitconfig" 0
fi
config "$common/config" 0
if [ "$worktree_config" = yes ]; then config "$gitdir/config.worktree" 0; fi
if [ "$fold" = yes ]; then lowercase "$cli"; cli=$lower; fi
rules=
case $global in /*|'') ;; *) global=$root/$global ;; esac
if [ -f "$global" ]; then read_rules < "$global" || exit 2; fi
if [ -f "$common/info/exclude" ]; then read_rules < "$common/info/exclude" || exit 2; fi
base_rules=$rules

# Shell patterns can cross slashes. Match a component at a time, branching
# only for a whole component of two or more stars.
path_match() {
    component=${1%%/*}
    case $component in
        *[!*]*|'*'|'') ;;
        *)
            case $1 in
                */*) if path_match "${1#*/}" "$2"; then return 0; fi ;;
                *) return 0 ;;
            esac
            case $2 in
                */*) path_match "$1" "${2#*/}"; return ;;
                *) return 1 ;;
            esac ;;
    esac
    case $1 in */*) component=${component%\\} ;; esac
    # shellcheck disable=SC2254
    case ${2%%/*} in
        $component) ;;
        *) return 1 ;;
    esac
    case $1 in
        */*) case $2 in
            */*) path_match "${1#*/}" "${2#*/}" ;;
            *) return 1 ;;
        esac ;;
        *) [ "${2#*/}" = "$2" ] ;;
    esac
}

match_rules() {
    relative=$1
    # Split only on rule boundaries, never expand the patterns as filenames.
    IFS=$nl
    set -f
    # shellcheck disable=SC2086
    set -- $2
    set +f
    unset IFS
    for pattern do
        if [ "$pattern" = / ]; then
            relative=${parent##*/}/$relative
            parent=${parent%/*}
            continue
        fi
        result=0
        case $pattern in '!'*) pattern=${pattern#?}; result=1 ;; esac
        case $pattern in
            */) [ "$kind" = dir ] || continue; pattern=${pattern%/} ;;
        esac
        case $pattern in
            */*) if path_match "${pattern#/}" "$relative"; then return "$result"; fi ;;
            *)
                # shellcheck disable=SC2254
                case $basename in $pattern) return "$result" ;; esac ;;
        esac
    done
    return 2
}

ignored() {
    [ "$name" = .git ] && return 0
    parent=${1#./}
    basename=$name
    if [ "$fold" = yes ]; then
        lowercase "$basename"
        basename=$lower
        lowercase "$parent"
        parent=$lower
    fi
    if [ -n "$cli" ] && [ -n "${3-}" ]; then
        target=${3#./}
        if [ "$fold" = yes ]; then lowercase "$target"; target=$lower; fi
        match_rules "$target" "$cli"
        status=$?
        if [ "$status" != 2 ]; then return "$status"; fi
    fi
    match_rules "$basename" "$2"
}

literal_glob() {
    literal=
    rest=$1
    while [ -n "$rest" ]; do
        char=${rest%"${rest#?}"}
        rest=${rest#?}
        case $char in '*'|'?'|'['|\\) literal=$literal\\ ;; esac
        literal=$literal$char
    done
}

# A grep, diff or ls exclusion applies to every occurrence of a basename. Collect
# candidates, veto names also visible elsewhere, then generate arguments.
# Slash delimits names because it cannot occur inside one.
exclude_entry() {
    case $pass in
        candidates)
            case $candidates in *"/$key/"*) ;; *) candidates=$candidates$key/ ;; esac ;;
        conflicts) ;;
        generate)
            case $mode:$tool in
                exclude:find)
                    literal_glob "$path"
                    if [ "$pruning" = no ]; then emit '('; pruning=yes
                    else emit -o
                    fi
                    emit -path "$literal" ;;
                exclude:du) literal_glob "$path"; emit "--exclude=$literal" ;;
                exclude:tar) emit "--exclude=$path" ;;
                exclude:grep|exclude:ls|exclude:diff)
                    case $conflicts in
                        *"/$key/"*) split=yes; return ;;
                    esac
                    case $sent in *"/$key/"*) return ;; esac
                    sent=$sent$key/
                    literal_glob "$name"
                    if [ "$tool" = ls ]; then emit "--ignore=$literal"
                    elif [ "$tool" = diff ]; then emit "--exclude=$literal"
                    elif [ "$kind" = dir ]; then emit "--exclude-dir=$literal"
                    else emit "--exclude=$literal"
                    fi ;;
                *) split=yes ;;
            esac ;;
    esac
}

# Buffer operands until we know if the whole subtree can be represented by
# its directory. //n cannot occur in a path and unambiguously encodes a
# newline even immediately after a directory separator.
queue() {
    suffix=$1
    while :; do
        case $suffix in
            *"$nl"*) pending=$pending${suffix%%"$nl"*}//n; suffix=${suffix#*"$nl"} ;;
            *) pending=$pending$suffix$nl; break ;;
        esac
    done
}

flush() {
    IFS=$nl
    set -f
    # shellcheck disable=SC2086
    set -- $pending
    set +f
    unset IFS
    for operand do
        decoded=
        while :; do
            case $operand in
                *//n*) decoded=$decoded${operand%%//n*}$nl; operand=${operand#*//n} ;;
                *) emit "$decoded$operand"; break ;;
            esac
        done
    done
}

directory_rules() {
    rules=$2
    if [ "$1" != . ]; then rules=/$nl$rules; fi
    ignore=$root/${1#./}/.gitignore
    if [ ! -L "$ignore" ] && [ -f "$ignore" ]; then
        read_rules < "$ignore" || die "cannot read $ignore"
    fi
}

# An individual path filter never prunes a parent needed to reach a match.
individual() {
    # shellcheck disable=SC2254
    case ${1##*/} in
        $match) ;;
        *) return ;;
    esac
    case $profile:$2 in
        paths:*|one-path:*|directories:dir|child-first:dir|symlinks:link)
            emit "$1" ;;
        leaves:dir) ;;
        leaves:*|files:file|one-file:file|paired:file|nul:file)
            emit "$1" ;;
        if=:file) emit "if=$1" ;;
        local-file:file) emit "!$1" ;;
        executable:file)
            if [ -x "$root/$top/${1#./}" ]; then emit "$1"; fi ;;
        -f:file|-i:file) emit "$profile" "$1" ;;
    esac
}

# Positional parameters save the parent's state across recursive calls.
# $1 is repo-relative, $2 is the rule stack, $3 and $4 save pending/split.
walk() {
    if [ "$compact" = yes ]; then pending=; split=no; fi
    directory_rules "$1" "$2"
    set -- "$1" "$rules" "$3" "$4"
    for entry in "$1"/* "$1"/.[!.]* "$1"/..?*; do
        if [ -L "$entry" ]; then kind='link'
        elif [ -d "$entry" ]; then kind=dir
        elif [ -f "$entry" ]; then kind='file'
        elif [ -e "$entry" ]; then kind=other
        else continue
        fi
        name=${entry##*/}
        path=./${entry#"$prefix"}
        case $tool:$kind in
            ls:*|diff:*) key=$name ;;
            grep:dir) key=d$name ;;
            grep:*) key=f$name ;;
        esac
        if ignored "$1" "$2" "$path"; then
            exclude_entry
            continue
        fi
        if [ "$pass" = conflicts ]; then
            case $candidates in *"/$key/"*) conflicts=$conflicts$key/ ;; esac
        fi
        case $profile in
            archive) emit "$path" ;;
            recursive|exclusions|tree|sources|child-first) ;;
            *) individual "$path" "$kind" ;;
        esac
        if [ "$kind" = dir ]; then
            walk "$entry" "$2" "$pending" "$split"
        elif [ "$compact" = yes ]; then
            if [ "$tool" != grep ] || [ "$kind" = file ]; then queue "$path"; fi
        fi
    done
    if [ "$profile" = child-first ] && [ "$1" != "$top" ]; then
        individual "./${1#"$prefix"}" dir
    fi
    if [ "$compact" = yes ]; then
        if [ "$profile" = sources ] && [ "$1" = "$top" ]; then split=yes; fi
        if [ "$split" = no ]; then
            pending=$3
            if [ "$1" = "$top" ]; then queue .
            else queue "./${1#"$prefix"}"
            fi
            split=$4
        else
            pending=$3$pending
        fi
    fi
}

cd -P -- "$root" || exit 2
top=.
remaining=$scope
while [ -n "$remaining" ]; do
    directory_rules "$top" "$base_rules"
    base_rules=$rules
    name=${remaining%%/*}
    kind=dir
    if ignored "$top" "$base_rules"; then die "ignored starting directory: $name"; fi
    top=$top/$name
    case $remaining in */*) remaining=${remaining#*/} ;; *) remaining= ;; esac
done
prefix=$top/
pending=
split=no
compact=no
pruning=no
case $mode:$tool in
    exclude:grep|exclude:ls|exclude:diff)
        candidates=/ conflicts=/ sent=/
        for pass in candidates conflicts; do walk "$top" "$base_rules" '' no; done
        if [ "$tool" = diff ]; then
            [ "$conflicts" = / ] || die 'diff cannot exclude a basename visible elsewhere (use --Diff)'
        else
            compact=yes
        fi ;;
    exclude:find) emit . ;;
    exclude:tar) emit --anchored --no-wildcards ;;
    exclude:du) ;;
    include:pax) emit -d ;;
    *) case $profile in recursive|tree|sources) compact=yes ;; esac ;;
esac
pass=generate
walk "$top" "$base_rules" '' no
if [ "$pruning" = yes ]; then emit ')' -prune -o; fi
case $mode:$tool in
    exclude:tar|exclude:du) emit . ;;
esac
if [ "$compact" = yes ]; then flush; fi
if [ -n "$sep" ]; then printf '\n'; fi
