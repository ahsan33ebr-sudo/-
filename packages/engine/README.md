# MicroBlock engine

Pure-Dart core: block model, JSON block loader, board packages, graph, validation, IR, C++ generation.

    export PATH=$HOME/dart-sdk/bin:$PATH
    dart test                       # unit tests
    dart run bin/mbgen.dart ../../projects/blink_uno.json out.ino
    ./tool_compile_check.sh         # generates + compiles shipped projects (needs arduino-cli)

Adding a block: drop a JSON file in `blocks/` (see `blink.json`). No engine change needed.
Adding a board: drop a JSON file in `boards/` (see `arduino_uno.json`).
