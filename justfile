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
