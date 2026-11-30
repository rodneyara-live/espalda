#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "${SCRIPT_DIR}")"
FILTERS="${PROJECT_DIR}/config/backup-filters.txt"

SOURCE="${SOURCE:-/home/rodneyr/BackBlaze}"
REMOTE="${REMOTE:-b2remote}"
BUCKET="${BUCKET:-espalda-backup}"
DEST="${REMOTE}:${BUCKET}"

echo "=== Verificación de backup espalda ==="
echo "Fecha: $(date)"
echo ""

if ! command -v rclone &>/dev/null; then
    echo "ERROR: rclone no encontrado"
    exit 1
fi

if [ ! -f "${FILTERS}" ]; then
    echo "ERROR: no existe el archivo de filtros: ${FILTERS}"
    exit 1
fi

echo "Comparando origen y destino (solo lo incluido por los filtros)..."
echo "  Origen:  ${SOURCE}"
echo "  Destino: ${DEST}"
echo "  Filtros: ${FILTERS}"
echo ""

set +e
rclone check "${SOURCE}" "${DEST}" \
    --one-way \
    --filter-from="${FILTERS}" \
    --transfers=8 \
    --checkers=8 \
    --fast-list \
    --checksum
EXIT_CODE=$?
set -e

echo ""
if [ ${EXIT_CODE} -eq 0 ]; then
    echo "Backup verificado: origen y destino coinciden en los archivos incluidos."
else
    echo "Diferencias encontradas. Ejecuta sync-backup.sh para sincronizar."
fi

exit ${EXIT_CODE}
