// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Parrot Cart
//
// Vector Storm: A twin stick shooter in neon lines, written in Lua.
//
// Made by tools/new-plugin.py, with USB game pads, a USB keyboard, the PSRAM
// and a save file on the card. It builds and runs as it is, with each feature
// on the TV, working. YOUR CODE marks where yours goes; take out what you
// don't want to show. docs/features.md has the features,
// sdk/firmware/revc/sdk/README.md the SDK.
//
// How a plugin runs. The cart has two cores:
//
//   core 1  is the cartridge: it answers every read the console makes,
//           from a small Z80 program (the SDK's screen kernel) that draws
//           what the plugin sends, plays its sound and reports the
//           controller. cvk_start() starts it; you never touch it again.
//   core 0  is this file: one loop that never waits for long.
#include <stdarg.h>
#include <stdio.h>
#include <string.h>

#include "pico/stdlib.h"

#include "cvkernel.h"           // the console: cvk_*
#include "cvscreen.h"           // the screen: cvs_*, and vdp.h's canvas_* and colors
#include "handoff.h"            // made by the build: the ROM that parks the console between firmwares
#include "rom_image.h"          // made by the build: the screen kernel
#include "cvinput.h"            // player 1: the console's controller and USB pad 1
#include "cvusb.h"              // the USB port: pads and keyboard
#include "cvpsram.h"            // the 8 MB PSRAM
#include "cvsd.h"               // the card: cvsd_*, and fsro.h's files and folders

#define NAME "Vector Storm"
#define BY   "Parrot Cart"

// ---- the screen: 24 rows of 28 characters -------------------------------------------------
// Each thing shown has its row. say() fills a row; draw() shows the rows.
// The font has capitals, digits and ! # & ' ( ) * + , - . / : ? _ (the rest
// show as ?).
enum {
    ROW_TITLE = 1, ROW_BY = 2, ROW_STICK = 4, ROW_KEYPAD = 5, ROW_USB = 7, ROW_PAD = 9,
    ROW_KEY = 16, ROW_TYPED = 17, ROW_PSRAM = 19, ROW_SAVE = 20, ROW_RESET = 22,
};
#define ROWS 24
#define COLS 28                 // (the TV cuts the edges: 2 characters each side are left off)
static char text[ROWS][COLS + 1];
static uint8_t ink[ROWS];

static void __attribute__((format(printf, 3, 4))) say(int row, uint8_t color, const char *fmt, ...) {
    char s[64];
    va_list ap;
    va_start(ap, fmt);
    vsnprintf(s, sizeof s, fmt, ap);
    va_end(ap);
    int i = 0;
    for (; i < COLS && s[i]; i++) text[row][i] = s[i] >= 'a' && s[i] <= 'z' ? (char)(s[i] - 32) : s[i];   // the font is upper case
    text[row][i] = 0;
    ink[row] = color;
}

static void leave_note(const char *s) {
    cvk_note(s);                // the menu's bottom line when RESET takes the console back (32 characters at most)
}

// ---- player 1 ---------------------------------------------------------------------------
static cvin_t in;
static unsigned presses;

static void player_step(void) {
    cvin_update(&in);
    const uint8_t pressed = cvin_pressed(&in);
    const int key = cvin_key(&in);
    // YOUR CODE: player 1. in.held (CVIN_UP, CVIN_FIRE_L ...) and in.key
    // (0-9, CVIN_STAR, CVIN_HASH, -1) are what is down now; pressed and key
    // what went down since the last step.
    if (pressed || key >= 0) {
        presses++;
        static char note[33];
        snprintf(note, sizeof note, "Vector Storm: %u presses", presses);
        leave_note(note);
    }
    const uint8_t h = in.held;
    say(ROW_STICK, C_WHITE, "STICK %s%s%s%s FIRE %s%s", h & CVIN_UP ? "UP " : "", h & CVIN_DOWN ? "DOWN " : "",
        h & CVIN_LEFT ? "LEFT " : "", h & CVIN_RIGHT ? "RIGHT " : "", h & CVIN_FIRE_L ? "L " : "", h & CVIN_FIRE_R ? "R" : "");
    const char k = in.key < 0 ? '-' : in.key == CVIN_STAR ? '*' : in.key == CVIN_HASH ? '#' : (char)('0' + in.key);
    say(ROW_KEYPAD, C_WHITE, "KEYPAD %c  PRESSES %u", k, presses);
}

