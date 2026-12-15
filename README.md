# Kom igång: Docker Sandboxes (sbx) i WSL2

Instruktion för att köra en AI-kodagent i en Docker Sandbox (micro-VM) **inuti
WSL2**, med koden i WSL:s Linux-filsystem. Se [arkitektur.svg](arkitektur.svg)
för målbilden innan du börjar.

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
- Ett **Claude-konto** eller en API-nyckel för Claude CLI (agenten).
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

Det finns färdiga nivåer (låg, medel, hög). Rekommendationen är att börja med
`deny-all` och sedan öppna explicit, mål för mål.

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
nedan). Vilka mål projektet behöver bestämmer varje projekt, och listan ska gå
att läsa och ändra på ett ställe:

1. Kopiera [natverk-tillatna.txt](natverk-tillatna.txt) till ditt projekt.
2. Ändra den: ett mål per rad, med en kommentar om varför. Mallen innehåller
   utkommenterade exempel (git-server, paketregister, interna resurser).
   Behöver projektet inget utöver agenten får listan vara tom.
3. Kör `./tillat-natverk.sh <projekt>/natverk-tillatna.txt`.

Skriptet återställer till `deny-all` och öppnar sedan exakt det som står i
filen. Filen är alltså hela sanningen: ta bort en rad och kör igen, så är målet
stängt. Committa filen i projektet, så syns ändringar i historiken.

Ett mål kan vara en domän (`registry.npmjs.org`), en underdomän med jokertecken
(`*.exempel.se`), ha en port (`exempel.se:8443`) eller vara en IP-adress eller
ett CIDR-block. Öppna så smalt som möjligt.

**Bra att veta:**

- **Agentens egna mål öppnas automatiskt.** `sbx run claude` lägger till en
  egen policy för just den sandlådan med det Claude CLI behöver: Anthropics
  API, inloggning, nedladdningar och två paketkällor för agentens image. Den
  policyn kan inte ändras med CLI:t och skapas om när sandlådan skapas. Du
  behöver alltså inte lista Claudes mål. Se dem med `sbx policy ls` och
  `sbx policy inspect <id>`.
- **Policyn gäller alla sandlådor på datorn**, inte bara projektets.
  Eftersom skriptet börjar med en återställning är det den senast körda listan
  som gäller. Arbetar du i flera projekt: kör skriptet för det projekt du ska
  arbeta i, eller slå ihop listorna.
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

Välj väg efter hur ofta webbplatsen behövs:

| Behov | Gör så här | Gäller |
|---|---|---|
| Återkommande källa (t.ex. dokumentationen för ert ramverk) | Lägg webbplatsen i projektets `natverk-tillatna.txt` med en kommentar, kör `tillat-natverk.sh` och committa | alla sandlådor, tills raden tas bort |
| Enstaka uppslag | `sbx policy approval ls`, sedan `sbx policy approval respond <id> --option allow`, och be agenten försöka igen | bara den sandlådan, tills den tas bort eller policyn återställs |
| Hela webben | Ingen egen väg. `**` öppnar allt och kräver ett uttryckligt beslut för projektet | – |

Varför inte öppna allt? Arbetsytan innehåller er kod. Med öppen webb kan
innehåll på en webbplats styra agenten (*prompt injection*) att skicka koden
vidare, och då finns inget som stoppar det. Öppna så smalt som möjligt, helst
en domän i taget, och hellre `docs.exempel.se` än `*.exempel.se`.

En förfrågan du godkänner via `approval` syns inte i listfilen. Behövs
webbplatsen igen, för in den i listan så att teamet ser den. Kör du
`tillat-natverk.sh` återställs policyn, och då försvinner sådana tillfälliga
godkännanden.

## Vad sandlådan skyddar – och inte

- **Skyddar:** nätverk (bara agentens egna mål och de du öppnat), SSH-nycklar,
  webbläsare och resten av ditt filsystem.
- **Skyddar inte:** arbetsytan. Den delas läs/skriv – raderar agenten en fil är
  den borta även i WSL. Committa ofta.
- Lägg aldrig hemligheter (`.env`-filer med nycklar, certifikat, lösenord) i
  arbetsytan. Allt där kan agenten läsa och, via öppnade nätverksmål, skicka
  vidare.
- Agenten kör utan att be om lov. Det är hela poängen, och skälet till att
  lådan ska vara stängd.

## Teamkit

Det lönar sig att paketera sandlådan med teamets utvecklingsstack (t.ex. JDK,
Maven och åtkomst till bygg- och artefaktresurser) som ett gemensamt teamkit.
Fråga i ditt team om det redan finns ett, och vem som ger behörighet.

## Felsökning

| Symptom | Trolig orsak | Åtgärd |
|---|---|---|
| `/dev/kvm` saknas | nästlad virtualisering av | steg 2 |
| `Permission denied` på `/dev/kvm` | gruppen inte inläst | steg 3, ny session |
| `docker-sbx` hittas inte | apt-källan saknas | steg 4, sedan `sudo apt update` |
| Inställning verkar inte gälla | daemonen inte omstartad | `sbx daemon restart` |
| Agenten når inte ett register eller en resurs | blockerat av `deny-all` | se `sbx policy log`, lägg till målet i listan, kör `tillat-natverk.sh` (steg 8) |
| Claude-inloggningen hänger | webbläsaren avstängd, eller mål saknas | kopiera länken manuellt; se `sbx policy log` |
| Sandlådan stannade plötsligt | `tillat-natverk.sh` eller `policy reset` kördes | starta igen med `sbx run claude` |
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
