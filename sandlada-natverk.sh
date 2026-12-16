#!/usr/bin/env bash
# Sandlådans nätverk för det här projektet – allt som inte öppnas här blockeras.
#
# Kopiera filen till projektet, ta bort # framför det projektet behöver,
# committa och kör:  ./sandlada-natverk.sh
# Kör om efter varje ändring: att ta bort en rad stänger målet.
#
# Obs:
# - Gäller ALLA sandlådor på datorn, inte bara projektets.
# - Återställningen stoppar körande sandlådor. Avsluta agenten först.
# - Claude CLI:s egna mål öppnar sbx själv vid `sbx run claude`; de ska inte stå här.
# - Hur öppet det ska vara bestämmer projektet. Se README "Låta agenten läsa på webben".
# - Se vad som blockerats: sbx policy log
set -euo pipefail

sbx policy reset --force           # börja om från noll
sbx policy init deny-all           # blockera allt som inte öppnas nedan

# --- Exempel -------------------------------------------------------------

# Paketregister – beroenden vid bygge
# sbx policy allow network repo.maven.apache.org            # Maven Central (med --method krävs proxy i settings.xml, se README "Felsökning")
# sbx policy allow network registry.npmjs.org               # npm
# sbx policy allow network pypi.org,files.pythonhosted.org  # PyPI: index och paketfiler

# Webbsidor agenten ska kunna läsa (WebFetch). Webbsökning fungerar utan detta.
# Med --method GET,HEAD kan agenten läsa sidorna men inte skicka data dit med
# t.ex. POST. Data kan ändå följa med i adressen, så det gör mest nytta med en
# smal värd. Med "**.se" --method GET,HEAD går data att skicka till vilken
# .se-domän som helst, och interna webbtjänster under er domän blir nåbara.
# sbx policy allow network docs.python.org --method GET,HEAD         # språkets dokumentation
# sbx policy allow network learn.microsoft.com --method GET,HEAD --path '/en-us/windows/wsl/**'   # bara en del av webbplatsen

# Hela webben – som vanligt agentiskt arbete utanför en sandlåda.
# Läs README "Innan ni öppnar hela webben" först.
# sbx policy allow network "**"
# sbx policy deny network "**.intern.exempel.se"            # men inte det interna nätet

# Intern resurs på egen port
# sbx policy allow network artefakter.exempel.se:8443       # interna byggartefakter
