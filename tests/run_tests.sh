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
assert_contains "sudo ? shows -u" "$out" "  -u "
assert_contains "sudo ? shows -l" "$out" "  -l "
assert_contains "sudo ? hints command browsing" "$out" "  <command> "

out="$(run_help 'sudo -')"
assert_contains "sudo -? shows -i" "$out" "  -i "

out="$(run_help 'sudo sys')"
assert_contains "sudo sys? lists systemctl" "$out" "  systemctl "

out="$(run_help 'sudo systemctl ')"
assert_contains "sudo systemctl ? shows status" "$out" "  status "
assert_contains "sudo systemctl ? shows <cr>" "$out" "  <cr>"

out="$(run_help 'sudo -u root systemctl ')"
assert_contains "sudo -u root systemctl ? shows status" "$out" "  status "

out="$(run_help 'sudo --user root ip r')"
assert_contains "sudo --user root ip r? shows route" "$out" "  route "

out="$(run_help 'sudo --user=root ip r')"
assert_contains "sudo --user=root ip r? shows route" "$out" "  route "

out="$(run_help 'sudo -p "my prompt" ip r')"
assert_contains 'sudo -p "my prompt" ip r? shows route' "$out" "  route "

out="$(run_help 'sudo -p "" ip r')"
assert_contains 'sudo -p "" ip r? shows route' "$out" "  route "

out="$(run_help 'sudo -p "> " ip r')"
assert_contains 'sudo -p "> " ip r? shows route' "$out" "  route "
assert_not_contains 'sudo -p "> " ip r? does not suggest rm' "$out" "  rm "

out="$(run_help 'sudo -- ')"
assert_contains "sudo -- ? lists commands" "$out" "  systemctl "
assert_not_contains "sudo -- ? does not show sudo flags" "$out" "  -u "

out="$(run_help 'sudo -u root ')"
assert_contains "sudo -u root ? shows -i" "$out" "  -i "

out="$(run_help 'ss state ')"
assert_contains "ss state ? shows established" "$out" "  established "

out="$(run_help 'journalctl -p ')"
assert_contains "journalctl -p ? shows emerg" "$out" "  emerg "
assert_contains "journalctl -p ? shows debug" "$out" "  debug "

out="$(run_help 'apt list ')"
assert_contains "apt list ? shows --installed" "$out" "  --installed "
assert_contains "apt list ? shows <cr>" "$out" "  <cr>"

out="$(run_help 'apt update ')"
assert_contains "apt update ? shows <cr>" "$out" "  <cr>"

out="$(run_help 'apt clean ')"
assert_contains "apt clean ? shows <cr>" "$out" "  <cr>"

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

out="$(run_help 'usermod -s /')"
assert_contains "usermod -s /? shows /bin/bash" "$out" "  /bin/bash "
assert_contains "usermod -s /? shows /usr/sbin/nologin" "$out" "  /usr/sbin/nologin "

out="$(run_help 'chsh -s /u')"
assert_contains "chsh -s /u? shows /usr/sbin/nologin" "$out" "  /usr/sbin/nologin "
assert_not_contains "chsh -s /u? hides /bin/bash" "$out" "  /bin/bash "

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
assert_contains "ssh -o ? shows StrictHostKeyChecking=no" "$out" "  StrictHostKeyChecking=no    "
assert_contains "ssh -o ? aligns columns beyond 16 chars" "$out" "  UserKnownHostsFile=/dev/null "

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

# Chained command, subshell, redirection & mid-line cursor
out="$(run_help 'echo hi && ip r')"
assert_contains "chained && ip r? shows route" "$out" "  route "

out="$(run_help 'echo $(ip r')"
assert_contains 'subshell $(ip r? shows route' "$out" "  route "

