# Common commands. `just` with no target lists them.

[private]
default:
    @just --list

# Build and run ultra64. With no args, open the rectangle. Extra args are passed through (just dev run roms/game.z64 --frames 1 --window)
dev *args:
    #!/usr/bin/env bash
    set -euo pipefail
    if [ -z "{{args}}" ]; then
        exec zig build run -- demo --frames 1 --window
    fi
    exec zig build run -- {{args}}
