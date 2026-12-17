#!/usr/bin/env bash
# Posodobi VM na zadnje stanje iz Gita: kopija baz, git pull, docker compose pull in up.
#
#   ./scripts/deploy.sh            samo če so v Gitu nove spremembe
#   ./scripts/deploy.sh --force    vedno (tudi za nove manjše verzije Postgresa in Redisa)
#   SKIP_BACKUP=1 ./scripts/deploy.sh   brez kopije baz (samo v sili)
set -euo pipefail

cd "$(dirname "$0")/.."

FORCE=0
[[ "${1:-}" == "--force" ]] && FORCE=1

log() { echo "$(date -Is) $*"; }

if [[ -n "$(git status --porcelain --untracked-files=no)" ]]; then
  log "V mapi so lokalne neshranjene spremembe. Naredi commit ali git stash." >&2
  exit 1
fi

git fetch --quiet origin main
if [[ "$(git rev-parse HEAD)" == "$(git rev-parse origin/main)" && $FORCE -eq 0 ]]; then
  log "Ni novih sprememb."
  exit 0
fi

log "Spremembe, ki pridejo:"
git --no-pager log --oneline HEAD..origin/main || true

if [[ "${SKIP_BACKUP:-0}" != "1" ]]; then
  log "Kopija baz pred posodobitvijo ..."
  ./scripts/backup.sh
fi

git pull --ff-only --quiet origin main
docker compose pull --quiet
docker compose up -d --remove-orphans
docker image prune -f > /dev/null

log "Čakam 20 s in preverjam servise ..."
sleep 20
bad="$(docker compose ps --all --status exited --status restarting --status dead --format '{{.Service}}' || true)"
if [[ -n "$bad" ]]; then
  log "Ti servisi ne delajo: $bad" >&2
  docker compose ps >&2
  exit 1
fi
docker compose ps
log "Posodobitev končana."
