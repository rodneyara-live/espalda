# espalda - Backup a Backblaze B2 con rclone

Respaldo automatizado de `/home/rodneyr/BackBlaze` a Backblaze B2 usando rclone y systemd timers.

## Requisitos

- Ubuntu 24.04+ (systemd 259+)
- Cuenta en [Backblaze B2](https://www.backblaze.com/b2/cloud-storage.html)
- Application Key con permisos `b2:read-and-write`

## Inicio rápido

```bash
# 1. Instalar rclone
./scripts/install-rclone.sh

# 2. Configurar remote B2 (necesitas Application Key ID + Key)
./scripts/setup-b2.sh

# 3. Upload inicial (≈22 GiB: ~8,1 GiB estudio + ~13,8 GiB WIP)
./scripts/sync-backup.sh

# 4. Instalar systemd timer para sync diario
sudo cp systemd/backup-espalda.service /etc/systemd/system/
sudo cp systemd/backup-espalda.timer /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now backup-espalda.timer

# 5. Verificar integridad
./scripts/verify-backup.sh
```

## Estructura

```
espalda/
├── scripts/
│   ├── install-rclone.sh        # Instala rclone via apt
│   ├── setup-b2.sh              # Configura remote B2 en rclone
│   ├── sync-backup.sh           # Script de sincronización
│   └── verify-backup.sh         # Verifica integridad del backup
├── config/
│   ├── backup-filters.txt       # Qué se respalda y qué se excluye
│   ├── sources.conf             # Fuentes: BackBlaze y WIP
│   └── rclone.conf.example      # Ejemplo de configuración
├── systemd/
│   ├── backup-espalda.service   # Servicio systemd
│   └── backup-espalda.timer     # Timer diario
└── docs/
    └── procedimiento.md         # Guía detallada paso a paso
```

## Si ya existe un backup viejo

El bucket anterior puede contener `.git/`, Godot y cachés que hoy están excluidos. `rclone sync` **no borra** en destino los archivos excluidos por filtros (salvo que se use `--delete-excluded`). Para no mezclar:

1. **Recomendado:** usar un bucket nuevo para el esquema filtrado:
   ```bash
   BUCKET=espalda-backup-v2 ./scripts/sync-backup.sh
   BUCKET=espalda-backup-v2 ./scripts/verify-backup.sh
   ```
   Cuando el nuevo backup esté verificado, retirar el bucket viejo con calma.
2. **Limpieza controlada:** una corrida puntual con `--delete-excluded` sobre el bucket viejo, solo después de verificar el nuevo. No es automático.

## Qué se respalda y qué no

Fuentes: `/home/rodneyr/BackBlaze` (contenedor del estudio en `Ram Creek Studio`) y `/home/rodneyr/WIP` (trabajo en proceso, bajo `WIP/` en el bucket). El timer de systemd corre una vez al día de forma silenciosa. Los filtros viven en [`config/backup-filters.txt`](config/backup-filters.txt) y los comparten `sync-backup.sh` y `verify-backup.sh`.

**Se respalda:**
- Código, documentación, GDD, producción y herramientas del estudio.
- El WIP completo (`06`, `07`, `08`, `99`) bajo `WIP/` en el bucket.
- `05 Masters` (activos maestros del producto, fuera de Git).
- `.github/`, `.agents/`, `.gitignore` y demás contenido de proyecto.
- Bundles Git de repos locales o con commits sin publicar (`_git_bundles/`).

**No se respalda:**
- `.git/`: el historial de los repos con remoto vive en GitHub. Para repos locales (Growth, webs) o commits sin publicar, el script genera un bundle en `_git_bundles/`.
- `.env`, `*.pem`, `*.key`, `*.p12`, `*.pfx` y `rclone.conf`: credenciales.
- `.godot/`, `.tools/` (incluido el binario de Godot), `builds/`, `__pycache__/`, `node_modules/`, `.cache/`, `.claude/`, `.codex/`, `.config/`, `.aws/`, `.obsidian/`: caché, dependencias o configuración local reconstruible.
- Logs, temporales y archivos de sistema.

El backup resultante ronda los **22 GiB**: ~8,1 GiB del estudio (sin `.git`, Godot ni cachés) y ~13,8 GiB del WIP (los 17 GB en disco incluyen cachés y logs excluidos). `verify-backup.sh` compara solo lo incluido por los filtros y recorre ambas fuentes.

## Comandos útiles

```bash
# Ver estado del timer
systemctl status backup-espalda.timer

# Ver último log del backup
journalctl -u backup-espalda.service --since today

# Ejecutar backup manualmente
sudo systemctl start backup-espalda.service

# Verificar integridad
./scripts/verify-backup.sh

# Listar archivos en B2
rclone ls b2remote:espalda-backup
```

## Ejecución on-demand

Para correr un backup manualmente en cualquier momento (sin esperar al timer diario):

```bash
cd ~/Code-Projects/espalda   # ubicarte en el proyecto
./scripts/sync-backup.sh     # correr el backup
./scripts/sync-backup.sh --dry-run   # ver qué haría, sin subir ni borrar
```

Es útil saber que este proyecto **no usa entorno virtual**; los scripts requieren solo `rclone` y `git` instalados en el sistema (ver [Inicio rápido](#inicio-rápido)).

Otros comandos útiles on-demand:

```bash
./scripts/verify-backup.sh          # verificar integridad del backup
sudo systemctl start backup-espalda.service   # correr el sync como lo hace el timer
```

## Documentación

Ver [docs/procedimiento.md](docs/procedimiento.md) para la guía completa paso a paso.

## Seguridad

- `config/rclone.conf` contiene credenciales y está excluido del repo via `.gitignore`
- El timer usa `Nice=19` y `IOSchedulingClass=idle` para no afectar rendimiento del sistema
- Se recomienda crear una Application Key dedicada (no la master key)
