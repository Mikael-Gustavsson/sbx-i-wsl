# Kom igång: Docker Sandboxes (sbx) i WSL2

Instruktion för att köra en AI-kodagent i en Docker Sandbox (micro-VM) **inuti
WSL2**, med koden i WSL:s Linux-filsystem. Agenten arbetar fritt i
projektkatalogen, medan resten av datorn är avskild och nätverket är så öppet
som projektet väljer.

Det här är en **grundnivå som skyddar mot misstag**, inte mot en agent som
aktivt försöker ta sig ut. Projekt som behöver mer kan lägga till
[ytterligare skydd](#ytterligare-skydd--projektet-väljer), på bekostnad av
användarvänlighet.

[![Målbild: editorn i Windows, koden och sbx i WSL2, agenten i en micro-VM med
delad arbetsyta och styrt nätverk](arkitektur.svg)](arkitektur.svg)

*Klicka på bilden för full storlek.*

**Om agenten:** sbx kan köra flera agenter, till exempel `claude`, `codex`,
`copilot`, `cursor` och `opencode`. Se
`sbx run --help` för hela listan. Den här instruktionen använder genomgående
**Claude CLI** (`sbx run claude`) som exempel. Väljer du en annan agent är
WSL-, sbx- och nätverksdelen densamma. Det som skiljer är inloggningen, vilka
nätverksmål agentens kit öppnar (`sbx policy ls`) och hur agenten själv
begränsas (avsnittet [Begränsa agenten
ytterligare](#begränsa-agenten-ytterligare) gäller Claude).

## Varför just det här upplägget

Sandlådan är en egen liten virtuell maskin. Arbetsytan (projektmappen) delas in
i den. Hur snabbt det går beror helt på *var* koden ligger och *var* sbx körs:

| Upplägg | Uppmätt (erfarenhetsvärden) | Varför |
|---|---|---|
| sbx på Windows, kod på `C:\` / Dev Drive | ca 40× långsammare kompilering | en övergång Windows → Linux-VM |
| sbx på Windows, kod i WSL | 400–700× långsammare | två övergångar: WSL → Windows → micro-VM |
| **sbx i WSL2, kod i WSL (ext4)** | **målbilden** | delning Linux → Linux, Windows inte inblandat |

Läsning, inventering och frågor mot kodbasen fungerar i alla tre. Det är
kompilering och andra filintensiva steg som skiljer.

> Siffrorna är erfarenhetsvärden, inte en formell benchmark. Mät gärna själv i ditt projekt
> (se [steg 4](#4-verifiera-att-det-går-snabbt)).

## Förutsättningar

- Windows 11 med WSL2.
- Ubuntu **24.04 eller senare** i WSL.
- Ett **Docker-konto** (krävs för `sbx login`). Kontrollera hur licensen
  hanteras i din organisation.
- Ett konto för agenten, för Claude CLI ett **Claude-konto** eller en API-nyckel.
- Nästlad virtualisering i WSL (normalt påslaget på Windows 11, se steg 1).
- Denna setup får användas av projekt med **IK2-klassning eller lägre**, där riskklassningen
  **medger** att en AI-agent kopplas till koden. Saknas klassningen, eller är
  projektet klassat högre än IK2: stanna här.

## 1. Sätt upp sbx i WSL

I PowerShell – hitta din Ubuntu och öppna den:

```powershell
wsl -l -v                  # distributionen ska ha VERSION 2; notera namnet, t.ex. Ubuntu-24.04
wsl -d <distro>            # öppna just den (med Docker Desktop kan docker-desktop vara standard)
```

I Ubuntu – kontrollera, installera och logga ut:

```bash
lsb_release -rs                                        # ska vara 24.04 eller senare
test -e /dev/kvm && echo kvm-ok                        # KVM måste finnas, annars se nedan
sudo usermod -aG kvm "$USER"                           # ditt konto får starta sandlådor (micro-VM)
curl -fsSL https://get.docker.com -o get-docker.sh     # Dockers installationsskript – läs det innan du kör det
sudo REPO_ONLY=1 sh get-docker.sh                      # lägger bara till Dockers apt-källa, installerar inget annat
sudo apt update && sudo apt install -y docker-sbx      # installerar sbx
exit                                                   # gruppen kvm gäller först i en ny session
```

Öppna Ubuntu igen (`wsl -d <distro>`) – logga in och härda:

```bash
id -nG | grep -qw kvm && echo grupp-ok                 # syns inte grupp-ok: kör wsl --terminate <distro> i PowerShell och öppna igen
sbx login                                              # ditt eget Docker-konto; första gången godkänner du Dockers villkor
sbx policy init deny-all                               # inget nätverk utöver agentens eget; projektet öppnar mer i steg 2
sbx settings set ssh.agentForwardingEnabled false      # dina SSH-nycklar når inte sandlådan
sbx settings set browser.enabled false                 # sandlådan kan inte öppna din webbläsare
sbx settings set telemetry.disabled true               # ingen telemetri till Docker
sbx daemon restart                                     # inställningarna gäller efter omstart
sbx settings ls                                        # kontrollera inställningarna
```

Bra att veta:

- **`/dev/kvm` saknas:** lägg till `nestedVirtualization=true` under `[wsl2]` i
  `%UserProfile%\.wslconfig` på Windows och kör `wsl --shutdown` (stänger
  **alla** WSL-distributioner).
- **Licens:** inloggningen frågar inte efter organisation. Hur licensen
  hanteras avgör din organisation.
- **Nätverksnivå:** det finns färdiga nivåer (`sbx policy init --help`). Här
  börjar vi från `deny-all`, så att det som öppnas står i projektets skript.
  `policy init` går bara en gång; för att börja om: `sbx policy reset --force`
  (stoppar körande sandlådor).
- **Arbetsytan:** den inbyggda `local-policy` låter sandlådan läsa och skriva i
  projektkatalogen. Den går inte att ändra med CLI:t.
- Kommandona är provade med sbx 0.56.0. Stäm av mot `sbx --help` och
  [dokumentationen](https://docs.docker.com/ai/sandboxes/) om din version skiljer sig.

## 2. Öppna de nätverksmål projektet behöver

Med `deny-all` når sandlådan ingenting utöver det agenten själv behöver (se
nedan). Vad projektet behöver utöver det skriver ni som vanliga sbx-kommandon
i ett skript i projektet:

1. Kopiera [sandlada-natverk.sh](sandlada-natverk.sh) till ditt projekt.
2. Ta bort `#` framför de exempel projektet behöver, ändra dem och skriv
   varför efter varje rad. Behöver projektet inget utöver agenten räcker de
   två första kommandona.
3. Kör `./sandlada-natverk.sh` och committa filen.

Skriptet är bara sbx-kommandon, så det går lika bra att köra ett enstaka
kommando direkt i terminalen för att prova. Det som ska gälla för projektet
skrivs in i skriptet.

```bash
sbx policy reset --force           # börja om från noll
sbx policy init deny-all           # blockera allt som inte öppnas nedan

sbx policy allow network repo.maven.apache.org                 # Maven Central – beroenden vid bygge
sbx policy allow network docs.python.org --method GET,HEAD     # dokumentation – bara läsa, inte skicka
sbx policy allow network artefakter.exempel.se:8443            # interna byggartefakter
```

Skriptet börjar med en återställning. Därför är det hela sanningen om
projektets nätverk: ta bort en rad och kör igen, så är målet stängt.

Ett mål kan vara en domän (`registry.npmjs.org`), flera med komma
(`pypi.org,files.pythonhosted.org`), underdomäner (`*.exempel.se`), ha en port
(`exempel.se:8443`) eller vara en IP-adress eller ett CIDR-block. Med
`--method` och `--path` kan du begränsa till vissa HTTP-anrop. Se
`sbx policy allow network --help`. Vill projektet ha öppet mot hela webben:
`sbx policy allow network "**"`. Se
[Låta agenten läsa på webben](#låta-agenten-läsa-på-webben) för vad valen
innebär.

**Bra att veta:**

- **Agentens egna mål öppnas automatiskt.** `sbx run claude` lägger till en
  egen policy för just den sandlådan med det Claude CLI behöver: Anthropics
  API, inloggning, nedladdningar och två paketkällor för agentens image. Den
  policyn kan inte ändras med CLI:t och skapas om när sandlådan skapas. Du
  behöver alltså inte lista Claudes mål. Se dem med `sbx policy ls` och
  `sbx policy inspect <id>`. Enskilda mål kan stängas med en `deny`-regel, se
  [ytterligare skydd](#ytterligare-skydd--projektet-väljer).
- **Policyn gäller alla sandlådor på datorn**, inte bara projektets.
  Eftersom skriptet börjar med en återställning är det det senast körda
  skriptet som gäller. Arbetar du i flera projekt: kör skriptet för det projekt
  du ska arbeta i. Behöver projekten olika nätverk samtidigt: lägg reglerna i
  ett [teamkit](#teamkit), eller ge en befintlig sandlåda en egen regel med
  `sbx policy allow network --sandbox <namn> <mål>`. Den försvinner när
  skriptet körs eller sandlådan tas bort.
- **Skriptet stoppar körande sandlådor** (återställningen startar om daemonen).
  Spara och avsluta agenten först.
- **Saknas något?** `sbx policy log` visar vad som tillåtits och blockerats,
  per sandlåda.

## 3. Lägg koden i WSL och starta sandlådan

> [!WARNING]
> **Lägg inga hemligheter i arbetsytan** – inga `.env`-filer med nycklar,
> certifikat eller lösenord. Allt i projektkatalogen kan agenten läsa och, via
> öppna nätverksmål, skicka vidare. Det gäller även filer som git ignorerar.
> Kontrollera innan du startar sandlådan.

```bash
mkdir -p ~/src && cd ~/src
git clone <repo-url>
cd <projekt>
sbx run claude           # arbetsytan blir aktuell katalog; se sbx run --help
```

Första gången loggar du in i Claude CLI inuti sandlådan. Eftersom sandlådan
inte får öppna din webbläsare skriver CLI:t ut en inloggningslänk: kopiera den
till webbläsaren i Windows och klistra tillbaka koden. Inloggningen sparas av
sbx i WSL, inte i sandlådan eller arbetsytan, och delas av alla dina sandlådor
(`sbx secret ls`). Kontrollera med `sbx inspect <namn>`: *Auth mode* ska visa
`oauth · anthropic`. Fungerar inte inloggningen: titta i `sbx policy log` efter
blockerade mål (steg 2).

- Klona **i WSL** (`~/src`), aldrig under `/mnt/c/...`.
- Öppna projektet i din editor eller IDE enligt [Editor och IDE](#editor-och-ide).
- Git-inloggning och push sker från WSL, utanför sandlådan.
- **Committa och pusha ofta.** Arbetsytan är delad, så det är det enklaste
  skyddet mot att agenten råkar radera eller skriva över något.
- Sandlådan får som standard alla processorkärnor och halva minnet i WSL.
  Behövs något annat anger du det när sandlådan skapas, t.ex.
  `sbx run claude --cpus 4 --memory 8g`.

Använder du en FIDO-säkerhetsnyckel för ssh (nyckelfil som slutar på `_sk`)
når WSL inte nyckeln. Låt git i WSL använda Windows ssh-klient, så gäller även
din Windows-`~/.ssh/config`:

```bash
git -c core.sshCommand=ssh.exe clone <repo-url>
git -C <projekt> config core.sshCommand ssh.exe   # för fetch och push framöver
```

## 4. Verifiera att det går snabbt

Kör samma bygge i WSL direkt och i sandlådan och jämför tiden, t.ex.:

```bash
time mvn -q -o package      # eller motsvarande för ert byggverktyg
```

Skillnaden mellan WSL och sandlådan ska vara liten. Steg med många små filer kan
ta några gånger längre tid i den delade arbetsytan. Är sandlådan tiotals gånger
långsammare: kontrollera att projektet verkligen ligger i `~/...` och att du
kör `sbx` i WSL, inte på Windows (`which sbx` ska ge en Linux-sökväg).

## Editor och IDE

Koden ligger i WSL, men editorn kan du köra på två sätt. Ändringar syns direkt
åt båda hållen mellan WSL och en körande sandlåda, eftersom sandlådan arbetar
i samma katalog. (Undantag: [klonläge](#klonläge), där du hämtar ändringarna med
git.)

**Rekommenderat: IDE:ns serverdel körs i WSL.** Fönstret ligger i Windows,
men indexering, sökning, terminal, git och bygge körs i Linux, nära filerna.
Det går lika fort som sandlådan.

| Editor | Så gör du |
|---|---|
| VS Code | Installera tillägget *WSL*. Kör `code .` i projektkatalogen i WSL, eller *WSL: Connect to WSL* → *Open Folder* → `~/src/<projekt>`. |
| JetBrains (IntelliJ m.fl.) | *Remote Development* → *WSL* på välkomstsidan, välj distributionen och `~/src/<projekt>`. |

Tillägg som behöver köras nära koden (språkstöd, linters) installeras i
WSL-delen. VS Code frågar själv efter det.

**Alternativ: öppna WSL-katalogen som en nätverksmapp.** Windows når
WSL-filsystemet via en sökväg som fungerar som en nätverksresurs:

```
\\wsl.localhost\<distro>\home\<användare>\src\<projekt>
```

Klistra in sökvägen i Utforskaren, eller ge den en enhetsbokstav:

```powershell
net use W: \\wsl.localhost\<distro>\home\<användare>\src
```

Det duger för att bläddra, öppna enstaka filer, jämföra eller använda ett
Windows-verktyg som saknar WSL-stöd. Det är däremot fel väg för det dagliga
arbetet:

- Varje filåtkomst går över gränsen Windows → Linux. Det gör IDE-indexering,
  sökning i hela projektet och byggen märkbart långsamma (samma effekt som i
  tabellen [ovan](#varför-just-det-här-upplägget), fast åt andra hållet).
- Kör **inte** git från Windows mot den sökvägen. Windows-git och WSL-git ser
  filrättigheter, radslut och ägare olika, och då blir det falska ändringar och
  varningar om *dubious ownership*. Kör git i WSL.
- Bygg och kör tester i WSL eller i sandlådan, inte via nätverkssökvägen.

## Låta agenten läsa på webben

Med `deny-all` kan agenten söka men inte läsa sidorna den hittar.

- **Webbsökning** (Claude CLI:s *WebSearch*) körs hos Anthropic via
  modell-API:t och fungerar utan extra öppningar.
- **Att hämta en sida** (*WebFetch*, `curl`) görs inifrån sandlådan och
  blockeras om inte webbplatsen är öppnad. Agenten rapporterar då att sidan inte
  gick att nå.

`sbx policy log` visar vad som blockerades. Varje blockerad webbplats blir
också en väntande förfrågan i `sbx policy approval ls`.

Hur öppet projektet vill ha det bestämmer projektet. Vägarna:

| Behov | Gör så här | Gäller |
|---|---|---|
| Vissa källor (t.ex. dokumentationen för ert ramverk) | Lägg till rader i projektets `sandlada-natverk.sh`, kör den och committa (exempel nedan) | alla sandlådor, tills raden tas bort |
| Enstaka uppslag | `sbx policy approval ls`, sedan `sbx policy approval respond <id> --option allow`, och be agenten försöka igen | bara den sandlådan, tills den tas bort eller policyn återställs |
| Hela webben | `sbx policy allow network "**"` i `sandlada-natverk.sh` | alla sandlådor, tills raden tas bort |

### Innan ni öppnar hela webben

Öppen webb är vanligt agentiskt arbete och ett giltigt val, men det bör vara
medvetet:

- **Innehåll på en webbplats kan påverka agenten** (*prompt injection*). En sida
  kan innehålla instruktioner som agenten följer.
- **Det agenten kan läsa kan skickas vidare**, alltså hela arbetsytan. Det är
  samma läge som när en agent körs direkt på datorn.
- **Interna webbtjänster som datorn når blir också nåbara**, till exempel under
  er egen domän.

Vill ni begränsa det: stäng den interna domänen med `deny`, eller öppna bara de
webbplatser ni behöver. Sandlådan skiljer fortfarande agenten från resten av
datorn (se [Vad sandlådan skyddar](#vad-sandlådan-skyddar--och-inte)).

### Exempel och regler

Exempel på rader i `sandlada-natverk.sh`:

```bash
# En dokumentationswebbplats, bara läsning
sbx policy allow network docs.python.org --method GET,HEAD

# Bara en del av en stor webbplats
sbx policy allow network learn.microsoft.com --method GET,HEAD --path '/en-us/windows/wsl/**'

# Flera webbplatser som hör ihop
sbx policy allow network "docs.python.org,peps.python.org" --method GET,HEAD

# Hela webben – som vanligt agentiskt arbete utanför en sandlåda
sbx policy allow network "**"

# Hela webben, men inte det interna nätet (deny går före allow)
sbx policy allow network "**"
sbx policy deny network "**.intern.exempel.se"
```

Så beter sig reglerna (provat med sbx 0.56.0):

| Regel | Tillåts | Blockeras |
|---|---|---|
| `exempel.se --method GET,HEAD` | GET och HEAD, även med data i adressen (`?d=…`) | POST, andra värdar |
| `--path '/en-us/windows/wsl/**'` | sidor under sökvägen | andra sökvägar på samma värd |
| `*.se` | `exempel.se` (en nivå) | `www.exempel.se` |
| `**.se` | alla nivåer under `.se` | – |
| `deny "**.exempel.se"` | – | `exempel.se` och alla underdomäner, även när `**` är tillåtet |

En webbplats som skickar vidare till en annan värd (redirect) behöver båda
värdarna. `docs.spring.io/` skickar till exempel vidare till `spring.io`.
Felsök med `sbx policy log`.

**Bra att veta när ni väljer:**

- Med `--method GET,HEAD` kan agenten hämta sidor men inte skicka data till
  webbplatsen med till exempel POST. Data kan ändå följa med i adressen, så
  begränsningen gör mest nytta tillsammans med en smal värd. Med en bred regel,
  som `"**.se" --method GET,HEAD`, går det att skicka data i adressen till vilken
  .se-domän som helst.
- Breda regler som `"**.se"` omfattar även interna webbtjänster under den
  domänen. Stäng dem med en `sbx policy deny network`-rad (se exemplet ovan).

Läs vad du godkänner: förfrågan skapas av att agenten försökte nå adressen, och
det kan den ha gjort efter en uppmaning på en webbsida. Ett godkännande via
`approval` blir en regel för just den sandlådan och syns inte i skriptet. Behövs webbplatsen igen, lägg in den i `sandlada-natverk.sh`
så att teamet ser den. Kör du skriptet återställs policyn, och då försvinner
sådana tillfälliga godkännanden. Agentens egna mål (kit-policyn) finns kvar.

## Begränsa agenten ytterligare

Nätverkspolicyn styr vart sandlådan når, inte vad agenten gör. Vissa saker går
inte att stoppa med den. Webbsökning körs till exempel hos Anthropic via samma
API som agenten själv behöver. Sådant begränsar du i Claude CLI:s
inställningar.

sbx startar Claude i läget `bypassPermissions`, så agenten frågar aldrig om
lov. Det som stoppar ett verktyg är *deny*-regler. De gäller även i det läget
(provat med Claude Code 2.1).

**För teamet: `.claude/settings.json` i projektet.** Committa filen, så gäller
den för alla som kör Claude i projektet, i sandlådan och utanför:

```json
{
  "permissions": {
    "deny": [
      "WebSearch",
      "WebFetch",
      "Bash(git push:*)",
      "Read(./**/*.env)"
    ]
  }
}
```

Exemplet stänger av webbsökning och sidhämtning, förbjuder `git push` och
läsning av `.env`-filer. Ta med det projektet vill ha. Se
[Claude Code: inställningar](https://code.claude.com/docs/en/settings) för fler
regeltyper.

Filen ligger i arbetsytan, som agenten kan skriva i. Den är alltså en
överenskommelse för teamet, ingen säkerhetsgräns. En ändring syns i
`git diff`.

**För en enstaka session** kan du ange samma sak som en flagga:

```bash
sbx run claude -- --disallowedTools WebSearch,WebFetch
```

**När det ska vara svårare att ändra** behöver inställningarna ligga utanför
arbetsytan. Det finns två vägar:

- Ett [teamkit](#teamkit) som lägger `/etc/claude-code/managed-settings.json`
  i sandlådan. Sådana inställningar går före alla andra. Agenten har som
  standard lösenordslös `sudo` och Docker i sandlådan, så kitet tar bort
  `sudo`. Via Docker kan agenten ändå bli root i sandlådan och ändra filen
  (provat). Det skyddar alltså mot misstag, inte mot en agent som försöker
  kringgå det. Resten av datorn är skyddad oavsett.
- Organisationens Claude-administration, som kan skicka ut inställningar
  centralt till alla konton.

## Vad sandlådan skyddar – och inte

Huvudsyftet är att skydda din dator från misstag som agenten gör, så att den kan
arbeta utan att be om lov. Utgångspunkten är en välvillig agent som ibland gör
fel, inte en som försöker ta sig ut.

- **Skyddar:** resten av ditt filsystem, SSH-nycklar, webbläsaren och dina
  inloggningar. Agenten kör i en egen virtuell maskin och ser bara arbetsytan.
- **Skyddar så mycket projektet väljer:** nätverket. `deny-all` med smala
  öppningar begränsar vart agenten kan skicka något, men är inget lås mot
  läckage: agentens egna mål är alltid öppna. Öppen webb fungerar som
  vanligt agentiskt arbete (steg 2, [webben](#låta-agenten-läsa-på-webben)).
- **Skyddar inte:** arbetsytan. Den delas läs/skriv – raderar agenten en fil är
  den borta även i WSL. Committa ofta.
- **Skyddar inte:** det du själv kör i WSL. Bygger du, kör du tester eller
  öppnar du projektet i IDE:n körs agentens kod utanför sandlådan. Granska
  ändringarna som vanligt, och tänk på att byggfiler (`pom.xml`,
  `package.json`), `.vscode/` och `.claude/settings.json` också är kod som körs.
  Git-hooks (`.git/hooks`) syns inte i `git diff`.
- **Skyddar inte:** hemligheter i arbetsytan. Agenten kan läsa dem, se varningen i
  [steg 3](#3-lägg-koden-i-wsl-och-starta-sandlådan).

## Ytterligare skydd – projektet väljer

Grundnivån i steg 1–4 räcker för vanligt arbete. Det här är tillägg för projekt
som behöver mer. Varje tillägg kostar något i användarvänlighet, så det är en
avvägning för projektet och dess ledning.

| Om ni … | Överväg | Kostar |
|---|---|---|
| vill skydda git-historiken mot misstag | [skrivskyddad `.git`](#skrivskyddad-git) | agenten kan inte committa |
| låter agenten arbeta länge själv, eller kör flera agenter parallellt | [klonläge](#klonläge) | ändringar syns inte direkt i IDE:n, de måste hämtas |
| har något känsligt i git-historiken | [grund klon](#känsligt-i-git-historiken), och byt ut hemligheten | äldre historik saknas lokalt |
| låter agenten läsa öppen webb eller okänd kod | klonläge och [smalare nätverk](#låta-agenten-läsa-på-webben) | fler steg, fler blockeringar |
| har högre krav på kontroll | [fler begränsningar](#fler-begränsningar) | löpande underhåll |

Även en välvillig agent kan luras av instruktioner på en webbsida eller i ett
beroende (*prompt injection*). Därför har öppen webb och okänd kod en egen rad.

Arbetssättet bestäms när sandlådan skapas. Vill du byta: ta bort sandlådan och
skapa en ny ([Avsluta och ta bort](#avsluta-och-ta-bort)).

### Skrivskyddad .git

```bash
sbx run claude . ./.git:ro
```

Arbetsytan är delad som vanligt, och agenten kan läsa status, diff och historik.
Du committar själv i WSL. Agenten kan inte heller lägga in git-hooks i
projektets `.git`.

### Klonläge

```bash
sbx run --clone claude
```

Agenten arbetar i en egen klon inuti sandlådan, och ditt repo är skrivskyddat för
den. Den kan committa fritt. Hämta och granska sedan i WSL, medan sandlådan är
igång:

```bash
git fetch sandbox-<namn>                   # namnet syns i sbx ls, t.ex. claude-<projekt>
git diff HEAD...sandbox-<namn>/<gren>      # granska
git merge sandbox-<namn>/<gren>            # ta in ändringarna
```

- Commits som inte hämtats eller pushats försvinner med `sbx rm`.
- Agenten kan fortfarande läsa hela ditt repo, även `.env` och andra filer
  som git ignorerar.
- Filintensiva steg går ungefär lika fort som i WSL.

### Känsligt i git-historiken

En hemlighet som tagits bort i en senare commit finns kvar i historiken.
Agenten kan läsa den i alla arbetssätt ovan. En grund klon innehåller bara den
senaste versionen:

```bash
git clone --depth 1 <repo-url>
```

- **Byt ut hemligheten.** Den finns kvar på git-servern och i andras kloner.
  Går den inte att byta, t.ex. personuppgifter, behöver historiken skrivas om
  på servern.
- Når agenten git-servern och har läsrätt, t.ex. till ett publikt repo, kan den
  hämta resten av historiken.
- Vill du ha hela historiken själv men dölja den för agenten: klona med
  `--separate-git-dir=<katalog utanför arbetsytan>` och starta med
  `sbx run claude . ./.git:ro`. Då fungerar inte git i sandlådan.
  `--separate-git-dir` utan `:ro` räcker inte, eftersom agenten då kan byta ut
  `.git`.

### Fler begränsningar

- **Stäng mål som agentens kit öppnar.** Används varken claude.ai-kopplingar
  eller fjärrstyrning kan de stängas i `sandlada-natverk.sh`:
  `sbx policy deny network mcp-proxy.anthropic.com` och
  `sbx policy deny network bridge.claudeusercontent.com`. Även
  `deb.debian.org` går att stänga, men då fungerar inte `apt` i sandlådan.
- **MCP:** med `sbx run claude --static-mcp none` kan agenten inte lägga till
  MCP-servrar själv. Använder ni MCP: ge servern så små rättigheter som möjligt.
- **Låst agentversion och signerade kit** ger spårbarhet, men någon måste
  uppdatera dem. Se `kit.requireSignature` och `kit.allowedSources` i
  `sbx settings ls`. De passar organisationer som styr centralt.

## Teamkit

Agenten (`claude`) är själv ett kit. Ett teamkit är ett *tillägg* (mixin)
ovanpå det, en YAML-fil som kan ligga var som helst – i en egen katalog, ett
git-repo eller ett register – och behöver inte finnas i projektets repo:

```bash
sbx run claude --kit ~/kits/teamkit      # Claude + teamets tillägg
```

Tillägget kan innehålla nätverksregler, filer, startkommandon och verktyg
(t.ex. JDK och Maven). Nätverksreglerna gäller **bara sandlådor skapade med
kitet**, till skillnad från `sandlada-natverk.sh` som gäller alla. Exempel:

```yaml
# syntax=docker/sandbox-kit:3
schemaVersion: "3"
kind: mixin
displayName: Teamkit
capabilities:
  - type: com.docker.sandbox/network-policy@1
    config:
      runtime:
        allow:
          - "*.python.org"             # Pythons webbplatser (en nivå: docs., peps. …)
        deny:
          - peps.python.org            # men inte PEP-arkivet (deny vinner)
  - type: com.docker.sandbox/lifecycle@1
    config:
      install:                         # körs en gång när sandlådan skapas
        - description: Lås Claude-inställningar
          user: "0"
          command: >-
            mkdir -p /etc/claude-code &&
            printf '%s\n' '{"permissions":{"deny":["WebSearch"]}}' > /etc/claude-code/managed-settings.json
        - description: Ta bort agentens lösenordslösa sudo
          user: "0"
          command: rm -f /etc/sudoers.d/agent
```

- Ett kit bestäms när sandlådan skapas. Ändras kitet: skapa en ny sandlåda
  (`sbx stop`, `sbx rm` och `sbx run` igen). Claude-inloggningen följer med.
- `sbx kit` är markerat som experimentellt och kan ändras.
- Formatet: [Docker Sandboxes – kits](https://docs.docker.com/ai/sandboxes/customize/)
  och [kit-specifikationen](https://github.com/docker/sandbox-kit-spec).

Fråga i ditt team om det redan finns ett teamkit, och vem som ger behörighet.

## Uppdatera sbx

sbx utvecklas snabbt och uppdateras ofta. Ibland går en befintlig sandlåda inte
att starta efter en uppdatering. Se därför sandlådan som en förbrukningsvara: det
som är viktigt ska finnas i git eller vara sparat utanför.

**Före uppdateringen:** committa och pusha. Använder du [klonläge](#klonläge),
hämta agentens commits. Spara agentens minne och samtalshistorik om de vore
jobbiga att förlora, medan sandlådan är igång:

```bash
mkdir -p ~/sbx-sparat/<namn>
sbx cp <namn>:/home/agent/.claude/projects ~/sbx-sparat/<namn>/
```

Filerna kan innehålla allt agenten har läst. Lägg dem inte i projektet.

**Uppdatera:**

```bash
sbx stop <namn>
sudo apt update && sudo apt install --only-upgrade docker-sbx
sbx --version
```

**Startar inte sandlådan efteråt**, prova i tur och ordning:

1. `sbx diagnose` och `sbx daemon restart`.
2. `sudo apt update && sudo apt upgrade` – uppdaterar resten av Ubuntu.
3. `wsl --shutdown` i PowerShell (stänger **alla** WSL-distributioner), öppna
   sedan Ubuntu igen.
4. Ta bort sandlådan och skapa en ny. Arbetsytan finns kvar. I klonläge
   försvinner commits som inte hämtats.

Återställ det du sparat i den nya sandlådan, startad i samma projektkatalog:

```bash
sbx cp ~/sbx-sparat/<namn>/projects <namn>:/home/agent/.claude/
```

## Avsluta och ta bort

Borttagning går inte att ångra. Välj nivå efter vad du avslutar. En sandlåda
måste vara stoppad innan den kan tas bort. Använder du [klonläge](#klonläge):
hämta agentens commits först, medan sandlådan är igång.

`sbx rm` tar bort mindre än man kan tro (provat med sbx 0.56.0):

| Försvinner med `sbx rm` | Finns kvar |
|---|---|
| Sandlådans container och tillstånd: agentens filer utanför arbetsytan, historik, installerade verktyg | **Arbetsytan** (`~/src/<projekt>`) med koden |
| Sandlådans egna hemligheter och godkännanden (`sbx policy approval`) | **Agentens inloggning** – den ligger på datorn (`sbx secret ls`) och delas av alla sandlådor |
| Kitets nätverksregler | **Globala nätverksregler** från `sandlada-natverk.sh` |
| | **Cachade images** (ca 1,5 GB) – återanvänds av nästa sandlåda |
| | **Sparade volymer**, om ett kit har sådana |

**Agentens minne:** ber du Claude att "spara det här" hamnar det normalt i
`~/.claude/projects/` inuti sandlådan och försvinner med `sbx rm`. Agenten kan
också ha sparat på ställen som finns kvar. Vill du rensa helt, kontrollera:

- arbetsytan, t.ex. `CLAUDE.md`, `.claude/` och andra nya filer
  (`git status --ignored`),
- extra kataloger som du monterat när sandlådan skapades,
- skills-katalogen, om du gjort den skrivbar (`sbx skills ls`),
- sparade volymer från ett kit (`sbx volume ls`),
- egna kopior, t.ex. `~/sbx-sparat`.

**En sandlåda är klar** (projektet fortsätter, eller du vill byta kit och börja om):

```bash
sbx ls                                 # vilka sandlådor finns
sbx volume ls --sandbox <namn>         # volymer som överlever borttagningen; ta bort dem med sbx volume rm
sbx stop <namn>                        # en körande sandlåda går inte att ta bort
sbx rm <namn>                          # tar bort sandlådan; arbetsytan rörs inte
```

**Projektet är klart** (i den här datorns WSL):

```bash
git -C ~/src/<projekt> status -sb      # inget ocommittat, inget "ahead" – annars försvinner det
sbx stop <namn> && sbx rm <namn>       # projektets sandlådor
rm -rf ~/src/<projekt>                 # koden i WSL; den finns kvar på git-servern
sbx policy reset --force               # projektets nätverksregler gäller annars alla sandlådor …
sbx policy init deny-all               # … eller kör nästa projekts sandlada-natverk.sh
```

**Sluta använda sbx på datorn:**

```bash
sbx reset                              # tar bort allt: sandlådor, regler, hemligheter, images, och loggar ut
sudo apt remove docker-sbx             # avinstallerar sbx
sudo rm /etc/apt/sources.list.d/docker.list /etc/apt/keyrings/docker.asc   # Dockers apt-källa (behåll om du kör Docker Engine i WSL)
sudo gpasswd -d "$USER" kvm            # tar bort KVM-behörigheten
rm -rf ~/kits ~/sbx-sparat             # egna kit och sparade sessioner, om du har sådana
```

- **Agentens inloggning:** `sbx reset` raderar den på datorn. Vill du bara
  ta bort den: `sbx secret rm anthropic`. Vill du också återkalla den hos
  leverantören gör du det i kontoinställningarna (för Claude på claude.ai).
- **`.wslconfig`:** lade du till `nestedVirtualization` för sbx kan raden tas
  bort. Det påverkar alla WSL-distributioner.

## Felsökning

| Symptom | Trolig orsak | Åtgärd |
|---|---|---|
| `/dev/kvm` saknas | nästlad virtualisering av | `.wslconfig`, steg 1 |
| `Permission denied` på `/dev/kvm` | gruppen inte inläst | ny session, steg 1 |
| `docker-sbx` hittas inte | apt-källan saknas | `get-docker.sh` med `REPO_ONLY=1`, steg 1 |
| Inställning verkar inte gälla | daemonen inte omstartad | `sbx daemon restart` |
| Agenten når inte ett register eller en resurs | blockerat av `deny-all` | se `sbx policy log`, lägg till målet i `sandlada-natverk.sh` och kör den (steg 2) |
| Maven når inte ett mål som är öppnat med `--method` | Maven använder inte sandlådans proxy, och den krävs för metodregler | öppna målet utan `--method`, eller ange proxyn i `settings.xml` (se nedan) |
| Java i sandlådan: `trustAnchors parameter must be non-empty` | Javas certifikatlager är tomt efter `apt install` | `sudo update-ca-certificates -f` i sandlådan |
| `sbx rm` nekas: sandlådan är igång | den måste stoppas först | `sbx stop <namn>` |
| `git fetch sandbox-<namn>` hittar inget repo | sandlådan är stoppad | starta den och hämta igen |
| Claude-inloggningen hänger | webbläsaren avstängd, eller mål saknas | kopiera länken manuellt; se `sbx policy log` |
| Sandlådan stannade plötsligt | `sandlada-natverk.sh` eller `policy reset` kördes | starta igen med `sbx run claude` |
| `sbx settings list` finns inte | kommandot heter `ls` | `sbx settings ls` |
| FIDO-nyckeln (`*_sk`) fungerar inte för git i WSL | WSL når inte USB-nyckeln | `git config core.sshCommand ssh.exe` (steg 3) |
| Bygget är extremt långsamt | koden på `/mnt/c` eller sbx på Windows | flytta till `~/src`, kör sbx i WSL |
| IDE:n är seg, git visar ändringar i alla filer | projektet öppnat via `\\wsl.localhost\...` | öppna via WSL-läget i IDE:n, kör git i WSL ([Editor och IDE](#editor-och-ide)) |
| Agenten kan söka men inte läsa sidor | webbplatsen är inte öppnad | [Låta agenten läsa på webben](#låta-agenten-läsa-på-webben) |
| Sandlådan startar inte efter en uppdatering | sbx har ändrats | stegen i [Uppdatera sbx](#uppdatera-sbx) |
| Något annat krånglar | – | `sbx diagnose`, eller ta bort sandlådan och skapa en ny |

Proxyn för Maven, i `~/.m2/settings.xml` **i sandlådan**:

```xml
<settings>
  <proxies>
    <proxy>
      <id>sbx</id>
      <active>true</active>
      <protocol>http</protocol>
      <host>gateway.docker.internal</host>
      <port>3128</port>
    </proxy>
  </proxies>
</settings>
```

## Läs mer

- [Docker Sandboxes – dokumentation](https://docs.docker.com/ai/sandboxes/)
- [Docker Sandboxes – isoleringslager](https://docs.docker.com/ai/sandboxes/security/isolation/)
- [WSL: arbeta över Windows- och Linux-filsystem](https://learn.microsoft.com/en-us/windows/wsl/filesystems)
- [WSL: avancerad konfiguration (.wslconfig)](https://learn.microsoft.com/en-us/windows/wsl/wsl-config)
- [VS Code: utveckla i WSL](https://code.visualstudio.com/docs/remote/wsl)
- [JetBrains: utveckla i WSL](https://www.jetbrains.com/help/idea/how-to-use-wsl-development-environment-in-product.html)
