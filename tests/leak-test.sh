#!/usr/bin/env bash
# =============================================================================
#  Leak detection tests — vérifie l'absence de fuites dans le code source
#  Usage: bash tests/leak-test.sh
#  Exit 0 = toutes les fuites sont fermées
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
PASS=0; FAIL=0

_green() { printf '\033[32m%s\033[0m' "$1"; }
_red()   { printf '\033[31m%s\033[0m' "$1"; }
_ok()    { PASS=$((PASS+1)); printf '  %s  %s\n' "$(_green PASS)" "$1"; }
_bad()   { FAIL=$((FAIL+1)); printf '  %s  %s\n' "$(_red FAIL)" "$1${2:+ -- $2}"; }
_info()  { printf '  \033[90m%s\033[0m\n' "$1"; }
_step()  { printf '\n\033[36m== %s\033[0m\n' "$1"; }

echo ""
echo "  Leak detection tests — myblitzaudit"
_info "Source : $SCRIPT_DIR"

# ===========================================================================
_step "Leak 1 — Textes de requêtes (DIGEST_TEXT)"

if grep -q 'DIGEST_TEXT' "$SCRIPT_DIR/my_stat_dump.sql" 2>/dev/null; then
  _bad "my_stat_dump.sql contient encore DIGEST_TEXT"
else
  _ok "my_stat_dump.sql: DIGEST_TEXT absent"
fi

if grep -r 'query_sample_text' "$SCRIPT_DIR" --include='*.sql' --include='*.py' --include='*.sh' --include='*.ps1' 2>/dev/null | grep -v '/dist/' | grep -v 'leak-test' | grep -q .; then
  _bad "query_sample_text trouvé dans le code"
else
  _ok "query_sample_text absent de tous les scripts"
fi

if grep -q "DIGEST_TEXT\|SQL_TEXT\|QUERY_SAMPLE_TEXT" "$SCRIPT_DIR/my_stat_dump.sql" 2>/dev/null; then
  _bad "stat_statements contient encore des textes de requêtes"
else
  _ok "stat_statements: métadonnées uniquement"
fi

# ===========================================================================
_step "Leak 2 — Schéma (commentaires, enum, CHECK, routines)"

if grep -q "'TABLE_COMMENT'" "$SCRIPT_DIR/my_catalog_dump.sql" 2>/dev/null; then
  _bad "my_catalog_dump.sql contient TABLE_COMMENT"
else
  _ok "my_catalog_dump.sql: TABLE_COMMENT absent"
fi

if grep -q "'COLUMN_COMMENT'" "$SCRIPT_DIR/my_catalog_dump.sql" 2>/dev/null; then
  _bad "my_catalog_dump.sql contient COLUMN_COMMENT"
else
  _ok "my_catalog_dump.sql: COLUMN_COMMENT absent"
fi

if grep -q "'COLUMN_TYPE',\s*COLUMN_TYPE" "$SCRIPT_DIR/my_catalog_dump.sql" 2>/dev/null; then
  _bad "my_catalog_dump.sql: COLUMN_TYPE non filtré (littéraux enum possibles)"
else
  _ok "my_catalog_dump.sql: COLUMN_TYPE filtré (CASE WHEN enum/set)"
fi

if grep -q "CHECK_CLAUSE" "$SCRIPT_DIR/my_catalog_dump.sql" 2>/dev/null; then
  _bad "my_catalog_dump.sql contient CHECK_CLAUSE"
else
  _ok "my_catalog_dump.sql: CHECK_CLAUSE absent"
fi

ROUTINE_HITS=$(grep -r "ROUTINE_DEFINITION" "$SCRIPT_DIR" --include='*.sql' --include='*.py' 2>/dev/null | grep -v '/dist/' | grep -v 'leak-test' | grep -v 'CHECK_CONSTRAINTS' | grep -v 'information_schema.ROUTINES' | grep -v ':.*--' || true)
if echo "$ROUTINE_HITS" | grep -q .; then
  _bad "ROUTINE_DEFINITION référencé dans une requête: $ROUTINE_HITS"
