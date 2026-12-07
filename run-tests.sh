#!/usr/bin/env bash
# Führt die Mock-Tests aller Addon-Repos aus. Erwartet die Repos als Geschwisterordner:
#   ../wow-guildhorizon-addon  ../wow-guildhorizon-raidcoverage  ../wow-guildhorizon-raidguide
# Aufruf aus diesem Repo: ./run-tests.sh [addon|raidcoverage|raidguide]   (ohne Argument: alle)
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(dirname "$HERE")"
LUA="${LUA:-lua5.1}"
fail=0
run() {   # run <Kurzname> <Repo-Ordner>
  local name="$1" repo="$ROOT/$2"
  [ -d "$repo" ] || { echo "== $name: $repo fehlt – NICHT AUSGEFÜHRT"; fail=1; return; }
  echo "== $name"
  ( cd "$repo" && GH_MAIN="${GH_MAIN:-$ROOT/wow-guildhorizon-addon}" "$LUA" "$HERE/$name/tests/test_addon.lua" ) || fail=1
}
want="${1:-all}"
[ "$want" = all ] || [ "$want" = addon ]        && run addon wow-guildhorizon-addon
[ "$want" = all ] || [ "$want" = raidcoverage ] && run raidcoverage wow-guildhorizon-raidcoverage
[ "$want" = all ] || [ "$want" = raidguide ]    && run raidguide wow-guildhorizon-raidguide
exit $fail
