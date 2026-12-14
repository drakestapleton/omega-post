#!/bin/sh
# Build omega-post with the pinned Pure Seeded Omega compiler (PIN).
#   ./build.sh [UNITS-FILE [OUTPUT]]   default: src/UNITS -> build/omega-post
#   OMC=/path/to/omc                   default: $HOME/omega-mv/seed/out/omc (or ./omc)
set -eu
cd "$(dirname "$0")"

die() { echo "build.sh: $2" >&2; exit "$1"; }

UNITS=${1:-src/UNITS}
OUT=${2:-build/omega-post}
if [ -n "${OMC:-}" ]; then
  OMC_BIN="$OMC"
elif [ -x ./omc ]; then
  OMC_BIN=./omc
elif [ -x "$HOME/omega-mv/seed/out/omc" ]; then
  OMC_BIN="$HOME/omega-mv/seed/out/omc"
else
  die 2 "no pinned omc found (set OMC=/path/to/omc)"
fi

[ -f PIN ] || die 2 "PIN is missing"
set -- $(cat PIN)
[ $# -eq 4 ] && [ "$1" = omega-mv ] && [ "$3" = omc-sha256 ] || die 2 "PIN must be two lines: omega-mv REV, omc-sha256 SHA"
rev=$2 sha=$4
case $rev$sha in *[!0-9a-f]*) die 2 "PIN: REV and SHA must be lowercase hex" ;; esac
[ ${#rev} -eq 40 ] && [ ${#sha} -eq 64 ] || die 2 "PIN: invalid REV/SHA length"

if command -v sha256sum >/dev/null 2>&1; then
  got=$(sha256sum "$OMC_BIN" | cut -d" " -f1)
else
  got=$(shasum -a 256 "$OMC_BIN" | cut -d" " -f1)
fi
[ "$got" = "$sha" ] || die 2 "$OMC_BIN has sha256 $got, expected $sha (omega-mv $rev:seed/out/omc)"

mkdir -p build "$(dirname "$OUT")"
unit="$OUT.om"
{
  printf "om2\n"
  grep -v "^ *#" "$UNITS" | grep -v "^ *$" | while read -r f; do
    [ -f "$f" ] || die 2 "missing unit file: $f"
    sed "s/^export fn /fn /" "$f" | grep -v "^om2$"
  done
} > "$unit"

rc=0
"$OMC_BIN" < "$unit" > "$OUT.new" 2> "$OUT.err" || rc=$?
if [ $rc -ne 0 ]; then
  cat "$OUT.err" >&2
  rm -f "$OUT.new"
  die 1 "omc refused unit (exit $rc); see $unit"
fi
chmod 755 "$OUT.new"
mv "$OUT.new" "$OUT"
if command -v sha256sum >/dev/null 2>&1; then
  sha256sum "$OUT"
else
  shasum -a 256 "$OUT"
fi
