# Kom igång: Docker Sandboxes (sbx) i WSL2

Instruktion för att köra en AI-kodagent i en Docker Sandbox (micro-VM) **inuti
WSL2**, med koden i WSL:s Linux-filsystem. Agenten arbetar fritt i
projektkatalogen, medan resten av datorn är skyddad och nätverket är så öppet
som projektet väljer.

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
> (se [steg 10](#10-verifiera-att-det-går-snabbt)).

## Förutsättningar

- Windows 11 med WSL2.
- Ubuntu **24.04 eller senare** i WSL.
- Ett **Docker-konto** (krävs för `sbx login`). Kontrollera hur licensen
  hanteras i din organisation.
- Ett konto för agenten, för Claude CLI ett **Claude-konto** eller en API-nyckel.
- Nästlad virtualisering i WSL (normalt påslaget på Windows 11, se steg 2).
- Denna setup får användas av projekt med **IK2-klassning eller lägre**, där riskklassningen
  **medger** att en AI-agent kopplas till koden. Saknas klassningen, eller är
  projektet klassat högre än IK2: stanna här.

## 1. Kontrollera WSL och Ubuntu

I PowerShell:

```powershell
wsl --version
wsl -l -v          # distributionen ska ha VERSION 2
```

Notera distributionens namn (t.ex. `Ubuntu-24.04`). Har du Docker Desktop kan
`docker-desktop` vara standarddistribution (markerad med `*`). Öppna i så fall
Ubuntu uttryckligen med `wsl -d <distro>` i stället för bara `wsl`.

I Ubuntu:

```bash
lsb_release -a     # Release ska vara 24.04 eller senare
```

## 2. Kontrollera att KVM finns i WSL

```bash
ls -l /dev/kvm
lsmod | grep kvm
```

`/dev/kvm` ska finnas. (`lsmod` kan vara tom om KVM är inbyggt i WSL-kärnan –
det är `/dev/kvm` som avgör.)

Saknas `/dev/kvm`: lägg till följande i `%UserProfile%\.wslconfig` på Windows
och starta om WSL med `wsl --shutdown` (stänger **alla** WSL-distributioner):

```ini
[wsl2]
nestedVirtualization=true
```

## 3. Ge ditt konto åtkomst till KVM

```bash
sudo usermod -aG kvm "$USER"
```

Gruppmedlemskapet gäller först i en ny session. `source ~/.bashrc` räcker
**inte**. Gör något av:

- `newgrp kvm` (gäller bara det skalet), eller
- stäng Ubuntu och kör `wsl --terminate <distro>` i PowerShell, öppna igen.

Kontrollera: `id -nG | grep -w kvm`

## 4. Lägg till Dockers paketkälla

Ladda ner skriptet och läs det innan du kör det som root:

```bash
curl -fsSL https://get.docker.com -o get-docker.sh
less get-docker.sh
sudo REPO_ONLY=1 sh get-docker.sh     # lägger bara till apt-källan, installerar inget
```

## 5. Installera sbx

```bash
sudo apt update
sudo apt install docker-sbx
sbx --version
```

## 6. Logga in

```bash
sbx login
```

Interaktivt, med ditt eget Docker-konto. Första gången måste du godkänna
Dockers abonnemangsvillkor (Docker Subscription Service Agreement). Inloggningen
frågar inte efter någon Docker-organisation. Hur licensen hanteras avgör din
organisation.

## 7. Härda sandlådan

```bash
sbx policy init deny-all                               # blockera alla nätverksmål som inte uttryckligen tillåts
sbx settings set ssh.agentForwardingEnabled false      # ingen SSH-agent i sandlådan
sbx settings set browser.enabled false                 # sandlådan kan inte öppna URL:er i din webbläsare
sbx settings set env.rememberHostCommands true         # godkänn en profils värdkommandon en gång, inte vid varje start
sbx settings set telemetry.disabled true
sbx daemon restart                                     # inställningarna gäller efter omstart
```

Kontrollera med `sbx settings ls` och `sbx policy ls`.

Det finns färdiga nivåer (låg, medel, hög). Här börjar vi från `deny-all`, så
att det som öppnas står i projektets skript (steg 8). Hur mycket som öppnas
bestämmer projektet, från enstaka mål till hela webben.

- `sbx policy init` går bara att köra en gång. För att börja om:
  `sbx policy reset --force`, sedan `init` igen. Reset rensar alla regler,
  startar om daemonen och **stoppar alla körande sandlådor**.
- Policyn innehåller också den inbyggda `local-policy`, som låter sandlådan läsa
  och skriva i arbetsytan. Den går inte att ändra med CLI:t och är det som gör
  att agenten kan arbeta i koden.

> Kommandona är provade med sbx 0.56.0. Stäm av mot `sbx --help` och
> [Docker Sandboxes-dokumentationen](https://docs.docker.com/ai/sandboxes/) om
> något inte känns igen av din version.

## 8. Öppna de nätverksmål agenten behöver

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
  `sbx policy inspect <id>`.
- **Policyn gäller alla sandlådor på datorn**, inte bara projektets.
  Eftersom skriptet börjar med en återställning är det det senast körda
  skriptet som gäller. Arbetar du i flera projekt: kör skriptet för det projekt
  du ska arbeta i.
- **Skriptet stoppar körande sandlådor** (återställningen startar om daemonen).
  Spara och avsluta agenten först.
- **Saknas något?** `sbx policy log` visar vad som tillåtits och blockerats,
  per sandlåda.

## 9. Lägg koden i WSL och starta sandlådan

```bash
mkdir -p ~/src && cd ~/src
git clone <repo-url>
cd <projekt>
sbx run claude           # arbetsytan blir aktuell katalog; se sbx run --help
```

Första gången loggar du in i Claude CLI inuti sandlådan. Eftersom sandlådan
inte får öppna din webbläsare skriver CLI:t ut en inloggningslänk: kopiera den
till webbläsaren i Windows och klistra tillbaka koden. Inloggningen sparas i
sandlådan, inte i arbetsytan. Fungerar inte inloggningen: titta i
`sbx policy log` efter blockerade mål (steg 8).

- Klona **i WSL** (`~/src`), aldrig under `/mnt/c/...`.
- Öppna projektet i din editor eller IDE enligt [Editor och IDE](#editor-och-ide).
- Git-inloggning och push sker från WSL, utanför sandlådan.

Använder du en FIDO-säkerhetsnyckel för ssh (nyckelfil som slutar på `_sk`)
når WSL inte nyckeln. Låt git i WSL använda Windows ssh-klient, så gäller även
din Windows-`~/.ssh/config`:

```bash
git -c core.sshCommand=ssh.exe clone <repo-url>
git -C <projekt> config core.sshCommand ssh.exe   # för fetch och push framöver
```

## 10. Verifiera att det går snabbt

Kör samma bygge i WSL direkt och i sandlådan och jämför tiden, t.ex.:

```bash
time mvn -q -o package      # eller motsvarande för ert byggverktyg
```

Skillnaden mellan WSL och sandlådan ska vara liten. Är sandlådan tiotals gånger
långsammare: kontrollera att projektet verkligen ligger i `~/...` och att du
kör `sbx` i WSL, inte på Windows (`which sbx` ska ge en Linux-sökväg).

## Editor och IDE

Koden ligger i WSL, men editorn kan du köra på två sätt. Ändringar syns direkt
åt båda hållen mellan WSL och en körande sandlåda, eftersom sandlådan arbetar
i samma katalog.

**Rekommenderat: IDE:n kör sin bakdel i WSL.** Fönstret ligger i Windows,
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
- Breda regler omfattar även interna webbtjänster som datorn når, till exempel
  under er egen domän. Vill ni öppna webben men inte det interna nätet: lägg
  till en `sbx policy deny network`-rad för den interna domänen (se exemplet
  ovan).
- Med öppen webb kan innehåll på en webbplats påverka agenten (*prompt
  injection*), och det agenten kan läsa i arbetsytan kan skickas vidare. Det är
  samma läge som när en agent körs direkt på datorn. Sandlådan skyddar ändå
  resten av datorn (se [nästa avsnitt](#vad-sandlådan-skyddar--och-inte)).

Ett godkännande via `approval` blir en regel för just den sandlådan och syns
inte i skriptet. Behövs webbplatsen igen, lägg in den i `sandlada-natverk.sh`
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

**När det måste vara låst** behöver inställningarna ligga utanför arbetsytan.
Det finns två vägar:

- Ett [teamkit](#teamkit) som lägger `/etc/claude-code/managed-settings.json`
  i sandlådan. Sådana inställningar går före alla andra, och agenten kan inte
  ändra dem.
- Organisationens Claude-administration, som kan skicka ut inställningar
  centralt till alla konton.

## Vad sandlådan skyddar – och inte

Huvudsyftet är att skydda din dator från agenten, så att den kan arbeta utan
att be om lov.

- **Skyddar alltid:** resten av ditt filsystem, SSH-nycklar, webbläsaren och
  dina inloggningar. Agenten kör i en egen virtuell maskin och ser bara
  arbetsytan.
- **Skyddar så mycket projektet väljer:** nätverket. `deny-all` med smala
  öppningar begränsar vart agenten kan skicka något. Öppen webb fungerar som
  vanligt agentiskt arbete (steg 8, [webben](#låta-agenten-läsa-på-webben)).
- **Skyddar inte:** arbetsytan. Den delas läs/skriv – raderar agenten en fil är
  den borta även i WSL. Committa ofta.
- Lägg inte hemligheter (`.env`-filer med nycklar, certifikat, lösenord) i
  arbetsytan. Allt där kan agenten läsa och, via öppna nätverksmål, skicka
  vidare.

## Teamkit

Det lönar sig att paketera sandlådan med teamets utvecklingsstack (t.ex. JDK,
Maven och åtkomst till bygg- och artefaktresurser) som ett gemensamt teamkit.
Ett kit kan också innehålla nätverksregler, miljövariabler och filer, till
exempel låsta Claude-inställningar ([Begränsa agenten
ytterligare](#begränsa-agenten-ytterligare)). Se `sbx kit --help`.
Fråga i ditt team om det redan finns ett, och vem som ger behörighet.

## Felsökning

| Symptom | Trolig orsak | Åtgärd |
|---|---|---|
| `/dev/kvm` saknas | nästlad virtualisering av | steg 2 |
| `Permission denied` på `/dev/kvm` | gruppen inte inläst | steg 3, ny session |
| `docker-sbx` hittas inte | apt-källan saknas | steg 4, sedan `sudo apt update` |
| Inställning verkar inte gälla | daemonen inte omstartad | `sbx daemon restart` |
| Agenten når inte ett register eller en resurs | blockerat av `deny-all` | se `sbx policy log`, lägg till målet i `sandlada-natverk.sh` och kör den (steg 8) |
| Claude-inloggningen hänger | webbläsaren avstängd, eller mål saknas | kopiera länken manuellt; se `sbx policy log` |
| Sandlådan stannade plötsligt | `sandlada-natverk.sh` eller `policy reset` kördes | starta igen med `sbx run claude` |
| `sbx settings list` finns inte | kommandot heter `ls` | `sbx settings ls` |
| FIDO-nyckeln (`*_sk`) fungerar inte för git i WSL | WSL når inte USB-nyckeln | `git config core.sshCommand ssh.exe` (steg 9) |
| Bygget är extremt långsamt | koden på `/mnt/c` eller sbx på Windows | flytta till `~/src`, kör sbx i WSL |
| IDE:n är seg, git visar ändringar i alla filer | projektet öppnat via `\\wsl.localhost\...` | öppna via WSL-läget i IDE:n, kör git i WSL ([Editor och IDE](#editor-och-ide)) |
| Agenten kan söka men inte läsa sidor | webbplatsen är inte öppnad | [Låta agenten läsa på webben](#låta-agenten-läsa-på-webben) |

## Läs mer

- [Docker Sandboxes – dokumentation](https://docs.docker.com/ai/sandboxes/)
- [Docker Sandboxes – isoleringslager](https://docs.docker.com/ai/sandboxes/security/isolation/)
- [WSL: arbeta över Windows- och Linux-filsystem](https://learn.microsoft.com/en-us/windows/wsl/filesystems)
- [WSL: avancerad konfiguration (.wslconfig)](https://learn.microsoft.com/en-us/windows/wsl/wsl-config)
- [VS Code: utveckla i WSL](https://code.visualstudio.com/docs/remote/wsl)
- [JetBrains: utveckla i WSL](https://www.jetbrains.com/help/idea/how-to-use-wsl-development-environment-in-product.html)
