#!/usr/bin/env bash
# Automated test suite for bash-qhelp (pure Bash, zero external test frameworks).
set -euo pipefail

REPO_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
PLUGIN="$REPO_ROOT/src/bash-qhelp.sh"
DATA_DIR="$REPO_ROOT/data"

PASS=0
FAIL=0

pass() {
    PASS=$((PASS + 1))
}

fail() {
    printf 'FAIL: %s\n' "$1" >&2
    FAIL=$((FAIL + 1))
}

assert_contains() {
    local name="$1" haystack="$2" needle="$3"
    if [[ "$haystack" == *"$needle"* ]]; then
        pass
    else
        fail "$name (expected output to contain: '$needle', got: '$haystack')"
    fi
}

assert_not_contains() {
    local name="$1" haystack="$2" needle="$3"
    if [[ "$haystack" != *"$needle"* ]]; then
        pass
    else
        fail "$name (expected output NOT to contain: '$needle')"
    fi
}

# 1. Syntax check
if bash -n "$PLUGIN"; then
    pass
else
    fail "bash -n syntax check failed for $PLUGIN"
fi

# 2. Validate every data/*.tsv file (LF line endings and exactly 3 tab-separated columns)
tsv_count=0
for f in "$DATA_DIR"/*.tsv; do
    [[ -f "$f" ]] || continue
    tsv_count=$((tsv_count + 1))
    if LC_ALL=C grep -q $'\r' "$f"; then
        fail "CRLF found in ${f##*/}"
    else
        pass
    fi
    line_no=0
    bad_file=0
    while IFS= read -r line || [[ -n "$line" ]]; do
        line_no=$((line_no + 1))
        [[ -z "$line" || "$line" == \#* ]] && continue
        only_tabs="${line//[^$'\t']/}"
        if ((${#only_tabs} != 2)); then
            fail "${f##*/}:$line_no expected 2 tabs, got ${#only_tabs}"
            bad_file=1
        fi
        IFS=$'\t' read -r ctx tok _desc <<< "$line"
        if [[ -z "$ctx" || -z "$tok" ]]; then
            fail "${f##*/}:$line_no empty context or token"
            bad_file=1
        fi
    done < "$f"
    ((bad_file == 0)) && pass
done

if ((tsv_count >= 71)); then
    pass
else
    fail "expected at least 71 .tsv files, found $tsv_count"
fi

# 3. Functional tests using a clean interactive-free harness (override bind).
run_help() {
    local line="$1"
    local point="${2:-${#line}}"
    PS1='test$ ' \
    BASH_QHELP_DATA_DIR="$DATA_DIR" \
    bash --norc --noprofile -i -c '
        bind() { :; }
        source "$1"
        READLINE_LINE="$2"
        READLINE_POINT="$3"
        _bash_qhelp_handle
        printf "\n__LINE__=%s\n__POINT__=%s\n" "$READLINE_LINE" "$READLINE_POINT"
    ' _ "$PLUGIN" "$line" "$point" 2>/dev/null
}

# Command list & prefix matching
out="$(run_help '')"
for cmd in ip ss systemctl journalctl apt ls df grep usermod getent passwd gpasswd find tar ssh git; do
    assert_contains "empty line lists $cmd" "$out" "  $cmd "
done

out="$(run_help 'df')"
assert_contains "df? shows df" "$out" "  df "

# Subcommands & context matching
out="$(run_help 'ip ')"
assert_contains "ip ? shows addr" "$out" "  addr "
assert_contains "ip ? shows route" "$out" "  route "
assert_contains "ip ? keeps header" "$out" "test\$ ip ?"
assert_contains "ip ? keeps READLINE_LINE" "$out" "__LINE__=ip "

out="$(run_help 'ip r')"
assert_contains "ip r? shows route" "$out" "  route "
assert_contains "ip r? shows rule" "$out" "  rule "
assert_not_contains "ip r? hides addr" "$out" "  addr "

out="$(run_help 'ip route ')"
assert_contains "ip route ? shows show" "$out" "  show "
assert_contains "ip route ? shows <cr>" "$out" "  <cr>"

out="$(run_help 'sudo ')"
assert_contains "sudo ? lists systemctl" "$out" "  systemctl "

out="$(run_help 'sudo systemctl ')"
assert_contains "sudo systemctl ? shows status" "$out" "  status "
assert_contains "sudo systemctl ? shows <cr>" "$out" "  <cr>"

out="$(run_help 'ss state ')"
assert_contains "ss state ? shows established" "$out" "  established "

out="$(run_help 'journalctl -p ')"
assert_contains "journalctl -p ? shows emerg" "$out" "  emerg "
assert_contains "journalctl -p ? shows debug" "$out" "  debug "

out="$(run_help 'apt list ')"
assert_contains "apt list ? shows --installed" "$out" "  --installed "
assert_contains "apt list ? shows <cr>" "$out" "  <cr>"

out="$(run_help 'ls -')"
assert_contains "ls -? shows -l" "$out" "  -l "
assert_contains "ls -? shows --color=auto" "$out" "  --color=auto "

out="$(run_help 'df ')"
assert_contains "df ? shows -h" "$out" "  -h "
assert_contains "df ? shows <cr>" "$out" "  <cr>"

out="$(run_help 'grep ')"
assert_contains "grep ? shows -i" "$out" "  -i "
assert_contains "grep ? shows -r" "$out" "  -r "

out="$(run_help 'usermod ')"
assert_contains "usermod ? shows -a" "$out" "  -a "
assert_contains "usermod ? shows -G" "$out" "  -G "

out="$(run_help 'usermod -s ')"
assert_contains "usermod -s ? shows /bin/bash" "$out" "  /bin/bash "

out="$(run_help 'getent ')"
assert_contains "getent ? shows passwd" "$out" "  passwd "
assert_contains "getent ? shows group" "$out" "  group "

out="$(run_help 'passwd ')"
assert_contains "passwd ? shows -S" "$out" "  -S "
assert_contains "passwd ? shows <cr>" "$out" "  <cr>"

out="$(run_help 'gpasswd ')"
assert_contains "gpasswd ? shows -a" "$out" "  -a "
assert_contains "gpasswd ? shows -d" "$out" "  -d "

out="$(run_help 'find -type ')"
assert_contains "find -type ? shows f" "$out" "  f "
assert_contains "find -type ? shows d" "$out" "  d "

out="$(run_help 'tar ')"
assert_contains "tar ? shows -x" "$out" "  -x "
assert_contains "tar ? shows -z" "$out" "  -z "

out="$(run_help 'ssh -o ')"
assert_contains "ssh -o ? shows StrictHostKeyChecking=no" "$out" "  StrictHostKeyChecking=no "

out="$(run_help 'git log ')"
assert_contains "git log ? shows --oneline" "$out" "  --oneline "
assert_contains "git log ? shows <cr>" "$out" "  <cr>"

out="$(run_help 'useradd ')"
assert_contains "useradd ? shows -m" "$out" "  -m "
assert_contains "useradd ? shows -s" "$out" "  -s "

out="$(run_help 'chage ')"
assert_contains "chage ? shows -l" "$out" "  -l "

out="$(run_help 'man ')"
assert_contains "man ? shows -k" "$out" "  -k "
assert_contains "man ? shows 1" "$out" "  1 "

out="$(run_help 'free ')"
assert_contains "free ? shows -h" "$out" "  -h "

out="$(run_help 'du ')"
assert_contains "du ? shows -h" "$out" "  -h "
assert_contains "du ? shows -s" "$out" "  -s "

out="$(run_help 'lshw -C ')"
assert_contains "lshw -C ? shows network" "$out" "  network "

out="$(run_help 'nl -b ')"
assert_contains "nl -b ? shows a" "$out" "  a "

out="$(run_help 'gzip ')"
assert_contains "gzip ? shows -d" "$out" "  -d "

out="$(run_help 'ping ')"
assert_contains "ping ? shows -c" "$out" "  -c "

out="$(run_help 'dig ')"
assert_contains "dig ? shows +short" "$out" "  +short "

out="$(run_help 'ps ')"
assert_contains "ps ? shows aux" "$out" "  aux "

# Chained command & mid-line cursor
out="$(run_help 'echo hi && ip r')"
assert_contains "chained && ip r? shows route" "$out" "  route "

out="$(run_help 'ip route' 3)"
assert_contains "mid-line cursor header" "$out" "test\$ ip ?route"
assert_contains "mid-line cursor keeps line" "$out" "__LINE__=ip route"
assert_contains "mid-line cursor keeps point" "$out" "__POINT__=3"

# Literal '?' protection cases
assert_literal() {
    local name="$1" input="$2"
    local result expected_line expected_point
    result="$(run_help "$input")"
    expected_line="${input}?"
    expected_point="$((${#input} + 1))"
    assert_contains "$name inserts literal ?" "$result" "__LINE__=${expected_line}"
    assert_contains "$name advances cursor" "$result" "__POINT__=${expected_point}"
}

assert_literal "ls file?" 'ls file'
assert_literal "echo hi?" 'echo hi'
assert_literal "double quote" 'echo "hi'
assert_literal "single quote" "echo 'hi"
assert_literal "backslash escape" 'echo \'
assert_literal "URL query" 'curl https://example.com'
assert_literal "relative path" 'cat ./file'

# Toggle on/off
toggle_out="$(
    BASH_QHELP_DATA_DIR="$DATA_DIR" \
    bash --norc --noprofile -i -c '
        bind() { :; }
        source "$1"
        printf "init=%s\n" "$_BASH_QHELP_ENABLED"
        bash-qhelp-off
        printf "off=%s\n" "$_BASH_QHELP_ENABLED"
        bash-qhelp-on
        printf "on=%s\n" "$_BASH_QHELP_ENABLED"
    ' _ "$PLUGIN" 2>/dev/null
)"
assert_contains "toggle init on" "$toggle_out" "init=1"
assert_contains "toggle off" "$toggle_out" "off=0"
assert_contains "toggle on" "$toggle_out" "on=1"

printf 'Tests: %d passed, %d failed\n' "$PASS" "$FAIL"
((FAIL == 0))
