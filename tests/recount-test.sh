#!/usr/bin/env bash
# Test unitaire (donnees factices) : my_objects.py --recount doit compter les objets DDL
# dans les formats reellement produits par mysql (\G, --table, en-tetes du collecteur).
set -euo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
T="$(mktemp -d "${TMPDIR:-/tmp}/recount.XXXXXX")"; trap 'rm -rf "$T"' EXIT
mkdir -p "$T/ddl"
{ printf -- '-- BASE TABLE|s1|a\n*************************** 1. row ***************************\n       Table: a\nCreate Table: CREATE TABLE `a` (\n  `id` int\n)\n'
  printf -- '-- VIEW|s1|v\n*************************** 1. row ***************************\n                View: v\n          Create View: CREATE VIEW `v` AS select 1\n'; } | gzip > "$T/ddl/s1.ddl.sql.gz"
# sans en-tetes : \G seul
printf '*** 1. row ***\n       Table: b\nCreate Table: CREATE TABLE `b` (x int)\n*** 2. row ***\n       Table: c\nCreate Table: CREATE TABLE `c` (x int)\n' | gzip > "$T/ddl/s2.ddl.sql.gz"
# format --table
printf '+-------+-------------+\n| Table | Create Table |\n+-------+-------------+\n| d     | CREATE TABLE `d` (x int) |\n+-------+-------------+\n' | gzip > "$T/ddl/s3.ddl.sql.gz"
n=$(python3 "$HERE/my_objects.py" --host x --user x --output-dir "$T" --recount | python3 -c 'import json,sys;print(json.load(sys.stdin)["ddl"]["objets"])')
[[ "$n" == 5 ]] && echo "PASS recount ddl.objets=5" || { echo "FAIL ddl.objets=$n (attendu 5)"; exit 1; }
