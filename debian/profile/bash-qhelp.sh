# Enable bash-qhelp in interactive Bash sessions.
if [ -n "${BASH_VERSION:-}" ]; then
    case "$-" in
        *i*)
            if [ -r /usr/share/bash-qhelp/src/bash-qhelp.sh ]; then
                # shellcheck disable=SC1091
                . /usr/share/bash-qhelp/src/bash-qhelp.sh
            fi
            ;;
    esac
fi
