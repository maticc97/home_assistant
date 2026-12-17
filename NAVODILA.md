# Navodila: postavitev in nadaljnje delo

Vse na enem mestu: kako postaviš domači portal na nov VM, kako ga povežeš s Home Assistantom, ki ga že imaš, kako ga posodabljaš in kako ga z mojo (Claudovo) pomočjo naprej spreminjaš.

**Kazalo**

1. [Pregled](#1-pregled)
2. [Repozitorij na GitHubu (enkrat, na računalniku)](#2-repozitorij-na-githubu-enkrat-na-računalniku)
3. [VM in Synology](#3-vm-in-synology)
4. [Zagon na VM](#4-zagon-na-vm)
5. [Prvi koraki v aplikacijah](#5-prvi-koraki-v-aplikacijah)
6. [Povezava s Home Assistantom](#6-povezava-s-home-assistantom)
7. [Kopije podatkov](#7-kopije-podatkov)
8. [Posodabljanje](#8-posodabljanje)
9. [Delo s Claudom: kako naprej spreminjaš kodo](#9-delo-s-claudom-kako-naprej-spreminjaš-kodo)
10. [Pogoste težave](#10-pogoste-težave)
11. [Viri](#11-viri)

---

## 1. Pregled

| Servis | Naslov | Kaj je | Kje so podatki |
|---|---|---|---|
| Homepage | `:3000` | vstopna stran za naju z ženo (v slovenščini) | `homepage/config/` |
| Mealie | `:9925` | recepti, nakupovalni seznam, načrt obrokov | baza in slike lokalno (`data/`) |
| Paperless-ngx | `:8000` | računi, pogodbe, garancije (OCR, iskanje) | dokumenti na Synologyju (NFS), baza lokalno |
| Home Assistant | že imaš | luči, senzorji, IR paneli | ostane, kjer je |

Zakaj baze niso na Synologyju: Postgres in indeksi na NFS-ju se radi pokvarijo ali so počasni. Baze so zato lokalno na VM, dokumenti so na NAS-u, `scripts/backup.sh` pa vsako noč skopira baze na NAS.

Verzije so pripete v `docker-compose.yml`: Homepage v2.10.0, Mealie v3.33.0, Paperless-ngx 3.3.4. Nove predlaga Dependabot, ti jih potrdiš.

Pot spremembe, ko kaj spreminjaš ali dodajaš:

```
ti ali Claude spremeni kodo ──▶ pull request na GitHubu ──▶ samodejno preverjanje
        ──▶ ti ga združiš (Merge) ──▶ na VM: ./scripts/deploy.sh
```

Gesla in žetoni (`.env`) ter baze (`data/`) so samo na VM in nikoli v Gitu.

---

## 2. Repozitorij na GitHubu (enkrat, na računalniku)

Repozitorij je `https://github.com/maticc97/home_assistant`. Ko sem ga pogledal, je bil **javen in prazen**. Paket ne vsebuje gesel (`.env` je v `.gitignore`), vsebuje pa IP-je in postavitev tvojega omrežja, zato ga najprej naredi zasebnega.

### 2.1 Zaseben repozitorij

GitHub > repozitorij > *Settings* > *General* > na dnu *Danger Zone* > *Change repository visibility* > *Make private*.

### 2.2 Prva objava

Iz `home-apps.zip` (ga dobiš od mene) razpakiraj vsebino v klon repozitorija. Datoteki `.gitignore` in mapa `.github` sta skriti, zato razpakiraj z ukazom, ne z dvoklikom.

macOS ali Linux:

```bash
git clone https://github.com/maticc97/home_assistant.git
cd home_assistant
unzip -o ~/Downloads/home-apps.zip
```

Windows (PowerShell):

```powershell
git clone https://github.com/maticc97/home_assistant.git
cd home_assistant
Expand-Archive -Force $HOME\Downloads\home-apps.zip .
```

Nato (povsod enako):

```bash
git status                       # preveri: .env NI na seznamu, .env.example JE
git add -A
git update-index --chmod=+x scripts/backup.sh scripts/deploy.sh scripts/check.sh   # nujno na Windows, drugje je neškodljivo
git commit -m "Domači portal: Homepage, Mealie, Paperless-ngx"
git push -u origin main
```

Ker je repozitorij zaseben, `git clone` in `git push` zahtevata prijavo v GitHub. Uporabi, kar že imaš (prijava v brskalniku, SSH ključ ali `gh auth login`).

### 2.3 Preveri, da vse deluje

- Zavihek *Actions*: delovni tok **Preveri paket** mora biti zelen. (Prvič ga je mogoče preizkusiti šele tu; če je rdeč, mi prilepi izpis in popravim.)
- *Insights* > *Dependency graph* > *Dependabot*: moral bi biti viden `docker-compose.yml`. Dependabot bo vsako soboto zjutraj odprl PR za nove verzije slik. Če se ne pojavi, mi povej.

---

## 3. VM in Synology

### 3.1 VM

- Ubuntu Server 24.04, 2 vCPU, 4 GB RAM (Paperless OCR rad vzame več), 40 GB thin disk.
- Mreža: VLAN 40, kjer je Synology (NFS brez usmerjanja). Fiksni IP, v paketu je primer `192.168.40.101`. Preveri, da je prost.

### 3.2 Synology (NFS)

1. Nadzorna plošča > Datotečne storitve > NFS: vklopi NFS, najvišji protokol NFSv4.1.
2. Ustvari skupno mapo `home-apps`.
3. Uredi mapo > NFS dovoljenja > Ustvari: strežnik ali IP = IP novega VM, pravice branje/pisanje, Squash = *Map all users to admin*, varnost `sys`, vklopi *Allow connections from non-privileged ports* in *Allow users to access mounted subfolders*.
4. Pot za mount je spodaj v tem oknu (običajno `/volume1/home-apps`).

### 3.3 Priprava VM

```bash
sudo apt update && sudo apt install -y nfs-common ca-certificates curl git
curl -fsSL https://get.docker.com | sudo sh
sudo usermod -aG docker $USER      # nato se odjavi in prijavi

sudo mkdir -p /mnt/nas/home-apps
echo '192.168.40.10:/volume1/home-apps /mnt/nas/home-apps nfs4 rw,_netdev,nofail,noatime 0 0' | sudo tee -a /etc/fstab
sudo mount -a && df -h /mnt/nas/home-apps
sudo mkdir -p /mnt/nas/home-apps/paperless/{media,consume,export} /mnt/nas/home-apps/backup
```

Docker se ne sme zagnati, če NAS ni priklopljen (sicer bi Paperless pisal na lokalni disk):

```bash
sudo systemctl edit docker.service
# vpiši:
# [Unit]
# RequiresMountsFor=/mnt/nas/home-apps
```

---

## 4. Zagon na VM

### 4.1 VM dobi dostop do repozitorija samo za branje (enkrat)

Ker je repozitorij zaseben, VM potrebuje deploy ključ, ki lahko samo bere:

```bash
ssh-keygen -t ed25519 -N '' -f ~/.ssh/home-apps-deploy -C "home-apps vm"
cat ~/.ssh/home-apps-deploy.pub
# GitHub > repozitorij > Settings > Deploy keys > Add deploy key
# (prilepi ključ, NE obkljukaj "Allow write access")

mkdir -p ~/.ssh && cat >> ~/.ssh/config <<'EOF'
Host github-home-apps
  HostName github.com
  User git
  IdentityFile ~/.ssh/home-apps-deploy
  IdentitiesOnly yes
EOF
chmod 600 ~/.ssh/config
```

### 4.2 Prenos in zagon

```bash
sudo mkdir -p /opt/home-apps && sudo chown $USER /opt/home-apps
git clone git@github-home-apps:maticc97/home_assistant.git /opt/home-apps   # ob prvi povezavi potrdi "yes"
cd /opt/home-apps

cp .env.example .env
nano .env                       # IP-ji, gesla, HA_URL
openssl rand -base64 48         # rezultat vpiši v PAPERLESS_SECRET_KEY

docker compose up -d
docker compose ps               # Paperless potrebuje 1 do 2 minuti
```

Compose javi napako, če kakšna obvezna vrednost v `.env` manjka. To je namenoma.

`HOMEPAGE_ALLOWED_HOSTS` v `.env` mora vsebovati naslov, s katerim odpiraš portal (z vrati, npr. `192.168.40.101:3000`). Če dodaš še ime (npr. za nginx proxy), ga dodaj z vejico.

Ne poganjaj `chmod` na skriptah v tej mapi: Git bi spremembo videl kot neshranjeno in `deploy.sh` bi se ustavil. Pravice skript so že shranjene v Gitu. Če kdaj pišejo "Permission denied", zaženi skripto z `bash scripts/deploy.sh`.

---

## 5. Prvi koraki v aplikacijah

- **Homepage** (`http://IP:3000`): vmesnik je v slovenščini. Prevod je v slikah Homepage in je preveden približno 45 % nizov, zato je ponekod še angleška beseda (npr. *Total* pri Paperlessu). Imena ploščic in opisi so tvoji in so v slovenščini.
- **Mealie** (`http://IP:9925`): prijava `changeme@example.com` / `MyPassword`, takoj spremeni e-pošto in geslo. Ženi ustvari račun pod Nastavitve > Uporabniki. Registracija je izklopljena.
- **Paperless** (`http://IP:8000`): prijava z `PAPERLESS_ADMIN_USER` iz `.env`. Dodaj še ženin račun. OCR je nastavljen na slovenščino in angleščino.
- **Uvoz dokumentov:** PDF ali sliko odloži v `home-apps/paperless/consume` na Synologyju (iz iPhona: Datoteke > Poveži s strežnikom > `smb://IP-Synologyja`). Paperless jo v 30 sekundah prebere, prepozna in prestavi v `media/`.
- **Žetona:** v Mealie in Paperless ustvari API žeton (glej poglavje 6) in ga vpiši v `.env`, nato `docker compose up -d`.

---

## 6. Povezava s Home Assistantom

### A) Home Assistant v portalu (Homepage)

1. V HA odpri svoj profil (spodaj levo) > zavihek *Varnost* > *Dolgoživi dostopni žetoni* > Ustvari žeton. Kopiraj ga takoj, pozneje se ne pokaže več.
2. V `.env` nastavi `HA_URL` (npr. `http://IP-HA:8123`) in `HA_TOKEN`.
3. `docker compose up -d homepage`. Ploščica prikaže, koliko luči in stikal je prižganih ter kdo je doma.
4. Za svoje senzorje v `homepage/config/services.yaml` zamenjaj vrstico `fields` z blokom `custom` in vpiši svoje `entity_id` (največ 4). Ko je `fields` nastavljen, `custom` ne deluje, zato izbereš eno ali drugo. To je dobra prva naloga za Claudea (poglavje 9).

### B) Mealie v Home Assistantu

Home Assistant ima vgrajeno integracijo za Mealie (zahteva Mealie 3.2.0 ali novejši, v paketu je 3.33.0).

1. Mealie: Profil > *Manage Your API Tokens* > ustvari žeton (`/user/profile/api-tokens`). Isti žeton daj v `MEALIE_API_TOKEN` v `.env`.
2. HA: Nastavitve > Naprave in storitve > Dodaj integracijo > **Mealie**. Vpiši `http://IP-VM:9925` in žeton.
3. Dobiš: nakupovalni seznam kot HA to-do entiteto (osvežuje se na 5 minut), koledar obrokov in senzorje. Primer kartic je v `ha/dashboard-snippet.yaml` (imena entitet so primer, pravi najdeš v Nastavitve > Naprave in storitve > Entitete).

### C) Paperless

Za Paperless v HA ni uradne integracije. V Homepageu je vključen s števcema *skupaj* in *prejeto*: ustvari žeton v Paperlessu (Moj profil > *API Auth Token*) in ga vpiši v `PAPERLESS_API_TOKEN`.

### D) Požarni zid (ER-X)

| Od | Do | Vrata | Zakaj |
|---|---|---|---|
| tvoj WiFi in ženin telefon | VM | 3000, 9925, 8000 | portal, Mealie, Paperless |
| VM | Home Assistant | 8123 | Homepage widget |
| Home Assistant | VM | 9925 | integracija Mealie |
| VM | internet | 443 | prenos slik (Docker Hub, ghcr.io) in GitHub |

Če je HA v drugem VLAN-u kot VM, mora biti to pravilo izrecno dovoljeno v obe smeri, kot je v tabeli.

### E) Na telefonu

- Safari > odpri `http://IP-VM:3000` > Deli > *Dodaj na začetni zaslon*. To je vajin skupni portal.
- Za upravljanje luči in IR panelov uporabljata uradno aplikacijo Home Assistant (vsak svoj račun).

### Prototip in prava orodja

| V prototipu | V resnici |
|---|---|
| Domov | Homepage |
| Pametni dom | Home Assistant (aplikacija) in ploščica v Homepageu |
| Nakupovanje | Mealie nakupovalni seznam, viden tudi v HA |
| Opravila | HA *Local To-do* (glej `ha/dashboard-snippet.yaml`) |
| Recepti | Mealie |
| Dokumenti | Paperless-ngx |
| Datoteke | Synology (povezava v Homepageu) |
| Zapiski | ni v paketu: najlažje Apple Notes z deljeno mapo, ali pozneje dodaš še en kontejner |

---

## 7. Kopije podatkov

```bash
crontab -e
# 0 3 * * * bash /opt/home-apps/scripts/backup.sh >> $HOME/home-apps-backup.log 2>&1
```

Kopije baz in nastavitev so v `home-apps/backup/<datum>` na Synologyju in se hranijo 30 dni. Mapo `home-apps` vključi še v Hyper Backup ali posnetke na Synologyju.

**`.env` ni v Gitu** in je samo na VM. Shrani si ga še v upravljalnik gesel: če se VM pokvari, so v njem gesla baz, `PAPERLESS_SECRET_KEY` in API žetoni.

---

## 8. Posodabljanje

### A) Izšla je nova verzija (najpogostejše)

1. Dobiš e-pošto o PR-ju od Dependabota, npr. "Bump mealie from v3.33.0 to v3.34.0".
2. Preberi opombe ob izdaji, ker imata Mealie in Paperless občasno ročne korake ([Mealie](https://github.com/mealie-recipes/mealie/releases), [Paperless-ngx](https://github.com/paperless-ngx/paperless-ngx/releases), [Homepage](https://github.com/gethomepage/homepage/releases)). Lahko me vprašaš, naj jih prebere in poda povzetek (poglavje 9).
3. Če je preverjanje zeleno in je vse v redu, klikni *Merge pull request*.
4. Na VM: `cd /opt/home-apps && ./scripts/deploy.sh`

Skripta najprej naredi kopijo baz na NAS (če ne uspe, se ustavi), potem potegne nove datoteke, prenese slike, zažene spremenjene kontejnerje in čez 20 sekund preveri, ali vsi delajo.

### B) Spremeniš nastavitve (Homepage, compose)

Spremembo narediš ti ali Claude (poglavje 9), združiš PR, nato na VM `./scripts/deploy.sh`. Če se je spremenil samo `homepage/config/*.yaml`, zadošča `git pull`, ker Homepage spremembo prebere sam.

Če dodaš novo nastavitev v `.env.example`, jo moraš ročno dodati tudi v `.env` na VM, sicer `docker compose` javi napako.

### C) Enkrat mesečno

`./scripts/deploy.sh --force` prenese tudi nove manjše popravke Postgresa (`17.x`) in Redisa (`7.x`), ki jih oznake `17` in `7` vsebujejo, a se ne zamenjajo, dokler slik ne potegneš znova.

### D) Samodejno ponoči (neobvezno)

Ko si prepričan, da postopek deluje:

```bash
crontab -e
# 30 4 * * * bash /opt/home-apps/scripts/deploy.sh >> $HOME/home-apps-deploy.log 2>&1
```

To je varno, ker se uporabi samo to, kar si ti združil v `main`: Dependabot sam nič ne združuje. Če je NAS nedosegljiv, kopija ne uspe in skripta posodobitve ne naredi.

### Pozor pri nadgradnjah

- **Mealie in Paperless:** pred vsako posodobitvijo preberi opombe ob izdaji. Paperless v3 je na primer zahteval prehod prek 2.20.15 in preimenoval nekaj nastavitev.
- **Postgres:** ostane na `17`. Za skok na novo glavno verzijo naredi dump, zamenjaj sliko in obnovi dump; samo `pull` ne zadošča.
- **Samodejna posodobitev vseh slik (Watchtower in podobno) ni priporočljiva:** Mealie in Paperless imata verzije z ročnimi koraki, in če bi se sama nadgradila čez tak skok, bi ostal pokvarjen kontejner in baza z novo shemo.

### Vrnitev na staro verzijo

1. `git revert <commit>` (ali v GitHubu *Revert* na združenem PR-ju), `git push`, na VM `./scripts/deploy.sh`.
2. Če je nova verzija med zagonom že spremenila bazo, stara verzija ne bo zagnala. Vrni bazo iz kopije (primer za Mealie; za Paperless zamenjaj `mealie` s `paperless` in `mealie-db` s `paperless-db`):

```bash
cd /opt/home-apps
docker compose stop mealie
docker compose exec -T mealie-db psql -U mealie -d postgres \
  -c "DROP DATABASE mealie WITH (FORCE);" -c "CREATE DATABASE mealie OWNER mealie;"
zcat /mnt/nas/home-apps/backup/DATUM/mealie.sql.gz | docker compose exec -T mealie-db psql -U mealie -d mealie
docker compose start mealie
```

Kopije so v `backup/<datum>` (zadnjih 30 dni); deploy naredi svežo vsakič, preden kaj spremeni.

---

## 9. Delo s Claudom: kako naprej spreminjaš kodo

Najin dogovor je preprost: **Claude predlaga spremembo kot pull request, ti pogledaš, ali je smiselna, združiš, na VM zaženeš `deploy.sh`.** Nič ne gre v živo, dokler ti ne klikneš *Merge*.

V repozitoriju je datoteka `CLAUDE.md`, ki Claudeu ob vsakem začetku seje pove, kaj je ta projekt, da govori slovensko in katera pravila veljajo (preverjanje, brez skrivnosti v Gitu, pripete verzije). Zato mu ni treba vsakič razlagati ozadja.

### Pot 1: Claude Code v oblaku (brez namestitve, najlažje)

Deluje v brskalniku ali v aplikaciji Claude na telefonu. Potrebuješ naročnino, ki vključuje Claude Code (Pro, Max, Ultra, Team ali Enterprise s sedežem za Claude Code).

1. Odpri [claude.ai/code](https://claude.ai/code), prijavi se in poveži GitHub (enkrat).
2. Ker je repozitorij zaseben, namesti še [Claude GitHub App](https://github.com/apps/claude/installations/new) na svoj račun in dovoli dostop do repozitorija `home_assistant`.
3. Izberi repozitorij `maticc97/home_assistant` in opiši nalogo.
4. Claude naredi spremembe na novi veji. Ko je končal, v panelu *Changes* pogledaš razlike (lahko komentiraš posamezne vrstice), nato klikneš *Create PR*.
5. V GitHubu počakaj na zeleno preverjanje in klikni *Merge*. Na VM `./scripts/deploy.sh`.

Če uporabljaš terminal in `gh`, lahko GitHub povežeš tudi z ukazom `/web-setup` v Claude Code.

### Pot 2: Claude Code v terminalu na računalniku

Primerno, če je repozitorij že kloniran na računalniku in ti je terminal domač.

```bash
# macOS, Linux, WSL
curl -fsSL https://claude.ai/install.sh | bash
# Windows PowerShell
irm https://claude.ai/install.ps1 | iex

claude --version                 # preveri namestitev (po namestitvi odpri novo okno terminala)
cd home_assistant
claude                           # ob prvem zagonu se prijaviš
```

Claude bere in popravlja datoteke na tvojem računalniku, požene `./scripts/check.sh` in na tvojo prošnjo naredi vejo, commit in push. Za prvi stik s terminalom je [vodnik](https://code.claude.com/docs/en/terminal-guide).

### Kaj reči (primeri)

Piši po slovensko in povej, **kaj želiš in zakaj**; imena datotek ni treba navajati.

- "Dodaj v Homepage ploščico za Pi-hole na `http://192.168.40.5/admin`, v skupino Datoteke in mediji."
- "V ploščici Home Assistant namesto števcev prikaži senzorje `sensor.dnevna_soba_temperatura` in `sensor.spalnica_vlaga` z oznakama Dnevna soba in Spalnica."
- "Dependabot je odprl PR za Mealie. Preberi opombe ob izdaji in mi povej, ali je kaj ročnega in ali je varno združiti."
- "Dodaj še kontejner za Vaultwarden. Podatki naj bodo lokalno, v kopije naj ga vključi `backup.sh`."
- "Paperless naj pri uvozu dokumentov samodejno doda oznako *račun*, če v besedilu piše 'račun'."
- "Napiši mi, kako to izvedem na VM, in dodaj to v NAVODILA.md."

### Pravila, ki jih je dobro upoštevati

- **Ena tema na PR.** Lažje pregledaš in lažje vrneš.
- **Claude ne vidi tvojega omrežja.** Oblačna seja ne doseže VM, Home Assistanta ali Synologyja, zato lahko preveri samo, da so datoteke veljavne (`check.sh`), ne pa da stvar res deluje. Zato po `deploy.sh` pogledaj portal, in če nekaj ne dela, prilepi izpis `docker compose logs --tail 100 IME_SERVISA`. Iz njega ti znam diagnosticirati.
- **Gesel, žetonov in vsebine `.env` ne lepi v pogovor.** Claude jih ne potrebuje: v kodi so samo imena spremenljivk, vrednosti vpišeš sam v `.env` na VM.
- **Če Claude doda novo nastavitev,** v opisu PR-ja piše, kaj moraš dodati v `.env` na VM, preden zaženeš `deploy.sh`.
- **Claude Code na samem VM:** možno, a tam je `.env`. Pravilo v `.claude/settings.json` prepreči branje `.env` z vgrajenimi orodji, vendar ne vsakega ukaza v lupini (npr. skripta, ki odpre datoteko sama), zato je varneje, da Claude dela na računalniku ali v oblaku, na VM pa samo `deploy.sh`.

### Kaj preverja `scripts/check.sh`

Požene se na vsakem PR-ju v GitHubu (delovni tok *Preveri paket*) in ročno z `./scripts/check.sh`. Preveri, da:

- je `docker-compose.yml` veljaven (z vrednostmi iz `.env.example`),
- so vse YAML datoteke berljive,
- so skupine ploščic v `services.yaml` tudi v `layout` v `settings.yaml`,
- je vsak `{{HOMEPAGE_VAR_...}}` podan v `docker-compose.yml`,
- so vse slike pripete na verzijo,
- bash skripte nimajo sintaksnih napak.

Ne preveri, ali Homepage, Mealie ali Paperless po spremembi res delujejo. To vidiš šele po `deploy.sh`.

---

## 10. Pogoste težave

- **Homepage: "Host validation failed":** naslov, s katerim ga odpiraš, mora biti v `HOMEPAGE_ALLOWED_HOSTS` (z vrati). Po popravku `docker compose up -d homepage`.
- **Homepage je še v angleščini:** osveži stran brez predpomnilnika. Preveri, da je v `homepage/config/settings.yaml` vrstica `language: sl`, in zaženi `docker compose restart homepage`. Če še vedno ni, mi povej.
- **mount.nfs: access denied:** v Synologyju preveri NFS dovoljenje za IP VM in da je protokol NFSv4.1.
- **Paperless ne prebere nove datoteke:** počakaj 30 sekund. Če ne gre, `docker compose logs paperless` in preveri pravice v mapi `consume`.
- **Paperless vrne 403 pri prijavi za proxyjem:** odkomentiraj `PAPERLESS_TRUSTED_PROXIES` v `docker-compose.yml` in vpiši IP proxyja.
- **Widget v Homepageu kaže napako:** žeton v `.env` je prazen ali napačen. Po popravku `docker compose up -d homepage`.
- **`deploy.sh`: "V mapi so lokalne neshranjene spremembe":** na VM si kaj spremenil neposredno v sledeči datoteki. Poglej `git status`; spremembo vrni (`git checkout -- datoteka`) ali jo prestavi v repozitorij prek PR-ja.
- **`deploy.sh`: "Permission denied":** zaženi `bash scripts/deploy.sh`, trajno pa na računalniku `git update-index --chmod=+x scripts/deploy.sh scripts/backup.sh scripts/check.sh`, commit in push.
- **Prijava v portal:** Homepage v2 ima neobvezno vgrajeno prijavo (`HOMEPAGE_AUTH_ENABLED`), privzeto ni vklopljena. Če jo želiš, glej dokumentacijo Homepage ali me prosi, da jo dodam.

---

## 11. Viri

- [Homepage: nastavitve](https://gethomepage.dev/configs/settings/) in [widgeti](https://gethomepage.dev/widgets/)
- [Mealie](https://docs.mealie.io/) · [Paperless-ngx](https://docs.paperless-ngx.com/)
- [Home Assistant: integracija Mealie](https://www.home-assistant.io/integrations/mealie/)
- [Claude Code: hiter začetek](https://code.claude.com/docs/en/quickstart) · [Claude Code v oblaku](https://code.claude.com/docs/en/web-quickstart) · [CLAUDE.md](https://code.claude.com/docs/en/memory) · [dovoljenja](https://code.claude.com/docs/en/permissions)
