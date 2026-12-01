#!/usr/bin/env bash
# Roda os testes SQL num Postgres temporário (precisa de postgresql 15+ instalado).
set -euo pipefail
cd "$(dirname "$0")"
PGBIN="$(ls -d /usr/lib/postgresql/*/bin | sort -V | tail -1)"
DIR="$(mktemp -d)"; chmod 700 "$DIR"
if [ "$(id -u)" = 0 ]; then
  chown postgres "$DIR"; RUN="su postgres -c"
else RUN="bash -c"; fi
$RUN "$PGBIN/initdb -D $DIR/data -A trust >/dev/null"
$RUN "$PGBIN/pg_ctl -D $DIR/data -o '-p 54399 -k $DIR' -l $DIR/log -w start >/dev/null"
trap "$RUN '$PGBIN/pg_ctl -D $DIR/data -m immediate stop >/dev/null' || true; rm -rf $DIR" EXIT
P="psql -h $DIR -p 54399 -U postgres -v ON_ERROR_STOP=1 -q"
if [ "$(id -u)" = 0 ]; then P="su postgres -c \"$P"; SUF='"'; else SUF=''; fi
run() { eval "$P -d $1 -f $2 $SUF"; }
eval "$P -c 'create database t' $SUF"
run t 00_stub_supabase.sql
run t ../schema.sql
run t 01_grants.sql
run t ../migrations/20261130_modulo_queda.sql
run t ../migrations/20261201_cadastro.sql
run t ../migrations/20261202_telas.sql
run t ../migrations/20261203_rotina_areas_relatorio.sql
run t ../migrations/20261204_agenda_relogio.sql
run t ../migrations/20261205_tempo_fora_da_area.sql
run t 02_modulo_queda_test.sql 2>&1
run t 03_cadastro_test.sql 2>&1
run t 04_telas_test.sql 2>&1
run t 05_rotina_areas_test.sql 2>&1
run t 06_agenda_test.sql 2>&1
run t 07_tempo_fora_test.sql 2>&1