// ---- the USB port -----------------------------------------------------------------------
static void usb_step(void) {
    const cvusb_mode_t mode = cvusb_mode();
    say(ROW_USB, mode == CVUSB_HOST || mode == CVUSB_DEVICE ? C_WHITE : C_LYELLOW, "USB %s", cvusb_mode_name(mode));
}

// ---- USB game pads ----------------------------------------------------------------------
// Buttons by where they are: S the bottom face button (B on a Nintendo pad),
// E the right one, W the left, N the top.
static const char *const BUTTON[GP_BUTTONS] = {"UP", "DN", "LT", "RT", "S", "E", "W", "N", "L", "R",
                                               "ZL", "ZR", "-", "+", "HOME", "CAP", "L3", "R3"};

static void pads_step(void) {
    for (int n = 0; n < CVUSB_PAD_MAX; n++) {
        const int row = ROW_PAD + 3 * n;
        const char *kind = cvusb_pad_kind(n);
        gamepad_t p;
        if (!cvusb_pad(n, &p)) {
            say(row, C_GRAY, "PAD %d %s", n + 1, kind ? "STARTING" : "-");
            say(row + 1, C_GRAY, "%s", "");
            say(row + 2, C_GRAY, "%s", "");
            continue;
        }
        // YOUR CODE: pad n. p.buttons: the GP_* held (gamepad.h); p.lx, p.ly,
        // p.rx, p.ry: the sticks, -2048..2047, y up. Pad 1 is player 1 too.
        char b[64] = "";
        size_t at = 0;
        for (int i = 0; i < GP_BUTTONS; i++)
            if (p.buttons & 1u << i) at += (size_t)snprintf(b + at, sizeof b - at, "%s ", BUTTON[i]);
        say(row, C_WHITE, "PAD %d %s", n + 1, kind ? kind : "");
        say(row + 1, C_WHITE, "  %s", at ? b : "-");
        say(row + 2, C_WHITE, "  L%+5d%+5d R%+5d%+5d", p.lx, p.ly, p.rx, p.ry);
    }
}

// ---- the keyboard -----------------------------------------------------------------------
#define TYPED (COLS - 6)
static char typed[TYPED + 1];
static bool any_key;

// Each key as it goes down and up: k->usage is its USB code (0x04 is A,
// 0x28 Enter: HID's usage table), k->ascii its character on a US keyboard
// (0 for none, as the arrows), k->mods the modifiers held (CVKEY_SHIFT,
// CVKEY_CTRL, CVKEY_ALT, CVKEY_GUI).
static void key_in(const cvkey_t *k) {
    any_key = true;
    say(ROW_KEY, C_WHITE, "KEY %02X %c %s %s%s%s%s", k->usage, k->ascii > 32 && k->ascii < 127 ? k->ascii : ' ',
        k->down ? "DOWN" : "UP", k->mods & CVKEY_SHIFT ? "SHIFT " : "", k->mods & CVKEY_CTRL ? "CTRL " : "",
        k->mods & CVKEY_ALT ? "ALT " : "", k->mods & CVKEY_GUI ? "GUI" : "");
    // YOUR CODE: a key
    if (!k->down) return;
    size_t n = strlen(typed);
    if (k->ascii == '\b') {
        if (n) typed[n - 1] = 0;
    } else if (k->ascii == '\r') {
        typed[0] = 0;
    } else if (k->ascii >= 32 && k->ascii < 127) {
        if (n == TYPED) memmove(typed, typed + 1, n--);     // the oldest goes
        typed[n] = k->ascii;
        typed[n + 1] = 0;
    }
    say(ROW_TYPED, C_LGREEN, "TYPED %s", typed);
}

