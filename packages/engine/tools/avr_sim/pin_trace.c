/*
 * Runs an AVR ELF in simavr (ATmega328P @16 MHz) and prints every level change
 * on one GPIO pin with its simulated time in ms.
 * usage: pin_trace <firmware.elf> <port-letter> <bit> <seconds>
 */
#include <stdio.h>
#include <stdlib.h>
#include <libgen.h>
#include <string.h>
#include "sim_avr.h"
#include "sim_irq.h"
#include "avr_ioport.h"

static avr_t *avr;
static double last_ms = 0.0;
static int changes = 0;

/* Minimal Intel HEX loader (simavr here is built without libelf). */
static int load_ihex(const char *path, uint8_t *flash, uint32_t size, uint32_t *top) {
    FILE *fp = fopen(path, "r");
    if (!fp) return -1;
    char line[600];
    uint32_t base = 0;
    *top = 0;
    while (fgets(line, sizeof line, fp)) {
        if (line[0] != ':') continue;
        unsigned n, addr, type;
        sscanf(line + 1, "%2x%4x%2x", &n, &addr, &type);
        if (type == 0x00) {
            for (unsigned i = 0; i < n; i++) {
                unsigned b;
                sscanf(line + 9 + 2 * i, "%2x", &b);
                uint32_t a = base + addr + i;
                if (a < size) {
                    flash[a] = (uint8_t)b;
                    if (a + 1 > *top) *top = a + 1;
                }
            }
        } else if (type == 0x02) {
            unsigned seg; sscanf(line + 9, "%4x", &seg); base = seg << 4;
        } else if (type == 0x04) {
            unsigned hi; sscanf(line + 9, "%4x", &hi); base = hi << 16;
        }
    }
    fclose(fp);
    return 0;
}

static void on_pin(struct avr_irq_t *irq, uint32_t value, void *param) {
    (void)irq;
    (void)param;
    double ms = (double)avr->cycle / (double)avr->frequency * 1000.0;
    changes++;
    printf("t=%10.3f ms  level=%u  dt=%8.3f ms\n", ms, value ? 1u : 0u, ms - last_ms);
    last_ms = ms;
}

int main(int argc, char **argv) {
    if (argc != 5) {
        fprintf(stderr, "usage: %s <firmware.elf> <port-letter> <bit> <seconds>\n", argv[0]);
        return 64;
    }
    static uint8_t flash[32768];
    uint32_t top = 0;
    if (load_ihex(argv[1], flash, sizeof flash, &top) != 0) {
        fprintf(stderr, "cannot read %s\n", argv[1]);
        return 1;
    }
    avr = avr_make_mcu_by_name("atmega328p");
    if (!avr) {
        fprintf(stderr, "unknown mcu\n");
        return 1;
    }
    avr->frequency = 16000000;
    avr_init(avr);
    memcpy(avr->flash, flash, top);
    avr_reset(avr);

    char port = argv[2][0];
    int bit = atoi(argv[3]);
    double seconds = atof(argv[4]);
    avr_irq_t *irq = avr_io_getirq(avr, AVR_IOCTL_IOPORT_GETIRQ(port), bit);
    if (!irq) {
        fprintf(stderr, "no irq for port %c bit %d\n", port, bit);
        return 1;
    }
    avr_irq_register_notify(irq, on_pin, NULL);

    uint64_t limit = (uint64_t)(seconds * 16000000.0);
    int state = 0;
    while (state != cpu_Done && state != cpu_Crashed && avr->cycle < limit) {
        state = avr_run(avr);
    }
    printf("END cycles=%llu changes=%d crashed=%d\n", (unsigned long long)avr->cycle, changes, state == cpu_Crashed);
    return state == cpu_Crashed ? 2 : 0;
}
