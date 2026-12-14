# AGENTS.md – sbx i WSL2

Du hjälper en användare att sätta upp **Docker Sandboxes (sbx) inuti WSL2**
enligt [README.md](README.md). Målbilden finns i [arkitektur.svg](arkitektur.svg).
Läs båda innan du gör något. README är instruktionen för människan; den här
filen säger hur du som agent utför den.

## Målbild i en mening

Koden ligger i WSL:s ext4 (`~/src/<projekt>`), sbx är installerat i WSL (inte
på Windows), sandlådan startas därifrån och dess nätverk är stängt
(`deny-all`) med explicita öppningar.

Klart är det när alla kontroller i [Verifiering](#verifiering) passerar.

## Förutsättningar och ramar

Gäller för upplägget, behöver inte utredas igen:

- Denna setup får användas av projekt med IK2-klassning eller lägre, där riskklassningen
  medger att en AI-agent kopplas till koden. Fråga användaren om projektets
  klassning innan du börjar; saknas den eller är den högre än IK2: stanna.
- Varje utvecklare loggar in med sitt eget Docker-konto. Hur licensen hanteras
  avgör organisationen; skapa inga särskilda konton.
- Vilka nätverksmål som öppnas bestämmer varje projekt, via sin egen
  `natverk-tillatna.txt`.
- Agenten i sandlådan är Claude CLI; varje utvecklare loggar in själv.

Upplägget är inte provkört i alla miljöer. Testa datorns förutsättningar
(WSL2, nästlad virtualisering, `sudo`) och besvara de öppna frågor som är
markerade "Första provkörningen" i README.md.

Bakgrund: sbx på Windows har i praktiken gett ca 40× resp. 400–700×
långsammare kompilering (se README); därför körs sbx i WSL.

## Var du kör

- Kör du på Windows (t.ex. Claude Code i PowerShell): kör Linux-kommandon via
  `wsl -d <distro> -- bash -lc '<kommando>'`. Ta reda på distronamnet med
  `wsl -l -v` först; anta inte `Ubuntu-24.04`.
- Kör du redan i WSL: kör kommandona direkt.
- Kör du **inuti en sandlåda**: stanna. Du ska inte installera, konfigurera
  eller ändra policy för den sandlåda du själv är instängd i. Säg det till
  användaren.

## Arbetsfördelning

Du gör själv: kontroller, läsning, nedladdning av skript, icke-privilegierade
kommandon och verifiering.

Användaren gör själv (be dem köra kommandot med `!`-prefix eller i egen
terminal, och vänta på resultatet):

| Steg | Varför |
|---|---|
| allt med `sudo` | kräver användarens lösenord – be aldrig om det, lagra det aldrig |
| `sbx login` | interaktiv inloggning med användarens eget Docker-konto |
| inloggning i Claude CLI | användarens eget konto, inuti sandlådan |
| `wsl --shutdown` / `wsl --terminate` | stänger användarens WSL-sessioner, även andra än din |
| ändring i `%UserProfile%\.wslconfig` | påverkar alla WSL-distributioner; visa diffen och fråga först |

## Ordning

Följ README:s steg 1–10 i ordning. Gå inte vidare förrän stegets kontroll
passerat. Hoppa över steg som redan är klara (kontrollera, gissa inte).

Särskilt:

- **Steg 2:** avgör KVM med `test -e /dev/kvm`, inte bara `lsmod | grep kvm`
  (KVM kan vara inbyggt i kärnan och syns då inte i `lsmod`).
- **Steg 3:** nytt gruppmedlemskap syns först i en ny session. `source` hjälper
  inte. Kontrollera med `id -nG` i en *ny* `wsl`-anrop efter omstart.
- **Steg 4:** ladda ner `get-docker.sh` till fil, visa användaren vad
  `REPO_ONLY=1` gör i skriptet, kör först efter godkännande. Kör aldrig
  `curl … | sudo sh` direkt.
- **Steg 7:** kommandona kommer från teamets uppsättning och är inte
  verifierade mot dokumentationen. Kör `sbx --help`, `sbx settings --help`
  och `sbx policy --help` först. Skiljer sig namn eller syntax: säg det,
  föreslå rätt kommando och uppdatera README efter godkännande.
- **Steg 8:** nätverksmålen styrs av projektets `natverk-tillatna.txt` och
  tillämpas med `tillat-natverk.sh`. Öppna aldrig mål direkt med `sbx policy`
  vid sidan av listan. Fråga användaren vilka mål projektet behöver, föreslå
  ändringen i listfilen (med kommentar om varför) och kör skriptet först efter
  godkännande. Är `TILLAT_KOMMANDO` tomt: ta reda på syntaxen med
  `sbx policy --help`, fyll i det med användarens godkännande.
- **Steg 9:** agenten i sandlådan är Claude CLI (`sbx run claude`). Användaren
  loggar in själv; inloggningslänken kopieras manuellt eftersom webbläsaren är
  avstängd. Be aldrig om användarens Claude-inloggning eller API-nyckel.

## Regler

- Byt aldrig från `deny-all` till en bredare grundnivå (låg/medel) utan
  uttryckligt beslut från användaren.
- Slå aldrig på SSH-agentvidarebefordran, webbläsare eller telemetri igen.
- Lägg inga hemligheter i arbetsytan och kopiera inga in i sandlådan
  (`.env` med nycklar, certifikat, tokens, `~/.ssh`, `~/.docker/config.json`).
- Klona aldrig under `/mnt/c/...`. Ligger ett befintligt projekt där: föreslå
  att klona om till `~/src`, flytta inte filer utan godkännande.
- Installera inte sbx på Windows (winget) – det är det upplägg vi undviker.
- Ett eventuellt teamkit (färdigpaketerad sandlåda) hämtas bara med
  användarens egen behörighet. Använd inga test- eller andras konton för att
  komma åt det; saknas behörighet, hänvisa till teamkitets ansvarige.

## Verifiering

Alla ska passera (kör i WSL):

```bash
lsb_release -rs                         # 24.04 eller högre
test -e /dev/kvm && echo kvm-ok
id -nG | grep -qw kvm && echo grupp-ok
which sbx                               # Linux-sökväg, inte /mnt/c/...
sbx --version
sbx settings list 2>/dev/null || sbx settings --help   # visa inställningarna för användaren
pwd                                     # projektet under /home/..., inte /mnt/...
```

Kontrollera sedan med användaren:

1. att `ssh.agentForwardingEnabled` och `browser.enabled` är `false` och
   `telemetry.disabled` är `true`,
2. att policyn är `deny-all` med bara de godkända öppningarna,
3. att ett bygge i sandlådan tar ungefär lika lång tid som i WSL direkt
   (README steg 10). Är det tiotals gånger långsammare är något fel i
   placeringen – felsök enligt README:s tabell innan du säger att det är klart.

Det här är första provkörningarna. Notera och rapportera särskilt det
README markerar med "Första provkörningen": rätt syntax för de overifierade
sbx-kommandona, om Docker-kontot måste vara med i organisationens Docker-organisation, om
nätverkspolicyn gäller per sandlåda eller globalt, och vilka mål Claude CLI
faktiskt behöver. Föreslå rättelser i README, listmallen och skriptet.

Rapportera till sist: vad som gjordes, vad användaren själv körde, vilka
nätverksmål som öppnats, och eventuella avvikelser från README.

## Underhåll

README.md, arkitektur.svg, natverk-tillatna.txt, tillat-natverk.sh och den
här filen beskriver samma upplägg. Ändras
ett steg, ett kommando eller målbilden: uppdatera alla tre i samma ändring.