static void keyboard_step(void) {
    if (any_key) return;
    cvusb_status_t s;
    cvusb_status(&s);
    say(ROW_KEY, C_GRAY, s.keyboards ? "KEYBOARD: TYPE SOMETHING" : "KEYBOARD -");
}

// ---- the PSRAM --------------------------------------------------------------------------
// 8 MB, the plugin's once cvpsram_init() says so: CVPSRAM_CACHED is a
// uint8_t pointer to all of it (cvpsram.h). Here a word in each megabyte is
// written and read back, once, at the start.
static void psram_start(void) {
    if (!cvpsram_init()) {
        say(ROW_PSRAM, C_LRED, "PSRAM: NONE");
        return;
    }
    volatile uint32_t *w = CVPSRAM_UNCACHED;
    for (uint32_t mb = 0; mb < 8; mb++) w[mb << 18] = 0xC0DE0000u | mb;
    int good = 0;
    for (uint32_t mb = 0; mb < 8; mb++) good += w[mb << 18] == (0xC0DE0000u | mb);
    say(ROW_PSRAM, good == 8 ? C_WHITE : C_LRED, "PSRAM: %d MB OF 8 RIGHT", good);
    // YOUR CODE: CVPSRAM_CACHED[0] to [CVPSRAM_SIZE - 1] are yours
}

// ---- the save file ----------------------------------------------------------------------
// SAVE_FILE in SAVE_FOLDER, 512 bytes, found or made at the start, and the
// folder made too if it isn't there. Its layout is yours. Keep SAVE_MAGIC at
// its start, and change its last character when the layout changes, so a
// new release can tell an old save. Save as things change (save_write()),
// and save_on_exit() writes the last changes on the way back to the menu.
#define SAVE_FOLDER "/Vector Storm"
#define SAVE_FILE   "VECTOR.SAV"
#define SAVE_MAGIC  "VECTOR_1"
typedef struct {
    char magic[8];
    uint32_t runs;              // how many times the plugin has started
    uint32_t left;              // how many times it has gone back to the menu (save_on_exit())
    // YOUR CODE: what your plugin keeps
} save_t;
static save_t save;
static fs_t fs;                 // the file system's structures are big (an open file's map is 12K): static
static fs_file_t save_f;
static bool save_ok;
static uint8_t sector[512];

// Write `save` to the card, in place. A write takes milliseconds: call it
// when there is something new to keep, not every step.
static bool save_write(void) {
    if (!save_ok) return false;
    memset(sector, 0, sizeof sector);
    memcpy(sector, &save, sizeof save);
    return fs_write_sec(&fs, 0, sector) == FS_OK;
}

// On the way back to the menu (RESET, the controllers' way back), with the
// console parked: the last changes. It has CVK_EXIT_MS (3 seconds) before the
// watchdog reboots into the menu without it, and it doesn't run when the
// power goes, so save what matters as it changes too.
static void save_on_exit(void) {
    save.left++;
    save_write();
}

// A folder such as "/GAMES/MINE", one level at a time: found, or made with
// fs_mkdir() if it isn't there. FS_OK, or why not.
static int make_folder(const char *path) {
    char up[64] = "/";                                  // the folder the next level goes in
    for (const char *p = path; *p;) {
        if (*p == '/') {
            p++;
            continue;
        }
        uint16_t name[32];                              // the file system takes names as UTF-16
        int n = 0;
        for (; p[n] && p[n] != '/' && n < 32; n++) name[n] = (uint8_t)p[n];
        fs_file_t dir;
        bool made;
        const int r = fs_mkdir(&fs, up, name, n, &dir, &made);
        if (r != FS_OK) return r;
        p += n;
        snprintf(up, sizeof up, "%.*s", (int)(p - path), path);
    }
    return FS_OK;
}

