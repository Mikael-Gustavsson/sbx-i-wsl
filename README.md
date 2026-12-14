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
- stäng Ubuntu och kör `wsl --terminate Ubuntu-24.04` i PowerShell, öppna igen.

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

Interaktivt, med ditt eget Docker-konto.

> Första provkörningen: notera om kontot måste vara medlem i organisationens
> Docker-organisation för att licensen ska gälla, och skriv in det här.

## 7. Härda sandlådan

```bash
sbx policy init deny-all                               # blockera alla nätverksmål som inte uttryckligen tillåts
sbx settings set ssh.agentForwardingEnabled false      # ingen SSH-agent i sandlådan
sbx settings set browser.enabled false                 # sandlådan kan inte öppna URL:er i din webbläsare
sbx settings set env.rememberHostCommands true         # godkänn en profils värdkommandon en gång, inte vid varje start
sbx settings set telemetry.disabled true
sbx daemon restart                                     # inställningarna gäller efter omstart
```

Det finns färdiga nivåer (låg, medel, hög). Rekommendationen är att börja med
`deny-all` och sedan öppna explicit, mål för mål.

> Kommandona ovan kommer från teamets uppsättning. Stäm av mot
> `sbx --help`, `sbx settings --help` och
> [Docker Sandboxes-dokumentationen](https://docs.docker.com/ai/sandboxes/) om
> något inte känns igen av din version.

## 8. Öppna de nätverksmål agenten behöver

Med `deny-all` når sandlådan ingenting. Vilka mål som öppnas bestämmer varje
projekt, och listan ska gå att läsa och ändra på ett ställe:

1. Kopiera [natverk-tillatna.txt](natverk-tillatna.txt) till ditt projekt.
2. Ändra den: ett mål per rad, med en kommentar om varför. Mallen innehåller
   redan Claude CLI:s mål; resten (git-server, paketregister, interna resurser)
   är utkommenterade exempel.
3. Kör `./tillat-natverk.sh <projekt>/natverk-tillatna.txt`.

Skriptet återställer till `deny-all` och öppnar sedan exakt det som står i
filen. Filen är alltså hela sanningen: ta bort en rad och kör igen, så är målet
stängt. Committa filen i projektet, så syns ändringar i historiken.

> Första provkörningen: fyll i `TILLAT_KOMMANDO` i `tillat-natverk.sh` efter
> `sbx policy --help` och committa. Notera också om policyn gäller per sandlåda
> eller för alla – om den är gemensam blir det unionen av projektens listor som
> gäller, och då behöver det här avsnittet skrivas om.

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
sandlådan, inte i arbetsytan. Fungerar inte inloggningen saknas troligen ett
mål i listan (steg 8).

- Klona **i WSL** (`~/src`), aldrig under `/mnt/c/...`.
- Öppna editorn från WSL: `code .` (VS Code med WSL-tillägget). Editorns
  bakdel körs då i Linux; bara fönstret ligger i Windows.
- Git-inloggning och push sker från WSL, utanför sandlådan.

## 10. Verifiera att det går snabbt

Kör samma bygge i WSL direkt och i sandlådan och jämför tiden, t.ex.:

```bash
time mvn -q -o package      # eller motsvarande för ert byggverktyg
```

Skillnaden mellan WSL och sandlådan ska vara liten. Är sandlådan tiotals gånger
långsammare: kontrollera att projektet verkligen ligger i `~/...` och att du
kör `sbx` i WSL, inte på Windows (`which sbx` ska ge en Linux-sökväg).

## Vad sandlådan skyddar – och inte

- **Skyddar:** nätverk (bara öppnade mål), SSH-nycklar, webbläsare och resten av
  ditt filsystem.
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
| Agenten når inte modellen/git | blockerat av `deny-all` | lägg till målet i listan, kör `tillat-natverk.sh` (steg 8) |
| Claude-inloggningen hänger | webbläsaren avstängd, eller mål saknas | kopiera länken manuellt; kontrollera listan (steg 8) |
| Bygget är extremt långsamt | koden på `/mnt/c` eller sbx på Windows | flytta till `~/src`, kör sbx i WSL |

## Läs mer

- [Docker Sandboxes – dokumentation](https://docs.docker.com/ai/sandboxes/)
- [Docker Sandboxes – isoleringslager](https://docs.docker.com/ai/sandboxes/security/isolation/)
- [WSL: arbeta över Windows- och Linux-filsystem](https://learn.microsoft.com/en-us/windows/wsl/filesystems)
- [WSL: avancerad konfiguration (.wslconfig)](https://learn.microsoft.com/en-us/windows/wsl/wsl-config)
- [VS Code: utveckla i WSL](https://code.visualstudio.com/docs/remote/wsl)
