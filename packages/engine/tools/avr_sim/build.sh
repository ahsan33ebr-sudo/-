#!/usr/bin/env bash
# Builds pin_trace against a simavr source tree (https://github.com/buserror/simavr).
# SIMAVR_DIR must point at the simavr source root that contains simavr/obj-*/libsimavr.a.
set -euo pipefail
: "${SIMAVR_DIR:=/home/user/tools/simavr-master}"
SIM="$SIMAVR_DIR/simavr"
make -C "$SIMAVR_DIR" build-simavr >/dev/null
gcc -O2 -Wall -I"$SIM/sim" -I"$SIM/sim/avr" -o "$(dirname "$0")/pin_trace" "$(dirname "$0")/pin_trace.c" \
    "$SIM/obj-x86_64-linux-gnu/libsimavr.a" -lpthread -lm
