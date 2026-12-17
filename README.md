# Domači portal

Skupna aplikacija za naju z ženo: vstopna stran (Homepage), recepti in nakupovalni seznam (Mealie), računi in dokumenti (Paperless-ngx) ter Home Assistant, ki potegne naprave iz aplikacije Smart Life. Vse je v Docker Composeu za en VM, dokumenti so na Synologyju.

**Vsa navodila (postavitev, Home Assistant in Smart Life, posodabljanje, delo s Claudom): [NAVODILA.md](NAVODILA.md).**

| Servis | Vrata | Namen |
|---|---|---|
| Homepage | 3000 | vstopna stran v slovenščini |
| Home Assistant | 8123 | luči in senzorji iz Smart Life (Tuya) |
| Mealie | 9925 | recepti, nakupovalni seznam, načrt obrokov |
| Paperless-ngx | 8000 | računi, pogodbe, garancije |

## Hitri ukazi (na VM, v `/opt/home-apps`)

```bash
docker compose ps                      # stanje servisov
docker compose logs --tail 100 mealie  # dnevnik enega servisa
./scripts/deploy.sh                    # posodobi na zadnje stanje iz Gita (naredi kopijo baz)
./scripts/backup.sh                    # ročna kopija baz in konfiguracije HA na NAS
./scripts/check.sh                     # preveri datoteke (compose, YAML, skripte)
```

## Kaj je v repozitoriju

| Pot | Kaj |
|---|---|
| `docker-compose.yml` | servisi, verzije pripete |
| `.env.example` | seznam nastavitev (pravi `.env` je samo na VM, ni v Gitu) |
| `homepage/config/` | ploščice, widgeti in videz portala |
| `ha/dashboard-snippet.yaml` | kartice za Home Assistant |
| `scripts/` | `deploy.sh`, `backup.sh`, `check.sh` |
| `.github/` | Dependabot (predlogi novih verzij) in samodejno preverjanje PR-jev |
| `CLAUDE.md` | navodila za Claudea, ko delaš z njim na repozitoriju |
