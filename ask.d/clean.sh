#!/bin/sh
# id: 3
# group: MAINTENANCE
# desc: Clean - remove compiled Lisp files
. "$(dirname "$0")/lib.sh"

set -e
enter

find . -type f -name '*.fasl' -delete
printf 'clean complete\n'
