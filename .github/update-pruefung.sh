#!/bin/bash
# Automatisch verwaltet durch repo-autoupdate.
# Installiert alle Pakete und laesst typecheck, test und build laufen.
# Zugangsdaten gibt es hier nicht. Der Build bekommt Platzhalter, Tests laufen zuerst ohne.
set -uo pipefail
root=$PWD; fail=0
export CI=1 NEXT_TELEMETRY_DISABLED=1
platz=(OPENAI_API_KEY=sk-platzhalter)
while read -r k; do
  case "$k" in NODE_ENV|CI|PORT|HOME|PATH|NEXT_RUNTIME|NEXT_TELEMETRY_DISABLED|VERCEL*|DEMO*) continue;; esac
  [ -n "${!k:-}" ] && continue
  case "$k" in
    *SUPABASE_URL|*_API_BASE) v=http://127.0.0.1:9;;
    *SITE_URL|*BASE_URL|*APP_URL|*_ORIGIN) v=https://example.com;;
    *RESEND_API_KEY) v=re_platzhalter;;
    *STRIPE_SECRET_KEY) v=sk_test_platzhalter;;
    *SANITY_DATASET) v=production;;
    *SUPABASE*KEY|*SECRET|*TOKEN|*API_KEY|*PASSWORD|*DATABASE_URL) v=platzhalterplatzhalterplatzhalter0000;;
    *) continue;;
  esac
  platz+=("$k=$v")
done < <(git ls-files '*.ts' '*.tsx' '*.js' '*.mjs' '*.py' | xargs grep -hoE "process\.env\.[A-Z][A-Z0-9_]+|environ(\.get\(|\[)[\"'][A-Z][A-Z0-9_]+" 2>/dev/null | grep -oE '[A-Z][A-Z0-9_]+$' | sort -u)
run() { echo "::group::$d: $*"; "$@"; local c=$?; echo "::endgroup::"; if [ $c -ne 0 ]; then echo "::error::$d: '$*' fehlgeschlagen"; fail=1; fi; return $c; }
has() { node -e 'process.exit((require("./package.json").scripts||{})[process.argv[1]]?0:1)' "$1"; }
# npm 10.9.9 lehnt manche Lockfiles ab, die 10.9.0 (Server) und 11 annehmen
installieren() {
  local v; for v in "" 10.9.0 11; do
    if [ -z "$v" ]; then npm ci --no-audit --no-fund; else npx -y "npm@$v" ci --no-audit --no-fund; fi && return 0
  done; return 1
}
found=0
while read -r lock; do
  d=$(dirname "$lock"); cd "$root/$d" || exit 1; [ -f package.json ] || continue; found=1
  case "$lock" in
    *pnpm-lock.yaml) pm=pnpm; corepack enable >/dev/null 2>&1; run pnpm install --frozen-lockfile || continue;;
    *) pm=npm; installieren || { echo "::error::$d: npm ci fehlgeschlagen"; fail=1; continue; };;
  esac
  for s in test build typecheck; do
    has $s || continue
    if [ $s = build ] && ! env "${platz[@]}" $pm run build; then
      # Manche Seiten brauchen echte Daten. Dann zaehlt: kompiliert der Code?
      if grep -q '"next"' package.json; then run env "${platz[@]}" npx next build --experimental-build-mode compile; else echo "::error::$d: build fehlgeschlagen"; fail=1; fi
    elif [ $s != build ]; then $pm run $s || run env "${platz[@]}" $pm run $s; fi
  done
done < <(git ls-files | grep -E '(^|/)(package-lock\.json|pnpm-lock\.yaml)$')
cd "$root"
if [ -f requirements.txt ] && [ -f app.py ]; then
  d=.; found=1; run pip install -q -r requirements.txt && run env "${platz[@]}" python -c 'import app'
fi
[ $found = 1 ] || { echo "::error::nichts zu pruefen"; fail=1; }
exit $fail
