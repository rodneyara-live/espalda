#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "${SCRIPT_DIR}")"
LOG_FILE="${PROJECT_DIR}/backup.log"
FILTERS="${PROJECT_DIR}/config/backup-filters.txt"
BUNDLE_DIR_NAME="_git_bundles"

SOURCE="${SOURCE:-/home/rodneyr/BackBlaze}"
REMOTE="${REMOTE:-b2remote}"
BUCKET="${BUCKET:-espalda-backup}"
DEST="${REMOTE}:${BUCKET}"

DRY_RUN=false
SUFFIX=""
if [[ "${1:-}" == "--dry-run" ]]; then
    DRY_RUN=true
    SUFFIX=" (dry-run)"
fi

log() {
    echo "$(date '+%Y-%m-%d %H:%M:%S') $*" >> "${LOG_FILE}"
}

log "[INICIO] Backup espalda${SUFFIX}"

if ! command -v rclone &>/dev/null; then
    log "[ERROR] rclone no encontrado"
    exit 1
fi

if [ ! -d "${SOURCE}" ]; then
    log "[ERROR] Directorio origen no existe: ${SOURCE}"
    exit 1
fi

if [ ! -f "${FILTERS}" ]; then
    log "[ERROR] No existe el archivo de filtros: ${FILTERS}"
    exit 1
fi

if ! rclone listremotes 2>/dev/null | grep -q "^${REMOTE}:$"; then
    log "[ERROR] Remote '${REMOTE}' no configurado"
    exit 1
fi

# ---------------------------------------------------------------------------
# Bundles Git: el objeto .git no se sube, pero no se pierde historia.
# - Repos con remoto y al día: el historial está en GitHub; no se genera bundle.
# - Repos sin remoto (Growth, webs): bundle completo de todos los refs.
# - Repos con commits sin publicar: bundle incremental de @{u}..HEAD.
# Los bundles se guardan en _git_bundles/ y sí se respaldan.
# ---------------------------------------------------------------------------
BUNDLE_DIR="${SOURCE}/${BUNDLE_DIR_NAME}"
mkdir -p "${BUNDLE_DIR}"

if command -v git &>/dev/null; then
    while IFS= read -r -d '' gitdir; do
        repo="$(dirname "${gitdir}")"
        rel="${repo#"${SOURCE}"/}"
        slug="${rel//\//__}"
        head="$(git -C "${repo}" rev-parse HEAD 2>/dev/null || true)"
        [ -n "${head}" ] || continue

        bundle="${BUNDLE_DIR}/${slug}.bundle"
        stamp="${BUNDLE_DIR}/${slug}.head"
        upstream="$(git -C "${repo}" rev-parse --abbrev-ref --symbolic-full-name '@{u}' 2>/dev/null || true)"
        ahead=0
        if [ -n "${upstream}" ]; then
            ahead="$(git -C "${repo}" rev-list --count '@{u}..HEAD' 2>/dev/null || echo 0)"
        fi

        # Con remoto, sin upstream o al día: no hace falta bundle.
        if [ -n "${upstream}" ] && [ "${ahead}" = "0" ]; then
            continue
        fi

        if [ -f "${bundle}" ] && [ -f "${stamp}" ] && [ "$(cat "${stamp}")" = "${head}" ]; then
            continue
        fi

        log "[GIT] Generando bundle: ${rel} (upstream=${upstream:-ninguno}, ahead=${ahead})"
        if [ -n "${upstream}" ]; then
            if ! git -C "${repo}" bundle create "${bundle}" '@{u}..HEAD' >/dev/null 2>&1; then
                git -C "${repo}" bundle create "${bundle}" --all >/dev/null
            fi
        else
            git -C "${repo}" bundle create "${bundle}" --all >/dev/null
        fi
        echo "${head}" > "${stamp}"
    done < <(find "${SOURCE}" -type d -name .git -prune -print0)
else
    log "[AVISO] git no disponible: no se generan bundles de repos locales."
fi

# ---------------------------------------------------------------------------
# Sincronización
# ---------------------------------------------------------------------------
RCLONE_ARGS=(
    sync "${SOURCE}" "${DEST}"
    --filter-from="${FILTERS}"
    --transfers=16
    --checkers=8
    --fast-list
    --log-level=INFO
    --log-file="${LOG_FILE}"
    --stats=30s
    --stats-log-level=INFO
)
if [ "${DRY_RUN}" = true ]; then
    RCLONE_ARGS+=(--dry-run)
fi

set +e
rclone "${RCLONE_ARGS[@]}"
EXIT_CODE=$?
set -e

if [ ${EXIT_CODE} -eq 0 ]; then
    log "[OK] Backup completado exitosamente${SUFFIX}"
else
    log "[ERROR] rclone terminó con código ${EXIT_CODE}"
fi

log "[FIN] Backup espalda"
exit ${EXIT_CODE}