else
  _ok "ROUTINE_DEFINITION absent des SELECT (commentaires seuls)"
fi

if grep -q "'column_comment'" "$SCRIPT_DIR/my_objects.py" 2>/dev/null; then
  _bad "my_objects.py contient column_comment"
else
  _ok "my_objects.py: column_comment absent"
fi

if grep -q "'table_comment'" "$SCRIPT_DIR/my_objects.py" 2>/dev/null; then
  _bad "my_objects.py contient table_comment"
else
  _ok "my_objects.py: table_comment absent"
fi

if grep -q "'check_clause'" "$SCRIPT_DIR/my_objects.py" 2>/dev/null; then
  _bad "my_objects.py contient check_clause"
else
  _ok "my_objects.py: check_clause absent"
fi

# ===========================================================================
_step "Leak 3 — Rôles / privilèges"

if grep -q "'User',.*User" "$SCRIPT_DIR/my_global_dump.sql" 2>/dev/null; then
  _bad "my_global_dump.sql: User/Host individuels encore présents"
else
  _ok "my_global_dump.sql: users agrégé (User/Host nominatifs absents)"
fi

if grep -q "'USER', USER" "$SCRIPT_DIR/my_global_dump.sql" 2>/dev/null; then
  _bad "my_global_dump.sql: global_grants avec USER/HOST nominatifs"
else
  _ok "my_global_dump.sql: global_grants agrégé"
fi

if grep -q "'FROM_USER'" "$SCRIPT_DIR/my_global_dump.sql" 2>/dev/null; then
  _bad "my_global_dump.sql: role_edges avec FROM_USER/TO_USER nominatifs"
else
  _ok "my_global_dump.sql: role_edges agrégé"
fi

if grep -q "'details'" "$SCRIPT_DIR/my_objects.py" 2>/dev/null; then
  _bad "my_objects.py: details individuels encore dans agreger_comptes"
else
  _ok "my_objects.py: agreger_comptes sans détails nominatifs"
fi

if grep -q "'grantee'" "$SCRIPT_DIR/my_objects.py" 2>/dev/null; then
  _bad "my_objects.py: grantee dans les requêtes de privilèges"
else
  _ok "my_objects.py: privilèges agrégés (grantee absent)"
fi

if grep -q "'from_user'" "$SCRIPT_DIR/my_objects.py" 2>/dev/null; then
  _bad "my_objects.py: from_user dans role_edges"
else
  _ok "my_objects.py: role_edges agrégé (count)"
fi

# ===========================================================================
_step "Leak 4 — Slow log"

SLOW_READERS=$(grep -rl "slow_query_log_file\|slow\.log\|slowlog\|slow-log" "$SCRIPT_DIR" \
  --include='*.sh' --include='*.ps1' --include='*.py' 2>/dev/null || true)
SLOW_READERS=$(echo "$SLOW_READERS" | grep -v '/dist/' | grep -v 'my_global_dump.sql' | grep -v 'leak-test' || true)
SLOW_READERS=$(echo "$SLOW_READERS" | grep -v '^[[:space:]]*$' || true)
if echo "$SLOW_READERS" | grep -q .; then
  _bad "Le collecteur lit le fichier slow log: $SLOW_READERS"
else
  _ok "Aucune lecture directe du fichier slow log (variables seules)"
fi

if grep -q "SQL_TEXT\|QUERY_SAMPLE_TEXT\|events_statements_history" "$SCRIPT_DIR/my_stat_dump.sql" 2>/dev/null; then
  _bad "my_stat_dump.sql lit des textes de requêtes bruts"
else
  _ok "my_stat_dump.sql: pas de textes de requêtes bruts"
fi

# ===========================================================================
_step "Résultat"
printf '  %d passed, %d failed\n' "$PASS" "$FAIL"

if (( FAIL > 0 )); then
  printf '\n\033[31mLEAK-TEST: ÉCHEC\033[0m\n'
  exit 1
fi
printf '\n\033[32mLEAK-TEST: OK — toutes les fuites sont fermées\033[0m\n'
