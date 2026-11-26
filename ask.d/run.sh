#!/bin/sh
# id: 2
# group: RUN
# desc: Run - local federation demo
. "$(dirname "$0")/lib.sh"

set -e
enter

command -v sbcl >/dev/null 2>&1 || { printf 'FAIL  sbcl missing; run task 1\n' >&2; exit 1; }
[ -f "$HOME/quicklisp/setup.lisp" ] || { printf 'FAIL  quicklisp missing; run task 1\n' >&2; exit 1; }

sbcl --script main.lisp "$@"
