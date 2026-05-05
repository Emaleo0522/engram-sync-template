# engram-sync-template

Plantilla pública para sincronizar tu memoria persistente de **[Engram](https://github.com/Gentleman-Programming/engram)** entre múltiples máquinas (PC de trabajo ↔ portátil ↔ servidor) usando un repositorio Git **privado** propio.

> Este repo NO contiene memorias reales. Es la estructura base + documentación. Cada usuario crea su propio repo privado a partir de este template y mantiene allí sus chunks.

---

## Tabla de contenido

1. [¿Qué es Engram?](#qué-es-engram)
2. [¿Qué es engram-sync?](#qué-es-engram-sync)
3. [Cómo funciona internamente](#cómo-funciona-internamente)
4. [Instalación](#instalación)
5. [Setup del repo de sync (paso a paso)](#setup-del-repo-de-sync-paso-a-paso)
6. [Uso diario](#uso-diario)
7. [Scripts incluidos](#scripts-incluidos)
8. [Troubleshooting](#troubleshooting)
9. [Buenas prácticas](#buenas-prácticas)

---

## ¿Qué es Engram?

**Engram** es un sistema de memoria persistente para agentes de IA (Claude Code, OpenCode, Gemini CLI, Codex). Guarda decisiones, contexto de proyectos, soluciones a bugs y resúmenes de sesión en una base de datos local SQLite con FTS5, accesible vía:

- **CLI** (`engram search`, `engram save`, `engram stats`)
- **MCP server** (`engram mcp --tools=agent`) — el agente lo invoca como herramientas
- **HTTP API** (`engram serve`)
- **TUI** interactiva (`engram tui`)

Repo upstream: <https://github.com/Gentleman-Programming/engram>

**Data dir** por defecto: `~/.engram/`
- `engram.db` — SQLite con todas las memorias indexadas
- `chunks/*.jsonl.gz` — snapshots comprimidos exportados (el "diff" sincronizable)
- `manifest.json` — índice de chunks con metadata

---

## ¿Qué es engram-sync?

Engram es **local por defecto** — tu DB vive en `~/.engram/engram.db` en una sola máquina. Si trabajás en varias PCs, perdés contexto al cambiar.

`engram-sync` resuelve esto usando el **subcomando `engram sync`** (incremental, comprimido) + un **repo Git privado** como transporte:

```
PC-A  ──[engram sync]──>  chunks/*.jsonl.gz  ──[git push]──>  GitHub (privado)
                                                                   │
PC-B  <──[engram sync --import]──  chunks/*.jsonl.gz  <──[git pull]──┘
```

- Cada `engram sync` exporta **solo memorias nuevas** desde el último export
- Los chunks son **inmutables y append-only** → nunca hay merge conflicts en `chunks/`
- El `manifest.json` lista todos los chunks; sí puede tener conflictos triviales (resolver tomando ambos lados)
- `engram.db` (SQLite) **NUNCA se sube** — se reconstruye con `--import`

---

## Cómo funciona internamente

### Flujo de export

```
~/.engram/engram.db
       │
       │  engram sync                       (lee memorias nuevas desde último marker)
       ▼
~/.engram/chunks/{hash}.jsonl.gz             (chunk inmutable, comprimido)
~/.engram/manifest.json                      (registra el nuevo chunk)
       │
       │  cp + git add + commit + push
       ▼
   GitHub (repo privado)
```

### Flujo de import

```
   GitHub (repo privado)
       │
       │  git pull
       ▼
.engram/chunks/{hash}.jsonl.gz               (en el repo clonado)
.engram/manifest.json
       │
       │  cp a ~/.engram/
       ▼
~/.engram/chunks/                            (chunks nuevos disponibles)
       │
       │  engram sync --import               (lee chunks no aplicados, los carga en SQLite)
       ▼
~/.engram/engram.db                          (DB actualizada)
```

### ¿Por qué chunks y no la DB directa?

| Problema con subir `engram.db` | Solución con chunks |
|--------------------------------|--------------------|
| SQLite es binario → diff inútil, conflicts irresolubles | JSONL+gzip incremental, append-only, sin conflicts |
| Toda la DB se reescribe en cada commit → repo crece linealmente con cada sync | Cada chunk es nuevo y pequeño (~KB-MB), historial Git compacto |
| WAL/SHM files corruptos al copiar con DB abierta | Chunks se generan offline y atómicamente |
| Sin trazabilidad de qué memoria llegó cuándo | `manifest.json` registra fecha, autor (PC), conteo |

---

## Instalación

### 1. Instalar Engram

Engram es un binario Go agent-agnostic. Tres opciones:

**Opción A — Build desde source (recomendado)**
```bash
git clone https://github.com/Gentleman-Programming/engram.git
cd engram
go build -o engram ./cmd/engram
sudo mv engram /usr/local/bin/    # o ~/go/bin si tenés GOPATH/bin en PATH
engram version
```

**Opción B — `go install`**
```bash
go install github.com/Gentleman-Programming/engram/cmd/engram@latest
# binario queda en $(go env GOPATH)/bin/engram
```

**Opción C — Releases pre-compilados**
Ver <https://github.com/Gentleman-Programming/engram/releases> si hay binarios para tu OS.

### 2. Configurar el agente (Claude Code, OpenCode, etc.)

```bash
engram setup claude-code     # añade el MCP server al config de Claude Code
# alternativas: opencode | gemini-cli | codex
```

O manualmente, agregá a la config MCP de tu agente:

```json
{
  "mcp": {
    "engram": {
      "type": "stdio",
      "command": "engram",
      "args": ["mcp", "--tools=agent"]
    }
  }
}
```

### 3. Verificar instalación

```bash
engram stats
# Debería mostrar 0 memorias (DB recién creada en ~/.engram/engram.db)
```

---

## Setup del repo de sync (paso a paso)

### En tu primera PC (la que ya tiene memorias)

**1. Crear tu propio repo privado a partir de este template**

Vía GitHub web: en <https://github.com/Emaleo0522/engram-sync-template> click en **"Use this template" → "Create a new repository"** → marcá **Private** → nombre sugerido: `engram-sync-{tu-usuario}`.

Vía CLI:
```bash
gh repo create engram-sync-myname \
  --template Emaleo0522/engram-sync-template \
  --private \
  --clone

cd engram-sync-myname
```

**2. Exportar tu memoria actual y hacer el primer push**

```bash
# Exportar TODAS las memorias existentes como un chunk inicial
engram sync --all

# Copiar chunks y manifest al repo
cp ~/.engram/chunks/*.jsonl.gz .engram/chunks/
cp ~/.engram/manifest.json .engram/manifest.json

git add .engram/
git commit -m "initial sync from PC-A"
git push
```

### En tu segunda PC

**1. Clonar TU repo (no el template)**

```bash
gh repo clone TU-USUARIO/engram-sync-myname ~/engram-sync
cd ~/engram-sync
```

**2. Importar las memorias**

```bash
# Asegurate de que ~/.engram/chunks/ existe
mkdir -p ~/.engram/chunks

# Copiar chunks desde el repo a engram local
cp .engram/chunks/*.jsonl.gz ~/.engram/chunks/
cp .engram/manifest.json ~/.engram/manifest.json

# Importar a la DB local
engram sync --import

# Verificar
engram stats
```

---

## Uso diario

### Al final de tu sesión de trabajo (PC actual → repo)

```bash
cd ~/engram-sync
engram sync --all                                   # exportar memorias nuevas
cp ~/.engram/chunks/*.jsonl.gz .engram/chunks/
cp ~/.engram/manifest.json .engram/manifest.json
git add .engram/
git commit -m "sync $(date +%Y-%m-%d-%H%M) from $(hostname)"
git push
```

O usá el script: `./scripts/export.sh`.

### Al empezar a trabajar en la otra PC (repo → PC actual)

```bash
cd ~/engram-sync
git pull
cp .engram/chunks/*.jsonl.gz ~/.engram/chunks/
cp .engram/manifest.json ~/.engram/manifest.json
engram sync --import
```

O usá el script: `./scripts/import.sh`.

### Verificar estado

```bash
engram sync --status
```

Muestra:
- chunks locales en `~/.engram/chunks/`
- chunks pendientes de importar (presentes en `chunks/` pero no aplicados a la DB)

---

## Scripts incluidos

Para evitar tipear los mismos comandos cada vez:

- **`scripts/export.sh`** — exporta + copia + commitea + pushea
- **`scripts/import.sh`** — pull + copia + importa

Ambos asumen:
- El repo está clonado en una ruta accesible y vos estás dentro
- `engram` está en el `PATH`
- `~/.engram/` es el data dir (default)

Hacelos ejecutables: `chmod +x scripts/*.sh`.

---

## Troubleshooting

### `engram: command not found`

Tu `GOPATH/bin` no está en el `PATH`. Agregá a `~/.bashrc` o `~/.zshrc`:
```bash
export PATH="$PATH:$(go env GOPATH)/bin"
```

### `engram sync` no exporta nada

Es esperado si no hay memorias nuevas desde el último sync. Verificá con `engram stats` y `engram sync --status`. Si querés re-exportar todo, usá `--all` (escribe un chunk con todas las memorias actuales).

### Conflicto en `manifest.json` al hacer pull

Es trivial: el manifest es una lista de chunks. Resolver tomando **ambos lados** — ambos chunks son válidos y el `--import` los va a procesar. Ejemplo:

```json
{
  "version": 1,
  "chunks": [
    { "id": "abc12345", "created_at": "2026-05-01..." },
    { "id": "def67890", "created_at": "2026-05-02..." }
  ]
}
```

### `engram sync --import` no aplica nada nuevo

Verificá que copiaste tanto los `*.jsonl.gz` como el `manifest.json` al `~/.engram/`. El import lee del manifest qué chunks procesar.

### "DB locked" al hacer sync

Hay un proceso de Engram corriendo (`engram serve` o `engram mcp`). Cerralo o esperá a que termine. Engram 0.x todavía no soporta concurrencia perfecta de write.

### El repo creció demasiado

Esperable a largo plazo: cada sync añade un chunk. Si necesitás compactar:
1. `engram export full-backup.json` (backup completo)
2. Borrá `~/.engram/chunks/*.jsonl.gz` y `manifest.json` localmente
3. `engram sync --all` genera un único chunk consolidado
4. Push del repo limpio (considerá `git filter-repo` si querés purgar el historial — ojo, reescribe history)

---

## Buenas prácticas

- **Mantené el repo PRIVADO**. Tus chunks contienen contexto de proyectos, decisiones de arquitectura, posiblemente nombres de clientes o paths privados. **No subas nunca a un repo público.**
- **Sync al final de cada sesión** importante. Engram tiene hooks que pueden automatizarlo (ver `~/.claude/hooks/engram-sync` si usás Claude Code).
- **Un repo por persona**, no compartido entre miembros del equipo. Las memorias son personales y reflejan TU forma de trabajar — mezclarlas con las de otro corrompe el contexto.
- **Para compartir conocimiento del equipo** usá otros canales (docs, wikis, Linear, Notion). Engram es para tu memoria operativa individual.
- **Backups periódicos** con `engram export backup.json` además del sync (formato JSON legible, no depende de chunks).
- **Verificá `engram sync --status`** antes de cerrar la PC para confirmar que no quedan chunks sin pushear.

---

## Estructura del template

```
engram-sync-template/
├── README.md                      # esta guía
├── .gitignore                     # excluye engram.db y archivos temporales
├── .engram/
│   ├── manifest.json.example      # estructura de referencia
│   └── chunks/
│       └── .gitkeep               # mantiene el directorio en Git
└── scripts/
    ├── export.sh                  # automatiza export + push
    └── import.sh                  # automatiza pull + import
```

---

## Licencia

MIT — usalo, modificalo, compartilo. No incluye Engram ni sus memorias, solo la estructura.

## Créditos

- **Engram**: [@Gentleman-Programming](https://github.com/Gentleman-Programming/engram)
- **Template**: estructura y guía mantenida en este repo
