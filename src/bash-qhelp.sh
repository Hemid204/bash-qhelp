# bash-qhelp: Cisco IOS '?' style context-sensitive help plugin for Bash.
# Copyright (C) 2026 Hemid204
# SPDX-License-Identifier: GPL-3.0-or-later

# Only activate inside interactive Bash shells (POSIX test so Zsh/sh exit cleanly).
[ -n "${BASH_VERSION:-}" ] || return 0
[[ $- == *i* ]] || return 0

# Avoid re-enabling if sourced more than once (e.g. profile.d + ~/.bashrc).
if ((${_BASH_QHELP_LOADED:-0})); then
    return 0
fi
_BASH_QHELP_LOADED=1

_BASH_QHELP_SELF_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
: "${BASH_QHELP_DATA_DIR:=$_BASH_QHELP_SELF_DIR/../data}"
_BASH_QHELP_ENABLED=0
_BASH_QHELP_PREV_BIND=""
_BASH_QHELP_PREV_BIND_S=""
_BASH_QHELP_PREV_BIND_X=""

_bash_qhelp_insert_literal() {
    READLINE_LINE="${READLINE_LINE:0:READLINE_POINT}?${READLINE_LINE:READLINE_POINT}"
    ((READLINE_POINT++))
}

_bash_qhelp_print_header() {
    local prompt="${PS1@P}"
    # Strip Readline's invisible non-printing markers so ANSI colors print cleanly.
    prompt="${prompt//$'\001'/}"
    prompt="${prompt//$'\002'/}"
    printf '%s%s?%s\n' \
        "$prompt" \
        "${READLINE_LINE:0:READLINE_POINT}" \
        "${READLINE_LINE:READLINE_POINT}"
}

_bash_qhelp_list_commands() {
    local prefix="$1"
    local file cmd
    local found=0

    for file in "$BASH_QHELP_DATA_DIR"/*.tsv; do
        [[ -f "$file" ]] || continue
        cmd="${file##*/}"
        cmd="${cmd%.tsv}"
        if [[ -z "$prefix" || "$cmd" == "$prefix"* ]]; then
            if ((found == 0)); then
                _bash_qhelp_print_header
                found=1
            fi
            printf '  %-16s %s\n' "$cmd" "Available command help"
        fi
    done

    return $((found == 0))
}

