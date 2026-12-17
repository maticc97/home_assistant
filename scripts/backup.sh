#!/usr/bin/env bash
# Nočna kopija baz in lokalnih podatkov na Synology.
# Dokumenti Paperlessa so že na NAS-u, zato tukaj nista potrebna.
#
# Cron (kot uporabnik, ki zaganja docker):
#   0 3 * * * /opt/home-apps/scripts/backup.sh >> $HOME/home-apps-backup.log 2>&1
set -euo pipefail

cd "$(dirname "$0")/.."
set -a
# shellcheck disable=SC1091
source .env
set +a

: "${NAS_MOUNT:?NAS_MOUNT ni nastavljen v .env}"
if ! mountpoint -q "$NAS_MOUNT"; then
  echo "$(date -Is) NAS ni priklopljen na $NAS_MOUNT, kopija preskočena" >&2
  exit 1
fi

DEST="$NAS_MOUNT/backup/$(date +%F)"
mkdir -p "$DEST"

docker compose exec -T mealie-db pg_dump -U mealie mealie | gzip > "$DEST/mealie.sql.gz"
docker compose exec -T paperless-db pg_dump -U paperless paperless | gzip > "$DEST/paperless.sql.gz"
tar -C data -czf "$DEST/mealie-data.tgz" mealie
tar -C data -czf "$DEST/paperless-data.tgz" paperless
tar -czf "$DEST/config.tgz" docker-compose.yml .env.example homepage/config

# Home Assistant: konfiguracija in prijava v Tuya, brez zgodovine senzorjev (zbirka
# home-assistant_v2.db) in dnevnikov. HA teče kot root, zato kopijo naredi kontejner sam.
# Če HA ne teče, se kopija samo preskoči z opozorilom: posodobitev zaradi tega ne obstane.
if docker compose exec -T homeassistant tar -czf - -C /config \
  --exclude='*home-assistant_v2.db*' --exclude='*.log*' . > "$DEST/homeassistant-config.tgz" \
  && [[ -s "$DEST/homeassistant-config.tgz" ]]; then
  :
else
  echo "$(date -Is) kopija Home Assistanta ni uspela (kontejner ne teče?)" >&2
  rm -f "$DEST/homeassistant-config.tgz"
fi

# Obdrži zadnjih 30 dni
find "$NAS_MOUNT/backup" -mindepth 1 -maxdepth 1 -type d -mtime +30 -print0 | xargs -0 -r rm -rf --

echo "$(date -Is) kopija končana: $DEST"