// Once, at the start: the card's start takes a second or so, with the
// screen standing still.
static void save_start(void) {
    const char *why = NULL;
    if (!cvsd_card_in()) {
        why = "NO CARD";
    } else if (!cvsd_init()) {
        why = "THE CARD DIDN'T START";
    } else if (fs_mount(&fs, cvsd_read) != FS_OK) {
        why = "NO FAT OR EXFAT ON THE CARD";
    } else {
        fs_set_writer(&fs, cvsd_write);                     // without this the card is read-only
        uint16_t name[16];                                  // the file system takes names as UTF-16
        int n = 0;
        for (; SAVE_FILE[n]; n++) name[n] = (uint8_t)SAVE_FILE[n];
        bool made;
        if (make_folder(SAVE_FOLDER) != FS_OK) {
            why = "NO FOLDER " SAVE_FOLDER;
        } else if (fs_create(&fs, SAVE_FOLDER, name, n, 512, &save_f, &made) != FS_OK ||   // found, or made with its size
                   fs_open(&fs, &save_f) != FS_OK) {
            why = "THE SAVE WON'T OPEN";
        } else {
            memcpy(save.magic, SAVE_MAGIC, 8);
            if (!made && cvsd_read(fs_lba(&fs, 0), sector) && !memcmp(sector, SAVE_MAGIC, 8))
                memcpy(&save, sector, sizeof save);         // it was there, and it is ours
            save_ok = true;
            save.runs++;
            if (!save_write()) why = "THE SAVE DIDN'T WRITE";
            cvk_on_exit(save_on_exit);
        }
    }
    if (why) say(ROW_SAVE, C_LRED, "SAVE: %s", why);
    else say(ROW_SAVE, C_WHITE, "SAVE: RUN %lu, %s", (unsigned long)save.runs, SAVE_FILE);
}

// ---- the step: 50 times a second --------------------------------------------------------
static void step(void) {
    player_step();
    usb_step();
    pads_step();
    keyboard_step();
    // YOUR CODE: your plugin's step
}

// ---- the screen -------------------------------------------------------------------------
static cvs_t screen;
static uint8_t list[CVS_LIST_MAX];

// The whole screen, every time: only what changed reaches the console. Two
// colors at most in any 8x1 run of pixels (text on its background is fine).
static void draw(canvas_t *c, bool all, void *ctx) {
    (void)all;
    (void)ctx;
    // YOUR CODE: your screen. This one is the rows of text.
    for (int r = 0; r < ROWS; r++) cvs_line(c, 16, 8 * r, 8 * COLS, text[r], ink[r], C_BLACK, 1);
}

// ---- the start, and the loop ------------------------------------------------------------
static void rows_start(void) {
    say(ROW_TITLE, C_LYELLOW, "%s", NAME);
    say(ROW_BY, C_GRAY, "BY %s", BY);
    say(ROW_RESET, C_GRAY, "RESET: BACK TO THE MENU");
}

int main(void) {
    // First thing: the console is parked, waiting for a cartridge to appear.
    static const cvk_config_t cfg = {rom_image, addr_line, data_bit, handoff_bin, HANDOFF_BIN_LEN};
    cvk_start(&cfg);
    cvs_init(&screen);
    cvin_init(&in);
    leave_note(NAME);
    rows_start();
    psram_start();
    save_start();
    cvusb_start();              // after the kernel's start: a host, for what is plugged into the hub

    // YOUR CODE: set up your plugin here

    uint32_t t_step = 0;
    for (;;) {
        const uint32_t t = time_us_32();
        // Every pass: is the console still on, has RESET been pressed? On
        // RESET this doesn't return: the cart goes back to the menu.
        cvk_task(t);
        cvusb_task();           // every pass: the USB port's work (it never waits)
        cvkey_t k;
        while (cvusb_key(&k)) key_in(&k);
        // What the console says, once a TV frame: how far it got with the
        // screen (HELLO, ACK), and the controller.
        int kind;
        uint8_t bits;
        while (cvk_report(t, &kind, &bits)) {
            if (kind == REPORT_KIND_HELLO || kind == REPORT_KIND_ACK)
                cvs_report(&screen, kind == REPORT_KIND_HELLO, bits & 31, t);
            else
                cvin_report(&in, kind, bits);
        }
        // The step and the screen, 50 times a second
        if (t - t_step < 20000) continue;
        t_step = t;
        step();
        const size_t n = cvs_update(&screen, draw, NULL, list, sizeof list, t);
        if (n) cvk_list(list, n, screen.out_full, screen.seq);
    }
}