_bash_qhelp_lookup() {
    local data_file="$1"
    local context="$2"
    local prefix="$3"
    local ctx tok desc
    local -a tokens=()
    local -a descs=()
    local i

    [[ -f "$data_file" ]] || return 1

    while IFS=$'\t' read -r ctx tok desc || [[ -n "$ctx" ]]; do
        # Ignore comments, blank lines, and CRLF leftovers.
        [[ -z "$ctx" || "$ctx" == \#* ]] && continue
        desc="${desc%$'\r'}"
        [[ "$ctx" == "$context" ]] || continue
        if [[ -z "$prefix" || "$tok" == "$prefix"* ]]; then
            tokens+=("$tok")
            descs+=("$desc")
        fi
    done < "$data_file"

    ((${#tokens[@]} > 0)) || return 1

    local width=16
    for ((i = 0; i < ${#tokens[@]}; i++)); do
        [[ "${tokens[i]}" == "<cr>" ]] && continue
        if ((${#tokens[i]} > width)); then
            width=${#tokens[i]}
        fi
    done

    _bash_qhelp_print_header
    for ((i = 0; i < ${#tokens[@]}; i++)); do
        if [[ "${tokens[i]}" == "<cr>" ]]; then
            printf '  <cr>\n'
        else
            printf '  %-*s %s\n' "$width" "${tokens[i]}" "${descs[i]}"
        fi
    done
    return 0
}

_bash_qhelp_handle() {
    local before="${READLINE_LINE:0:READLINE_POINT}"
    local len="${#before}"
    local i ch prev_ch next_ch
    local in_sq=0 in_dq=0 escaped=0 bt_active=0
    local bt_outer_start=0 bt_outer_dq=0
    local seg_start=0
    local -a sub_starts=()
    local -a sub_dqs=()
    local depth

    # Single scan: track quotes, escapes, substitutions, and the active command segment.
    for ((i = 0; i < len; i++)); do
        ch="${before:i:1}"
        if ((escaped)); then
            escaped=0
            continue
        fi
        if ((in_sq)); then
            [[ "$ch" == "'" ]] && in_sq=0
            continue
        fi
        if ((in_dq)); then
            if [[ "$ch" == '\' ]]; then
                escaped=1
            elif [[ "$ch" == '$' && $((i + 1)) -lt len && "${before:i+1:1}" == '(' ]]; then
                sub_starts+=("$seg_start")
                sub_dqs+=(1)
                in_dq=0
                seg_start=$((i + 2))
                ((i++))
            elif [[ "$ch" == '`' ]]; then
                bt_outer_start=$seg_start
                bt_outer_dq=1
                bt_active=1
                in_dq=0
                seg_start=$((i + 1))
            elif [[ "$ch" == '"' ]]; then
                in_dq=0
            fi
            continue
        fi
        case "$ch" in
            '\') escaped=1 ;;
            "'") in_sq=1 ;;
            '"') in_dq=1 ;;
            ';'|'|') seg_start=$((i + 1)) ;;
            '(')
                sub_starts+=("$seg_start")
                sub_dqs+=(0)
                seg_start=$((i + 1))
                ;;
            ')')
                depth=${#sub_starts[@]}
                if ((depth > 0)); then
                    ((depth--))
                    seg_start="${sub_starts[depth]}"
                    in_dq="${sub_dqs[depth]}"
                    unset "sub_starts[depth]" "sub_dqs[depth]"
                fi
                ;;
            '`')
                if ((bt_active)); then
                    seg_start=$bt_outer_start
                    in_dq=$bt_outer_dq
                    bt_active=0
                else
                    bt_outer_start=$seg_start
                    bt_outer_dq=0
                    bt_active=1
                    seg_start=$((i + 1))
                fi
                ;;
            '&')
                prev_ch=""
                next_ch=""
                ((i > 0)) && prev_ch="${before:i-1:1}"
                ((i + 1 < len)) && next_ch="${before:i+1:1}"
                # Do not split on redirections like 2>&1, <&0, &>/dev/null, or &>>/dev/null.
                if [[ "$prev_ch" != '>' && "$prev_ch" != '<' && "$next_ch" != '>' ]]; then
                    seg_start=$((i + 1))
                fi
                ;;
        esac
    done

    # Keep literal '?' when escaped or inside quotes.
    if ((escaped || in_sq || in_dq)); then
        _bash_qhelp_insert_literal
        return
    fi

    local segment="${before:seg_start}"
    # Trim leading whitespace.
    segment="${segment#"${segment%%[![:space:]]*}"}"

    # Determine whether the cursor sits after whitespace or inside a word.
    local trailing_ws=0
    local prefix=""
    local context_str="$segment"
    if [[ -z "$segment" ]]; then
        trailing_ws=1
    elif [[ "$segment" =~ [[:space:]]$ ]]; then
        trailing_ws=1
        context_str="${segment%"${segment##*[![:space:]]}"}"
    else
        prefix="${segment##*[[:space:]]}"
        if [[ "$segment" == *[[:space:]]* ]]; then
            context_str="${segment%"$prefix"}"
            context_str="${context_str%"${context_str##*[![:space:]]}"}"
        else
            context_str=""
        fi
    fi

    # Keep literal '?' for URLs and glob patterns.
    # Words containing '/' are still checked against command data (e.g. "usermod -s /?").
    if [[ "$prefix" == *"://"* || "$prefix" == *\** || "$prefix" == *\[* ]]; then
        _bash_qhelp_insert_literal
        return
    fi

    # Split context into quote-aware tokens so spaces inside quotes stay together
    # (e.g. 'sudo -p "my prompt" ip r?', 'sudo -p "> " ip r?', 'ip route show > "my log" ?').
    # Track unquoted redirection operators separately so quoted '>' is never treated as redirection,
    # and unspaced redirections like 'ip route show>log ?' are handled cleanly.
    local -a words=()
    if [[ -n "$context_str" ]]; then
        local -a raw_words=()
        local -a raw_kind=()
        local cur="" has_tok=0 t_quoted=0 ti tc tlen="${#context_str}" t_sq=0 t_dq=0 t_esc=0 op
        for ((ti = 0; ti < tlen; ti++)); do
            tc="${context_str:ti:1}"
            if ((t_esc)); then
                cur+="$tc"; has_tok=1; t_esc=0
            elif ((t_sq)); then
                if [[ "$tc" == "'" ]]; then
                    t_sq=0
                else
                    cur+="$tc"
                fi
                has_tok=1; t_quoted=1
            elif ((t_dq)); then
                if [[ "$tc" == '\' ]]; then
                    t_esc=1
                elif [[ "$tc" == '"' ]]; then
                    t_dq=0
                else
                    cur+="$tc"
                fi
                has_tok=1; t_quoted=1
            else
                case "$tc" in
                    '\') t_esc=1; has_tok=1 ;;
                    "'") t_sq=1; has_tok=1; t_quoted=1 ;;
                    '"') t_dq=1; has_tok=1; t_quoted=1 ;;
                    [[:space:]])
                        if ((has_tok)); then
                            raw_words+=("$cur"); raw_kind+=("w")
                            cur=""; has_tok=0; t_quoted=0
                        fi
                        ;;
                    '<'|'>')
                        if ((has_tok)) && ! [[ "$t_quoted" -eq 0 && "$cur" =~ ^[0-9]+$ ]]; then
                            raw_words+=("$cur"); raw_kind+=("w")
                            cur=""; has_tok=0; t_quoted=0
                        fi
                        op="$cur$tc"
                        cur=""; has_tok=0; t_quoted=0
                        if [[ "$tc" == '>' && $((ti + 1)) -lt tlen && "${context_str:ti+1:1}" == '>' ]]; then
                            op+=">"; ((ti++))
                        fi
                        if ((ti + 1 < tlen)) && [[ "${context_str:ti+1:1}" == '&' ]]; then
                            op+="&"; ((ti++))
                            local fd_digits=0
                            while ((ti + 1 < tlen)) && [[ "${context_str:ti+1:1}" == [0-9-] ]]; do
                                op+="${context_str:ti+1:1}"; ((ti++)); fd_digits=1
                            done
                            if ((fd_digits)); then
                                raw_words+=("$op"); raw_kind+=("fd")
                            else
                                raw_words+=("$op"); raw_kind+=("op")
                            fi
                        else
                            raw_words+=("$op"); raw_kind+=("op")
                        fi
                        ;;
                    '&')
                        if ((ti + 1 < tlen)) && [[ "${context_str:ti+1:1}" == '>' ]]; then
                            if ((has_tok)); then
                                raw_words+=("$cur"); raw_kind+=("w")
                                cur=""; has_tok=0; t_quoted=0
                            fi
                            op="&>"; ((ti++))
                            if ((ti + 1 < tlen)) && [[ "${context_str:ti+1:1}" == '>' ]]; then
                                op+=">"; ((ti++))
                            fi
                            raw_words+=("$op"); raw_kind+=("op")
                        else
                            cur+="$tc"; has_tok=1
                        fi
                        ;;
                    *) cur+="$tc"; has_tok=1 ;;
                esac
            fi
        done
        ((has_tok)) && raw_words+=("$cur") && raw_kind+=("w")

        local k=0 rn=${#raw_words[@]}
        while ((k < rn)); do
            if [[ "${raw_kind[k]}" == "fd" ]]; then
                ((k++))
                continue
            fi
            if [[ "${raw_kind[k]}" == "op" ]]; then
                if ((k + 1 >= rn)); then
                    if ((trailing_ws)); then
                        _bash_qhelp_print_header
                        printf '  <file>           Target file path\n'
                        return
                    fi
                    _bash_qhelp_insert_literal
                    return
                fi
                ((k += 2))
                continue
            fi
            words+=("${raw_words[k]}")
            ((k++))
        done
    fi
    # Handle leading "sudo" so sudo.tsv options, flags, "--", and wrapped commands all work.
    if ((${#words[@]} > 0)) && [[ "${words[0]}" == "sudo" ]]; then
        if ((${#words[@]} == 1)); then
            if [[ -n "$prefix" && "$prefix" != -* ]]; then
                words=()
            fi
        else
            local j=1
            local n=${#words[@]}
            local expect_arg=0 after_dd=0
            while ((j < n)); do
                case "${words[j]}" in
                    -u|-g|-C|-D|-h|-p|-R|-T|-U|--user|--group|--close-from|--chdir|--host|--prompt|--chroot|--command-timeout|--other-user)
                        if ((j + 1 < n)); then
                            ((j += 2))
                        else
                            expect_arg=1
                            break
                        fi
                        ;;
                    --user=*|--group=*|--close-from=*|--chdir=*|--host=*|--prompt=*|--chroot=*|--command-timeout=*|--other-user=*)
                        ((j++))
                        ;;
                    --)
                        ((j++))
                        after_dd=1
                        break
                        ;;
                    -*)
                        ((j++))
                        ;;
                    *)
                        break
                        ;;
                esac
            done
            if ((j < n && expect_arg == 0)); then
                words=("${words[@]:j}")
            elif ((expect_arg)); then
                if ((trailing_ws)); then
                    words=("sudo" "${words[n-1]}")
                else
                    _bash_qhelp_insert_literal
                    return
                fi
            elif ((after_dd)); then
                words=()
            elif [[ -z "$prefix" || "$prefix" == -* ]]; then
                words=("sudo")
            else
                words=()
            fi
        fi
    fi

    # Empty line, or typing the command name itself.
    if ((${#words[@]} == 0)); then
        if [[ "$prefix" == */* ]]; then
            _bash_qhelp_insert_literal
            return
        fi
        if _bash_qhelp_list_commands "$prefix"; then
            return
        fi
        if ((trailing_ws)); then
            _bash_qhelp_print_header
            printf '  No command definitions found.\n'
            return
        fi
        _bash_qhelp_insert_literal
        return
    fi

    local cmd="${words[0]}"
    local context="${words[*]}"
    # Never probe outside BASH_QHELP_DATA_DIR when the command contains '/'.
    if [[ "$cmd" == */* ]]; then
        if ((trailing_ws == 0)); then
            _bash_qhelp_insert_literal
            return
        fi
        _bash_qhelp_print_header
        printf "  No help data for '%s' yet.\n" "$cmd"
        return
    fi
    local data_file="$BASH_QHELP_DATA_DIR/${cmd}.tsv"

    if _bash_qhelp_lookup "$data_file" "$context" "$prefix"; then
        return
    fi

    # When typing inside a non-matching word (e.g. "ls file?"), insert literal '?'.
    if ((trailing_ws == 0)); then
        _bash_qhelp_insert_literal
        return
    fi

    # Trailing space after an unknown command or subcommand: show a short notice.
    _bash_qhelp_print_header
    if [[ ! -f "$data_file" ]]; then
        printf "  No help data for '%s' yet.\n" "$cmd"
    else
        printf "  No options defined for '%s'.\n" "$context"
    fi
}

bash-qhelp-on() {
    if ((_BASH_QHELP_ENABLED == 0)); then
        local _line _cmd _unesc _k _c
        _BASH_QHELP_PREV_BIND=""
        _BASH_QHELP_PREV_BIND_S=""
        _BASH_QHELP_PREV_BIND_X=""
        while IFS= read -r _line; do
            if [[ "$_line" == '"?" '* || "$_line" == '"?": '* ]]; then
                _cmd="${_line#'"?"'}"
                _cmd="${_cmd#:}"
                _cmd="${_cmd# }"
                if [[ "$_cmd" == \"*\" ]]; then
                    _cmd="${_cmd#\"}"
                    _cmd="${_cmd%\"}"
                    _unesc=""
                    for ((_k = 0; _k < ${#_cmd}; _k++)); do
                        _c="${_cmd:_k:1}"
                        if [[ "$_c" == '\' && $((_k + 1)) -lt ${#_cmd} ]]; then
                            ((_k++))
                            _unesc+="${_cmd:_k:1}"
                        else
                            _unesc+="$_c"
                        fi
                    done
                    _cmd="$_unesc"
                fi
                _BASH_QHELP_PREV_BIND_X="\"?\": $_cmd"
                break
            fi
        done < <(bind -X 2>/dev/null || true)
        if [[ -z "$_BASH_QHELP_PREV_BIND_X" ]]; then
            while IFS= read -r _line; do
                if [[ "$_line" == '"?":'* ]]; then
                    _BASH_QHELP_PREV_BIND_S="$_line"
                    break
                fi
            done < <(bind -s 2>/dev/null || true)
        fi
        if [[ -z "$_BASH_QHELP_PREV_BIND_X" && -z "$_BASH_QHELP_PREV_BIND_S" ]]; then
            while IFS= read -r _line; do
                if [[ "$_line" == '"?":'* ]]; then
                    _BASH_QHELP_PREV_BIND="$_line"
                    break
                fi
            done < <(bind -p 2>/dev/null || true)
        fi
    fi
    bind -x '"?": _bash_qhelp_handle'
    _BASH_QHELP_ENABLED=1
}

bash-qhelp-off() {
    if [[ -n "${_BASH_QHELP_PREV_BIND_X:-}" ]]; then
        bind -x "$_BASH_QHELP_PREV_BIND_X"
    elif [[ -n "${_BASH_QHELP_PREV_BIND_S:-}" ]]; then
        bind "$_BASH_QHELP_PREV_BIND_S"
    elif [[ -n "${_BASH_QHELP_PREV_BIND:-}" ]]; then
        bind "$_BASH_QHELP_PREV_BIND"
    else
        bind '"?": self-insert'
    fi
    _BASH_QHELP_ENABLED=0
}

bash-qhelp() {
    local sub="${1:-}"
    local cli="/usr/bin/bash-qhelp"
    if [[ ! -x "$cli" ]]; then
        cli="$_BASH_QHELP_SELF_DIR/../bin/bash-qhelp"
    fi
    if [[ ! -x "$cli" ]]; then
        printf 'bash-qhelp: helper CLI not found\n' >&2
        return 1
    fi

    local rc=0
    case "$sub" in
        enable)
            BASH_QHELP_WRAPPED=1 BASH_QHELP_IN_BASH=1 "$cli" "$@" || rc=$?
            if ((rc == 0)); then
                bash-qhelp-on
                printf 'Active in this Bash session (no source needed).\n'
            fi
            return "$rc"
            ;;
        disable)
            BASH_QHELP_WRAPPED=1 BASH_QHELP_IN_BASH=1 "$cli" "$@" || rc=$?
            if ((rc == 0)); then
                bash-qhelp-off
                printf 'Inactive in this Bash session.\n'
            fi
            return "$rc"
            ;;
        status)
            BASH_QHELP_WRAPPED=1 BASH_QHELP_IN_BASH=1 BASH_QHELP_ACTIVE="${_BASH_QHELP_ENABLED:-0}" "$cli" "$@" || rc=$?
            return "$rc"
            ;;
        *)
            BASH_QHELP_WRAPPED=1 BASH_QHELP_IN_BASH=1 "$cli" "$@"
            ;;
    esac
}

bash-qhelp-on
