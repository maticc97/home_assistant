# Domači portal: navodila za Claude

Lastnik repozitorija je Matic (senior VMware/UCS specialist). Z njim in v vsem besedilu repozitorija (komentarji, dokumentacija, opisi ploščic, sporočila skript, commit sporočila in opisi PR-jev) uporabljaj **slovenščino**, neformalno, v obliki "ti". Koda in imena spremenljivk ostanejo angleška, kot so.

## Kaj je to

Docker Compose paket za en domač VM (Ubuntu, `/opt/home-apps`): **Homepage** (vstopna stran), **Home Assistant** (kontejner brez Supervisorja in dodatkov; naprave iz aplikacije Smart Life pridejo prek vgrajene integracije Tuya, samo oblak), **Mealie** (recepti, nakupovalni seznam), **Paperless-ngx** (računi in dokumenti). Home Assistant in portal tečeta na istem VM; Homepage in Mealie se z njim povezujeta prek URL-ja in žetona. Dokumenti Paperlessa so na Synologyju (NFS, `/mnt/nas/home-apps`), baze in konfiguracija HA so lokalno v `data/`.

Celotna navodila za uporabnika: `NAVODILA.md`. Ne podvajaj jih, popravi jih, če kaj spremeniš.

## Struktura

- `docker-compose.yml`: servisi, vse verzije slik pripete
- `.env.example`: seznam vseh nastavitev s placeholderji; pravi `.env` je samo na VM
- `homepage/config/*.yaml`: Homepage (`services.yaml` ploščice in widgeti, `settings.yaml` videz in `layout`, `widgets.yaml` zgornja vrstica, `bookmarks.yaml`)
- `ha/dashboard-snippet.yaml`: primeri kartic, ki jih Matic ročno prilepi v HA
- `scripts/backup.sh` (kopija baz in konfiguracije HA na NAS), `scripts/deploy.sh` (posodobitev VM), `scripts/check.sh` (preverjanje)
- `.github/dependabot.yml`: tedenski PR-ji za nove verzije slik; `.github/workflows/check.yml`: požene `check.sh` na PR-jih

## Pravila

1. **Pred koncem vedno poženi `./scripts/check.sh`** in popravi, kar javi. Če ga ne moreš pognati, to izrecno povej.
2. **Nikoli ne dodaj skrivnosti v Git** (gesla, žetoni, ključi, pravi `.env`). Nova nastavitev gre v `.env.example` s placeholderjem (`SPREMENI_ME` ali prazno) in v `docker-compose.yml` kot `${IME:?nastavi v .env}` za obvezne vrednosti. Ne prosi Matica, naj ti prilepi `.env` ali žetone.
3. **Verzije slik so vedno pripete** (brez `latest`). Postgres ostane na `17` in Redis na `7`: skok na novo glavno verzijo zahteva ročno migracijo, zato ga ne naredi sam, ampak opiši postopek. Home Assistant izdaja vsak mesec in včasih odstrani integracije: pred nadgradnjo preberi razdelek *Breaking changes* in ga povzemi v PR.
4. **Homepage:** skrivnosti v `services.yaml` gredo prek `{{HOMEPAGE_VAR_IME}}`, ki mora biti tudi v `environment` servisa `homepage` v `docker-compose.yml`. Skupina ploščic mora biti tudi v `layout` v `settings.yaml`. `check.sh` to preveri.
5. **Spremembe delaj na veji in jih oddaj kot pull request**, ne neposredno v `main`. En PR, ena tema. V opisu PR-ja napiši, kaj je spremenjeno, kaj je preverjeno in kaj ni, in kaj mora Matic narediti na VM (npr. nov vnos v `.env`).
6. **Nadgradnja Mealie ali Paperless:** preberi opombe ob izdaji (GitHub releases) in v PR zapiši ročne korake ali prelomne spremembe. Ne predlagaj samodejnih posodobitev (Watchtower).
7. **Ne moreš preizkusiti proti pravemu VM, Home Assistantu, Tuya oblaku ali Synologyju.** Ne trdi, da nekaj deluje, če si preveril samo sintakso. Če Matic prilepi izpis `docker compose logs`, diagnosticiraj iz njega.
8. Ne spreminjaj `scripts/deploy.sh` in `scripts/backup.sh` brez izrecne prošnje: od njiju je odvisna varnost podatkov (kopija pred vsako posodobitvijo, ustavitev, če NAS ni priklopljen).

## Posebnosti, ki jih ne pozabi

- **Paperless-ngx 3.x:** obvezna sta `PAPERLESS_SECRET_KEY` in `PAPERLESS_DBENGINE=postgresql`. Na NFS inotify ne deluje, zato `PAPERLESS_CONSUMER_POLLING_INTERVAL`. OCR je `slv+eng`.
- **Homepage 2.x:** `HOMEPAGE_ALLOWED_HOSTS` je obvezen (naslov z vrati). Vmesnik je v slovenščini (`language: sl`), a je preveden le približno polovica nizov.
- **Home Assistant (kontejner):** `network_mode: host`, vrata 8123 so zato neposredno na VM. Konfiguracija je v `data/homeassistant` in je v lasti root (HA teče kot root), zato jo `backup.sh` kopira z `docker compose exec` in ne z gostiteljskim `tar`. Tuya prijava je QR koda v uporabniškem vmesniku HA, v repozitoriju ni nobene skrivnosti. Integracija Tuya ne podpira platform *lock* in *remote* (IR daljinci). Za proxy mora v `configuration.yaml` biti `http: use_x_forwarded_for` in `trusted_proxies`.
- **Widget Home Assistant:** `fields` in `custom` ne delujeta skupaj; ko je `fields` nastavljen, `custom` nima učinka. `custom` dovoli največ 4 vnose.
- **Mealie:** integracija v HA zahteva Mealie 3.2.0 ali novejši, URL in API žeton.
- **Deploy na VM:** `cd /opt/home-apps && ./scripts/deploy.sh` (kopija baz in konfiguracije HA, `git pull --ff-only`, `docker compose pull`, `up -d`, preverjanje). Za samo `homepage/config/*.yaml` zadošča `git pull`.
