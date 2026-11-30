#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "${SCRIPT_DIR}")"
FILTERS="${PROJECT_DIR}/config/backup-filters.txt"
SOURCES_FILE="${PROJECT_DIR}/config/sources.conf"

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

if [ ! -f "${SOURCES_FILE}" ]; then
    echo "ERROR: no existe el archivo de fuentes: ${SOURCES_FILE}"
    exit 1
fi

echo "Comparando origen y destino (solo lo incluido por los filtros)..."
echo "  Destino: ${DEST}"
echo "  Filtros: ${FILTERS}"
echo ""

OVERALL=0
while IFS='|' read -r src sub || [ -n "${src:-}" ]; do
    src="${src%$'\r'}"
    sub="${sub:-}"
    sub="${sub%$'\r'}"
    [ -n "${src}" ] || continue
    case "${src}" in \#*) continue ;; esac

    if [ ! -d "${src}" ]; then
        echo "ERROR: directorio origen no existe: ${src}"
        OVERALL=1
        continue
    fi

    dest="${DEST}"
    if [ -n "${sub}" ]; then
        dest="${DEST}/${sub}"
    fi

    echo "--- ${src} -> ${dest}"
    set +e
    rclone check "${src}" "${dest}" \
        --one-way \
        --filter-from="${FILTERS}" \
        --transfers=8 \
        --checkers=8 \
        --fast-list \
        --checksum
    EXIT_CODE=$?
    set -e

    if [ ${EXIT_CODE} -eq 0 ]; then
        echo "OK: ${src} coincide con ${dest}"
    else
        echo "DIFERENCIAS: ${src} contra ${dest}"
        OVERALL=1
    fi
    echo ""
done < "${SOURCES_FILE}"

if [ ${OVERALL} -eq 0 ]; then
    echo "Backup verificado: todas las fuentes incluidas coinciden."
else
    echo "Hay diferencias. Ejecuta sync-backup.sh para sincronizar."
fi

exit ${OVERALL}
