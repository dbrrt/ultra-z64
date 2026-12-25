# Common commands. `just` with no target lists them.

[private]
default:
    @just --list

# Build and open the window. Choose a ROM from File. Extra args are passed through (just dev --help)
dev *args:
    #!/usr/bin/env bash
    set -euo pipefail
    if [ -z "{{args}}" ]; then
        exec zig build -Doptimize=ReleaseFast run -- window
    fi
    exec zig build -Doptimize=ReleaseFast run -- {{args}}

# Drop the Zig cache, build again, and open Super Mario 64
rebuild:
    rm -rf .zig-cache zig-out
    zig build -Doptimize=ReleaseFast run -- run "roms/Super Mario 64 (USA).z64" --cic 6102 --window

# Build the website and its docs into web/dist. Needs Node.js and omint (https://github.com/dbrrt/openmint)
site:
    #!/usr/bin/env bash
    set -euo pipefail
    omint="${OMINT:-omint}"
    command -v "$omint" >/dev/null || { echo "omint not found. Put it on PATH or set OMINT." >&2; exit 1; }
    "$omint" validate docs
    "$omint" broken-links docs --check-anchors
    [ -d web/node_modules ] || npm --prefix web ci
    npm --prefix web run build
    "$omint" build docs --out "$PWD/web/dist/docs" --base-path "${BASE_PATH:-}/docs"
    cp web/dist/docs/404.html web/dist/404.html
