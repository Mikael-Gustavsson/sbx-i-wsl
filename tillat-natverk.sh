#!/usr/bin/env bash
# Sätter sandlådans nätverkspolicy till exakt målen i en listfil:
# återställer till deny-all och öppnar sedan varje mål i listan.
#
# Policyn gäller alla sandlådor på datorn; senast körda lista gäller.
# Återställningen startar om daemonen och STOPPAR körande sandlådor.
# Agentens egna mål (t.ex. Claude CLI:s) öppnas av sbx själv vid `sbx run`
# och behöver inte stå i listan. En tom lista är alltså giltig.
#
# Användning:  ./tillat-natverk.sh [listfil]   (standard: natverk-tillatna.txt bredvid skriptet)
set -euo pipefail

# Kommandot som tillåter ETT mål (målet läggs till sist). Verifierat mot
# `sbx policy --help` i sbx 0.56.0.
TILLAT_KOMMANDO="sbx policy allow network"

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

# `policy init` går bara att köra en gång, så återställ först. Obs: reset
# startar om daemonen och stoppar alla körande sandlådor.
echo "Återställer till deny-all (stoppar körande sandlådor)"
sbx --no-input policy reset --force
sbx --no-input policy init deny-all

for m in "${mal[@]}"; do
  echo "Tillåter: $m"
  # shellcheck disable=SC2086  # kommandot ska delas upp i ord
  $TILLAT_KOMMANDO "$m"
done

echo
echo "${#mal[@]} mål öppnade från $lista."
