# bash-qhelp: Cisco IOS '?' style context-sensitive help plugin for Bash.
# Copyright (C) 2026 Hemid204
# SPDX-License-Identifier: GPL-3.0-or-later

# Only activate inside interactive Bash shells.
[[ $- == *i* ]] || return 0

_BASH_QHELP_SELF_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
: "${BASH_QHELP_DATA_DIR:=$_BASH_QHELP_SELF_DIR/../data}"
_BASH_QHELP_ENABLED=0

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

    _bash_qhelp_print_header
    for ((i = 0; i < ${#tokens[@]}; i++)); do
        if [[ "${tokens[i]}" == "<cr>" ]]; then
            printf '  <cr>\n'
        else
            printf '  %-16s %s\n' "${tokens[i]}" "${descs[i]}"
        fi
    done
    return 0
}

_bash_qhelp_handle() {
    local before="${READLINE_LINE:0:READLINE_POINT}"
    local len="${#before}"
    local i ch
    local in_sq=0 in_dq=0 escaped=0
    local seg_start=0

    # Single scan: track quotes, escapes, and the start of the active command segment.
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
            elif [[ "$ch" == '"' ]]; then
                in_dq=0
            fi
            continue
        fi
        case "$ch" in
            '\') escaped=1 ;;
            "'") in_sq=1 ;;
            '"') in_dq=1 ;;
            ';'|'|'|'&') seg_start=$((i + 1)) ;;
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

    # Keep literal '?' for URLs and file paths/globs.
    if [[ "$prefix" == *"://"* || "$prefix" == */* || "$prefix" == *\** || "$prefix" == *\[* ]]; then
        _bash_qhelp_insert_literal
        return
    fi

    # Normalize internal spacing so "ip   addr" matches "ip addr", and skip a leading "sudo".
    local -a words=()
    if [[ -n "$context_str" ]]; then
        read -ra words <<< "$context_str"
        if [[ "${words[0]}" == "sudo" ]]; then
            words=("${words[@]:1}")
        fi
    fi

    # Empty line, bare "sudo", or typing the command name itself.
    if ((${#words[@]} == 0)); then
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
    bind -x '"?": _bash_qhelp_handle'
    _BASH_QHELP_ENABLED=1
}

bash-qhelp-off() {
    bind '"?": self-insert'
    _BASH_QHELP_ENABLED=0
}

bash-qhelp-on
