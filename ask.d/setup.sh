#!/bin/sh
# id: 1
# group: SETUP
# desc: Setup - SBCL, Quicklisp and local project
. "$(dirname "$0")/lib.sh"

enter

fail() {
  printf 'FAIL  %s\n' "$1" >&2
  exit 1
}

ql_setup="$HOME/quicklisp/setup.lisp"
local_projects="$HOME/quicklisp/local-projects"
missing=0

if command -v sbcl >/dev/null 2>&1; then
  printf 'ok    sbcl\n'
else
  printf 'miss  sbcl\n'
  missing=1
fi

if command -v curl >/dev/null 2>&1 || command -v wget >/dev/null 2>&1; then
  printf 'ok    curl/wget\n'
else
  printf 'miss  curl/wget\n'
  missing=1
fi

if [ -f "$ql_setup" ]; then
  printf 'ok    quicklisp\n'
else
  printf 'miss  quicklisp\n'
  missing=1
fi

if [ "$missing" -ne 0 ]; then
  printf 'setup installing missing requirements\n'
  case "$(uname -s)" in
    Linux*)
      if command -v apt-get >/dev/null 2>&1; then
        if [ "$(id -u)" -eq 0 ]; then
          apt-get update || fail 'apt-get update failed'
          DEBIAN_FRONTEND=noninteractive apt-get install -y sbcl curl || fail 'apt-get install failed'
        elif command -v sudo >/dev/null 2>&1; then
          sudo apt-get update || fail 'apt-get update failed'
          DEBIAN_FRONTEND=noninteractive sudo apt-get install -y sbcl curl || fail 'apt-get install failed'
        else
          fail 'install sbcl and curl manually'
        fi
      else
        fail 'install sbcl and curl manually'
      fi
      ;;
    *)
      fail 'install sbcl and curl manually'
      ;;
  esac
fi

sbcl --version >/dev/null 2>&1 || fail 'sbcl missing after setup'

if [ ! -f "$ql_setup" ]; then
  curl -fsSL https://beta.quicklisp.org/quicklisp.lisp -o /tmp/activitypub-quicklisp.lisp || \
    wget -q https://beta.quicklisp.org/quicklisp.lisp -O /tmp/activitypub-quicklisp.lisp || \
    fail 'could not download quicklisp.lisp'
  sbcl --non-interactive \
    --load /tmp/activitypub-quicklisp.lisp \
    --eval '(quicklisp-quickstart:install)' \
    --eval '(sb-ext:exit)' || fail 'quicklisp install failed'
fi

[ -f "$ql_setup" ] || fail 'quicklisp missing after setup'

mkdir -p "$local_projects" || fail 'cannot create quicklisp/local-projects'
target="$local_projects/activitypub-federation-commonlisp"
if [ -e "$target" ] || [ -L "$target" ]; then
  if [ -f "$target/activitypub-federation-commonlisp.asd" ] && \
     cmp -s "$target/activitypub-federation-commonlisp.asd" "$ROOT/activitypub-federation-commonlisp.asd"; then
    printf 'ok    existing local project\n'
  else
    rm -rf "$target" || fail 'cannot replace existing local project'
    ln -sfn "$ROOT" "$target" || fail 'cannot register local project'
  fi
else
  ln -sfn "$ROOT" "$target" || fail 'cannot register local project'
fi

printf 'ok    local project\n'
printf 'setup complete; run task 2\n'
