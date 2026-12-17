#!/usr/bin/env bash
# Preveri paket brez zagona servisov: compose, YAML, skladnost Homepage in bash skripte.
# Teče na računalniku, v Claude Code in v GitHub Actions (na vsakem pull requestu).
#
#   ./scripts/check.sh
#
# Potrebuje: docker compose, python3 s paketom PyYAML (pip install pyyaml).
set -euo pipefail

cd "$(dirname "$0")/.."

fail=0
ok()  { echo "  ok    $*"; }
bad() { echo "  NAPAKA $*" >&2; fail=1; }

echo "1) docker compose (z vrednostmi iz .env.example)"
if docker compose --env-file .env.example config -q 2>/tmp/check-compose.err; then
  ok "docker-compose.yml je veljaven"
else
  bad "docker compose config:"; cat /tmp/check-compose.err >&2
fi
rm -f /tmp/check-compose.err

echo "2) YAML in skladnost Homepage"
if python3 - <<'PY'
import glob, re, sys
try:
    import yaml
except ImportError:
    sys.exit("PyYAML manjka. Namesti: pip install pyyaml")

errors = []
files = sorted(glob.glob("homepage/config/*.yaml")) + sorted(glob.glob("ha/*.yaml")) + [".github/dependabot.yml"] + sorted(glob.glob(".github/workflows/*.yml")) + ["docker-compose.yml"]
docs = {}
for f in files:
    try:
        docs[f] = list(yaml.safe_load_all(open(f, encoding="utf-8")))
        print(f"  ok    {f}")
    except Exception as e:
        errors.append(f"{f}: {e}")

# Skupine v services.yaml morajo biti tudi v layout v settings.yaml (in obratno)
try:
    services = docs["homepage/config/services.yaml"][0] or []
    groups = [list(g)[0] for g in services]
    layout = list((docs["homepage/config/settings.yaml"][0] or {}).get("layout", {}))
    for g in groups:
        if g not in layout:
            errors.append(f"skupine '{g}' (services.yaml) ni v layout v settings.yaml")
    for g in layout:
        if g not in groups:
            errors.append(f"layout '{g}' (settings.yaml) nima ploščic v services.yaml")
except KeyError:
    pass

# Vsak {{HOMEPAGE_VAR_X}} v nastavitvah Homepage mora biti podan v docker-compose.yml
used = set()
for f in glob.glob("homepage/config/*.yaml"):
    used |= set(re.findall(r"HOMEPAGE_VAR_[A-Z0-9_]+", open(f, encoding="utf-8").read()))
compose = open("docker-compose.yml", encoding="utf-8").read()
for v in sorted(used):
    if not re.search(rf"^\s*{v}:", compose, re.M):
        errors.append(f"{v} se uporablja v homepage/config, a ni v environment v docker-compose.yml")

# Verzije morajo biti pripete
for m in re.finditer(r"^\s*image:\s*(\S+)", compose, re.M):
    img = m.group(1)
    if ":" not in img.split("/")[-1] or img.endswith(":latest"):
        errors.append(f"slika '{img}' nima pripete verzije")

if errors:
    for e in errors:
        print("  NAPAKA", e, file=sys.stderr)
    sys.exit(1)
print("  ok    skupine, HOMEPAGE_VAR_* in verzije slik so skladni")
PY
then :; else fail=1; fi

echo "3) bash skripte"
for s in scripts/*.sh; do
  if bash -n "$s"; then ok "$s"; else bad "$s"; fi
done

if [[ $fail -ne 0 ]]; then
  echo "Preverjanje ni uspelo." >&2
  exit 1
fi
echo "Vse je v redu."