out="$(run_help 'echo "$(ip r')"
assert_contains 'quoted subshell "$(ip r? shows route' "$out" "  route "

out="$(run_help 'echo $(ip route) ')"
assert_contains 'after $(ip route) ? returns to echo' "$out" "No help data for 'echo' yet."

out="$(run_help 'echo `ip route` ')"
assert_contains 'after backtick `ip route` ? returns to echo' "$out" "No help data for 'echo' yet."

out="$(run_help 'ip route show 2>&1 ')"
assert_contains "redirection 2>&1 stays on ip route show" "$out" "  default "
assert_not_contains "redirection 2>&1 does not treat 1 as command" "$out" "No help data for '1'"

out="$(run_help 'ip route show &> /dev/null ')"
assert_contains "redirection &> /dev/null stays on ip route show" "$out" "  default "

out="$(run_help 'ip route show >/dev/null 2>&1 ')"
assert_contains "redirection >/dev/null 2>&1 stays on ip route show" "$out" "  default "

out="$(run_help 'ip route show > ')"
assert_contains "redirection > ? shows <file>" "$out" "  <file> "
assert_not_contains "redirection > ? hides <cr>" "$out" "  <cr>"

out="$(run_help 'ip route show > "my log" ')"
assert_contains 'redirection > "my log" ? stays on ip route show' "$out" "  default "

out="$(run_help 'ip route show>log ')"
assert_contains 'unspaced redirection >log ? stays on ip route show' "$out" "  default "

out="$(run_help 'ip route show 2>& 1 ')"
assert_contains 'redirection 2>& 1 ? stays on ip route show' "$out" "  default "

out="$(run_help 'ip route show >&log ')"
assert_contains 'redirection >&log ? stays on ip route show' "$out" "  default "

# Prove ../ traversal never reads a .tsv file outside BASH_QHELP_DATA_DIR.
trav_root="$(mktemp -d)"
mkdir -p "$trav_root/data"
printf 'secret\t--leaked\tShould never be read\n' > "$trav_root/secret.tsv"
trav_out="$(
    PS1='test$ ' \
    BASH_QHELP_DATA_DIR="$trav_root/data" \
    bash --norc --noprofile -i -c '
        bind() { :; }
        source "$1"
        READLINE_LINE="../secret "
        READLINE_POINT=${#READLINE_LINE}
        _bash_qhelp_handle
    ' _ "$PLUGIN" 2>/dev/null
)"
rm -rf "$trav_root"
assert_contains "command with / is rejected" "$trav_out" "No help data for '../secret' yet."
assert_not_contains "command with / does not read parent .tsv" "$trav_out" "--leaked"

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
assert_literal "absolute path" 'cat /etc/ho'
assert_literal "leading path command" '/usr/bin/l'
assert_literal "sudo -u username argument" 'sudo -u sys'
assert_literal "redirection filename glob" 'ip route show > foo'

# Real Readline bind save/restore tests (no mock bind()).
real_bind_p="$(
    BASH_QHELP_DATA_DIR="$DATA_DIR" \
    bash --norc --noprofile -i -c '
        bind "\"?\": reverse-search-history"
        source "$1"
        bash-qhelp-off
        printf "OFF_P=%s\n" "$(bind -p | grep -F "\"?\":")"
        source "$1"
        printf "RELOAD_ENABLED=%s\n" "$_BASH_QHELP_ENABLED"
    ' _ "$PLUGIN" 2>/dev/null
)"
assert_contains "real bind -p restored" "$real_bind_p" 'OFF_P="?": reverse-search-history'
assert_contains "real double-source keeps off" "$real_bind_p" "RELOAD_ENABLED=0"

real_bind_x="$(
    BASH_QHELP_DATA_DIR="$DATA_DIR" \
    bash --norc --noprofile -i -c '
        bind -x "\"?\": printf \"%s\\n\" \"hi there\""
        before="$(bind -X)"
        source "$1"
        bash-qhelp-off
        after="$(bind -X)"
        [[ "$before" == "$after" ]] && echo "MATCH_X=1" || printf "DIFF_X=[%s]vs[%s]\n" "$before" "$after"
    ' _ "$PLUGIN" 2>/dev/null
)"
assert_contains "real bind -x with quotes restored verbatim" "$real_bind_x" "MATCH_X=1"

real_bind_s="$(
    BASH_QHELP_DATA_DIR="$DATA_DIR" \
    bash --norc --noprofile -i -c '
        bind "\"?\": \"macro-text\""
        before="$(bind -s | grep -F "\"?\":")"
        source "$1"
        bash-qhelp-off
        after="$(bind -s | grep -F "\"?\":")"
        [[ -n "$before" && "$before" == "$after" ]] && echo "MATCH_S=1" || printf "DIFF_S=[%s]vs[%s]\n" "$before" "$after"
    ' _ "$PLUGIN" 2>/dev/null
)"
assert_contains "real bind -s macro restored verbatim" "$real_bind_s" "MATCH_S=1"

