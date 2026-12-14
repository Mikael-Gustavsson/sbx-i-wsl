#!/usr/bin/env bash
# Sätter sandlådans nätverkspolicy till exakt målen i en listfil:
# återställer till deny-all och öppnar sedan varje mål i listan.
#
# Användning:  ./tillat-natverk.sh [listfil]   (standard: natverk-tillatna.txt bredvid skriptet)
set -euo pipefail

# Kommandot som tillåter ETT mål (målet läggs till sist). Syntaxen är inte
# verifierad – fyll i efter `sbx policy --help` vid första provkörningen och
# committa ändringen, så att nästa person slipper.
TILLAT_KOMMANDO=""

lista="${1:-$(dirname "$0")/natverk-tillatna.txt}"

if [ -z "$TILLAT_KOMMANDO" ]; then
  echo "TILLAT_KOMMANDO är inte ifyllt i $0 – se 'sbx policy --help'." >&2
  exit 1
fi
[ -r "$lista" ] || { echo "Hittar inte listfilen: $lista" >&2; exit 1; }

mal=()
while IFS= read -r rad || [ -n "$rad" ]; do
  rad="${rad%%#*}"
  rad="$(printf '%s' "$rad" | tr -d '[:space:]')"
  [ -n "$rad" ] && mal+=("$rad")
done < "$lista"

echo "Återställer till deny-all"
sbx policy init deny-all

for m in "${mal[@]}"; do
  echo "Tillåter: $m"
  # shellcheck disable=SC2086  # kommandot ska delas upp i ord
  $TILLAT_KOMMANDO "$m"
done

echo
echo "${#mal[@]} mål öppnade från $lista."
