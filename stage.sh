#!/usr/bin/env bash
# Legt neben den Repos den Arbeitsordner ../_stage an: Symlinks mit den Addon-Namen auf die Repos
# (die Repos haben die .toc an der Wurzel, Tests und Skripte erwarten aber Ordner "GuildHorizon/" usw.).
# Gibt den Pfad aus. Skripte werden aus diesem Ordner gestartet, z. B.:
#   cd "$(./stage.sh)" && python3 ../wow-guildhorizon-tools/addon/tools/make_bg.py
set -eu
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(dirname "$HERE")"
S="$ROOT/_stage"
mkdir -p "$S"
ln -sfn "$ROOT/wow-guildhorizon-addon" "$S/GuildHorizon"
ln -sfn "$ROOT/wow-guildhorizon-raidcoverage" "$S/GuildHorizon_RaidCoverage"
ln -sfn "$ROOT/wow-guildhorizon-raidguide" "$S/GuildHorizon_RaidGuide"
echo "$S"
