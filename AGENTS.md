# AGENTS.md – sbx i WSL2

Du hjälper en användare att sätta upp **Docker Sandboxes (sbx) inuti WSL2**
enligt [README.md](README.md). Målbilden finns i [arkitektur.svg](arkitektur.svg).
Läs båda innan du gör något. README är instruktionen för människan; den här
filen säger hur du som agent utför den.

## Målbild i en mening

Koden ligger i WSL:s ext4 (`~/src/<projekt>`), sbx är installerat i WSL (inte
på Windows), sandlådan startas därifrån och dess nätverk är stängt
(`deny-all`) med explicita öppningar.

Nivån är vald för att skydda mot misstag av en välvillig agent, inte mot en
som aktivt försöker ta sig ut. Mer skydd är projektets val (README "Ytterligare
skydd"), eftersom det kostar användarvänlighet.

Klart är det när alla kontroller i [Verifiering](#verifiering) passerar.

## Förutsättningar och ramar

Gäller för upplägget, behöver inte utredas igen:

- Denna setup får användas av projekt med IK2-klassning eller lägre, där riskklassningen
  medger att en AI-agent kopplas till koden. Fråga användaren om projektets
  klassning innan du börjar; saknas den eller är den högre än IK2: stanna.
- Varje utvecklare loggar in med sitt eget Docker-konto. Hur licensen hanteras
  avgör organisationen; skapa inga särskilda konton.
- Vilka nätverksmål som öppnas bestämmer varje projekt, via sitt eget
  `sandlada-natverk.sh` (vanliga sbx-kommandon, mall i repot).
- Agenten i sandlådan är Claude CLI om användaren inte väljer en annan
  (`sbx run --help` listar dem). Varje utvecklare loggar in själv. Upprepa
  inte README:s förbehåll om andra agenter; det står på ett ställe.

Upplägget är inte provkört i alla miljöer. Testa datorns förutsättningar
(WSL2, nästlad virtualisering, `sudo`) innan du börjar.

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

Följ README:s steg 1–4 i ordning. Steg 1 är ett flöde i tre block; kör det
rad för rad och gå inte vidare förrän radens kontroll passerat. Hoppa över steg som redan är klara (kontrollera, gissa inte).

Särskilt:

- **Steg 1, WSL:** standarddistributionen kan vara `docker-desktop`. Använd alltid
  `wsl -d <distro>`.
- **Steg 1, KVM:** avgör KVM med `test -e /dev/kvm`, inte bara `lsmod | grep kvm`
  (KVM kan vara inbyggt i kärnan och syns då inte i `lsmod`).
- **Steg 1, gruppen kvm:** nytt gruppmedlemskap syns först i en ny session. `source` hjälper
  inte. Kontrollera med `id -nG` i en *ny* `wsl`-anrop efter omstart.
- **Steg 1, get-docker.sh:** ladda ner `get-docker.sh` till fil, visa användaren vad
  `REPO_ONLY=1` gör i skriptet, kör först efter godkännande. Kör aldrig
  `curl … | sudo sh` direkt.
- **Steg 1, härdning:** kommandona är provade med sbx 0.56.0. Har användaren en annan
  version: kör `sbx --help`, `sbx settings --help` och `sbx policy --help`
  först. Skiljer sig namn eller syntax: säg det, föreslå rätt kommando och
  uppdatera README efter godkännande. `sbx policy init` går bara en gång;
  `sbx policy reset --force` stoppar körande sandlådor, så kör den inte medan
  användaren arbetar i en sandlåda utan att fråga.
- **Steg 2:** nätverksmålen står i projektets `sandlada-natverk.sh`, kopierat
  från mallen i repot. Öppna aldrig mål med `sbx policy allow` vid sidan av
  skriptet. Fråga användaren vilka mål projektet behöver, föreslå raderna i
  skriptet (med kommentar om varför) och kör det först efter godkännande. Hur
  öppet det ska vara, upp till hela webben (`**`), bestämmer projektet; beskriv
  vad valet innebär (README "Låta agenten läsa på webben"), men styr inte. Policyn är global (alla
  sandlådor), och skriptet stoppar körande sandlådor; säg det innan du kör.
  Claude CLI:s mål öppnas av sbx själv (kit-policy per sandlåda) och ska inte
  stå i skriptet. Felsök med `sbx policy log`, gissa inte mål.
- **Webbåtkomst** (README "Låta agenten läsa på webben"): blockerade
  webbplatser blir väntande förfrågningar i `sbx policy approval ls`. Svara
  aldrig själv på dem med `allow`; det är användarens beslut. Visa loggen
  (`sbx policy log`) och föreslå en rad i `sandlada-natverk.sh` om webbplatsen behövs
  återkommande. Öppna inte bredare än användaren bett om; vill projektet ha
  `**` eller breda wildcards är det deras beslut.
- **Begränsa agenten** (README "Begränsa agenten ytterligare"): verktyg som
  webbsökning stängs av med deny-regler i projektets `.claude/settings.json`,
  inte med nätverkspolicyn. Föreslå regler efter vad användaren ber om och
  committa först efter godkännande. Ändra eller ta aldrig bort befintliga
  deny-regler på eget initiativ. Var tydlig med att filen inte är en
  säkerhetsgräns. Inte heller ett teamkit låser helt (agenten kan bli root i
  sandlådan via Docker); säg det om användaren frågar efter ett lås.
- **Ytterligare skydd** (README "Ytterligare skydd – projektet väljer"): utgå
  från delad arbetsyta. Berätta att tilläggen finns och vad de kostar när
  användaren beskriver ett behov i tabellen, men inför dem inte på eget
  initiativ. Arbetssättet bestäms när sandlådan skapas, så fråga före
  `sbx run` om behovet är känt. Finns något känsligt i git-historiken: säg att
  varken klonläge eller `.git:ro` döljer den, och att hemligheten bör bytas ut.
- **Uppdatera sbx** (README "Uppdatera sbx"): se till att arbetet är committat
  och pushat, och erbjud att spara agentens minne med `sbx cp`, innan
  användaren uppdaterar. Startar inte sandlådan efteråt: följ README:s ordning
  och ta bort sandlådan först när användaren godkänt det. Lägg aldrig sparade
  sessioner i projektet.
- **Avsluta och ta bort** (README "Avsluta och ta bort"): kontrollera först
  med `git status -sb` att inget ocommittat eller opushat finns, och visa
  resultatet. I klonläge: hämta agentens commits med `git fetch sandbox-<namn>`
  medan sandlådan är igång. Sandlådan måste stoppas med `sbx stop` före
  `sbx rm`; använd inte `--force` för att komma runt det. Kör `sbx rm`,
  `sbx reset`, `sbx secret rm` och `rm -rf` på arbetsytan först efter uttryckligt godkännande; allt med `sudo` gör
  användaren själv. Påminn om att globala nätverksregler och agentens
  inloggning finns kvar efter `sbx rm`.
- **IDE:** rekommendera IDE:ns WSL-läge (VS Code WSL-tillägget, JetBrains
  Remote Development). Sökvägen `\\wsl.localhost\...` är bara för att bläddra;
  kör aldrig git eller byggen från Windows mot den.
- **Steg 3:** leta efter hemligheter i arbetsytan före `sbx run` (`.env`,
  nycklar, certifikat, även ignorerade filer: `git status --ignored`). Visa
  filnamnen, inte innehållet, och låt användaren flytta dem.
  Agenten i sandlådan är Claude CLI (`sbx run claude`). Användaren
  loggar in själv; inloggningslänken kopieras manuellt eftersom webbläsaren är
  avstängd. Be aldrig om användarens Claude-inloggning eller API-nyckel.
  Använder användaren FIDO-ssh-nyckel (`*_sk`): klona med
  `git -c core.sshCommand=ssh.exe` (användaren kör själv, nyckeln kräver
  beröring).

## Regler

- Byt aldrig från `deny-all` till en bredare grundnivå (låg/medel) eller
  öppna bredare än beslutat utan uttryckligt beslut från användaren. Beslutet
  är projektets; ditt ansvar är att det fattas medvetet.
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
sbx settings ls                         # visa inställningarna för användaren
sbx policy ls                           # default-deny-all, local-policy, ev. kit-policy per sandlåda
pwd                                     # projektet under /home/..., inte /mnt/...
```

Kontrollera sedan med användaren:

1. att `ssh.agentForwardingEnabled` och `browser.enabled` är `false` och
   `telemetry.disabled` är `true`,
2. att policyn är `deny-all` med bara de godkända öppningarna plus agentens
   kit-policy (visa dess mål med `sbx policy inspect <id>`),
3. att `sbx inspect <namn>` visar *Auth mode* `oauth · anthropic` när
   användaren loggat in med sitt Claude-konto,
4. att ett bygge i sandlådan tar ungefär lika lång tid som i WSL direkt
   (README steg 4). Är det tiotals gånger långsammare är något fel i
   placeringen – felsök enligt README:s tabell innan du säger att det är klart.

Upplägget är provkört en gång (sbx 0.56.0, Ubuntu 24.04). Skiljer sig något i
användarens miljö (kommandon, mål i kit-policyn, prestanda): notera det och
föreslå rättelser i README, listmallen och skriptet.

Rapportera till sist: vad som gjordes, vad användaren själv körde, vilka
nätverksmål som öppnats, och eventuella avvikelser från README.

## Underhåll

README.md, arkitektur.svg, sandlada-natverk.sh och den här filen beskriver
samma upplägg. Ändras
ett steg, ett kommando eller målbilden: uppdatera alla berörda filer i samma ändring.