# Verify every data/*.tsv context starts with its filename command.
ctx_mismatch=0
for f in "$DATA_DIR"/*.tsv; do
    [[ -f "$f" ]] || continue
    expected_cmd="${f##*/}"
    expected_cmd="${expected_cmd%.tsv}"
    while IFS=$'\t' read -r ctx _tok _desc || [[ -n "$ctx" ]]; do
        [[ -z "$ctx" || "$ctx" == \#* ]] && continue
        first_word="${ctx%% *}"
        if [[ "$first_word" != "$expected_cmd" ]]; then
            fail "${f##*/}: context '$ctx' does not start with '$expected_cmd'"
            ctx_mismatch=1
        fi
    done < "$f"
done
((ctx_mismatch == 0)) && pass

CLI="$REPO_ROOT/bin/bash-qhelp"

# Verify bash-qhelp helper CLI syntax and behavior in an isolated temp file.
if bash -n "$CLI"; then
    pass
else
    fail "bash -n syntax check failed for $CLI"
fi

cli_tmp="$(mktemp -d)"
cli_rc="$cli_tmp/.bashrc"
cli_status=0
cli_out="$(BASH_QHELP_BASHRC="$cli_rc" bash "$CLI" status)" || cli_status=$?
if ((cli_status == 1)); then
    pass
else
    fail "cli status on missing bashrc expected exit 1, got $cli_status"
fi
assert_contains "cli status disabled output" "$cli_out" "disabled"

printf 'export FOO=bar' > "$cli_rc"
cli_out="$(BASH_QHELP_BASHRC="$cli_rc" bash "$CLI" enable)"
assert_contains "cli enable output" "$cli_out" "Enabled bash-qhelp"
assert_contains "cli enable keeps existing line" "$(cat "$cli_rc")" "export FOO=bar"
assert_contains "cli enable adds marker start" "$(cat "$cli_rc")" "# >>> bash-qhelp >>>"
assert_contains "cli enable adds source line" "$(cat "$cli_rc")" "/usr/share/bash-qhelp/src/bash-qhelp.sh"
assert_contains "cli enable adds marker end" "$(cat "$cli_rc")" "# <<< bash-qhelp <<<"

# Ensure missing trailing newline did not glue marker to previous line.
if grep -q '^export FOO=bar$' "$cli_rc"; then
    pass
else
    fail "cli enable glued marker onto line without trailing newline"
fi

# Idempotent enable: second run does not duplicate block.
cli_out="$(BASH_QHELP_BASHRC="$cli_rc" bash "$CLI" enable)"
assert_contains "cli enable idempotent message" "$cli_out" "already enabled"
if (($(grep -c '# >>> bash-qhelp >>>' "$cli_rc") == 1)); then
    pass
else
    fail "cli enable duplicated marker block"
fi

cli_status=0
cli_out="$(BASH_QHELP_BASHRC="$cli_rc" bash "$CLI" status)" || cli_status=$?
if ((cli_status == 0)); then
    pass
else
    fail "cli status after enable expected exit 0, got $cli_status"
fi
assert_contains "cli status enabled output" "$cli_out" "enabled"

# Disable removes managed block and preserves unrelated content.
cli_out="$(BASH_QHELP_BASHRC="$cli_rc" bash "$CLI" disable)"
assert_contains "cli disable output" "$cli_out" "Disabled bash-qhelp"
assert_contains "cli disable keeps existing line" "$(cat "$cli_rc")" "export FOO=bar"
assert_not_contains "cli disable removes marker start" "$(cat "$cli_rc")" "# >>> bash-qhelp >>>"
assert_not_contains "cli disable removes source line" "$(cat "$cli_rc")" "/usr/share/bash-qhelp/src/bash-qhelp.sh"

# Legacy un-marked manual source line is detected and cleanly removed.
printf 'export KEEP=1\n[ -r /usr/share/bash-qhelp/src/bash-qhelp.sh ] && . /usr/share/bash-qhelp/src/bash-qhelp.sh\n' > "$cli_rc"
cli_out="$(BASH_QHELP_BASHRC="$cli_rc" bash "$CLI" enable)"
assert_contains "cli enable recognizes manual line" "$cli_out" "already enabled"
cli_out="$(BASH_QHELP_BASHRC="$cli_rc" bash "$CLI" disable)"
assert_contains "cli disable removes manual line" "$cli_out" "Disabled bash-qhelp"
assert_contains "cli disable keeps KEEP=1" "$(cat "$cli_rc")" "export KEEP=1"
assert_not_contains "cli disable removed manual source line" "$(cat "$cli_rc")" "/usr/share/bash-qhelp/src/bash-qhelp.sh"

cli_out="$(BASH_QHELP_BASHRC="$cli_rc" bash "$CLI" disable)"
assert_contains "cli disable when already off" "$cli_out" "not enabled"

cli_out="$(BASH_QHELP_BASHRC="$cli_rc" bash "$CLI" --help)"
assert_contains "cli --help prints usage" "$cli_out" "Usage: bash-qhelp"

cli_status=0
BASH_QHELP_BASHRC="$cli_rc" bash "$CLI" bogus >/dev/null 2>&1 || cli_status=$?
if ((cli_status != 0)); then
    pass
else
    fail "cli bogus subcommand should fail"
fi

# Verify systemctl-style status details, wrapped mode, and Zsh note suppression.
cli_out="$(BASH_QHELP_BASHRC="$cli_rc" BASH_QHELP_ACTIVE=1 bash "$CLI" status || true)"
assert_contains "cli status shows disabled dot" "$cli_out" "○ bash-qhelp — disabled"
assert_contains "cli status shows Non-login Bash" "$cli_out" "Non-login Bash : disabled"
assert_contains "cli status shows Login Bash" "$cli_out" "Login Bash"
assert_contains "cli status shows active current shell" "$cli_out" "Current shell  : active"

cli_out="$(BASH_QHELP_BASHRC="$cli_rc" BASH_QHELP_WRAPPED=1 BASH_QHELP_IN_BASH=1 SHELL=/bin/zsh bash "$CLI" enable)"
assert_not_contains "cli wrapped enable hides source hint" "$cli_out" "Open a new Bash terminal"
assert_not_contains "cli in-bash enable hides zsh note" "$cli_out" "login shell is 'zsh'"

cli_out="$(BASH_QHELP_BASHRC="$cli_rc" BASH_QHELP_ACTIVE=0 bash "$CLI" status)"
assert_contains "cli status shows enabled dot" "$cli_out" "● bash-qhelp — enabled"
assert_contains "cli status shows inactive current shell" "$cli_out" "Current shell  : inactive"

cli_rc_zsh="$cli_tmp/.bashrc_zsh"
cli_out="$(BASH_QHELP_BASHRC="$cli_rc_zsh" SHELL=/bin/zsh bash "$CLI" enable)"
assert_contains "cli outside-bash enable shows zsh note" "$cli_out" "login shell is 'zsh'"

# Verify shell wrapper toggles active session immediately without sourcing.
wrap_rc="$cli_tmp/.bashrc_wrap"
wrap_out="$(
    BASH_QHELP_DATA_DIR="$DATA_DIR" \
    BASH_QHELP_BASHRC="$wrap_rc" \
    bash --norc --noprofile -i -c '
        bind() { :; }
        source "$1"
        bash-qhelp status || true
        bash-qhelp enable
        printf "AFTER_ENABLE=%s\n" "$_BASH_QHELP_ENABLED"
        bash-qhelp status
        bash-qhelp disable
        printf "AFTER_DISABLE=%s\n" "$_BASH_QHELP_ENABLED"
    ' _ "$PLUGIN" 2>/dev/null
)"
assert_contains "wrapper status shows active" "$wrap_out" "Current shell  : active"
assert_contains "wrapper enable activates immediately" "$wrap_out" "AFTER_ENABLE=1"
assert_contains "wrapper enable prints no-source message" "$wrap_out" "no source needed"
assert_contains "wrapper disable deactivates immediately" "$wrap_out" "AFTER_DISABLE=0"
rm -rf "$cli_tmp"

printf 'Tests: %d passed, %d failed\n' "$PASS" "$FAIL"
((FAIL == 0))
