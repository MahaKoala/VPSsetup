#!/usr/bin/env bash
# Nightly: dump Postgres (if running here), then restic backup of /srv/council and /etc, then prune.
# Needs RESTIC_REPOSITORY and RESTIC_PASSWORD (from /etc/default/council-backup, filled by council-secrets.sh from Bitwarden).
set -Eeuo pipefail
: "${RESTIC_REPOSITORY:?}" "${RESTIC_PASSWORD:?}"
DUMP_DIR=/srv/council/backups
install -d -m 700 "$DUMP_DIR"
if docker ps --format '{{.Names}}' 2>/dev/null | grep -q 'council-data-postgres'; then
    docker exec council-data-postgres-1 pg_dumpall -U postgres | gzip > "$DUMP_DIR/pg-$(date +%F).sql.gz"
    find "$DUMP_DIR" -name 'pg-*.sql.gz' -mtime +7 -delete
fi
restic snapshots >/dev/null 2>&1 || restic init
restic backup /srv/council /etc --exclude /srv/council/seats/*/work --tag nightly
restic forget --keep-daily 14 --keep-weekly 8 --keep-monthly 12 --prune
restic check --read-data-subset=2%
