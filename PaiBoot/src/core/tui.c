/* Text user interface: boot menu, boot manager, settings, system info. */
#include <pai/core.h>
#include <pai/platform.h>
#include <pai/str.h>

static int visible_rows(void) {
  int cols, rows;
  plat_screen_size(&cols, &rows);
  rows -= 15; /* header, details, hints and status lines */
  return rows < 5 ? 5 : (rows > 40 ? 40 : rows);
}
#define VISIBLE_ROWS visible_rows()

enum { ACT_BOOTMGR, ACT_SETTINGS, ACT_INFO, ACT_RESCAN, ACT_REBOOT, ACT_EXIT, ACT_COUNT };
static const char *action_names[ACT_COUNT] = {
  "Boot Manager (enable/disable entries)", "Settings", "System Information",
  "Rescan devices", "Reboot", "Exit to firmware"
};

static void header(const char *title) {
  plat_cls();
  plat_color(COLOR_TITLE);
  plat_puts(" PaiBoot " PAI_VERSION " (" PAI_ARCH_NAME ") - ");
  plat_puts(title);
  plat_puts(" \n\n");
  plat_color(COLOR_NORMAL);
}

static Key wait_key(void) {
  Key k;
  while (!plat_key_poll(&k)) plat_sleep_ms(20);
  return k;
}

static void pause_msg(const char *msg, int color) {
  plat_color(color); plat_puts("\n "); plat_puts(msg);
  plat_color(COLOR_DIM); plat_puts("\n Press any key...\n");
  plat_color(COLOR_NORMAL);
  wait_key();
}

static int default_index(const PaiState *st) {
  for (int i = 0; i < st->n_entries; i++)
    if (st->cfg.default_path[0] && st->entries[i].enabled && str_eq_nocase(st->entries[i].path, st->cfg.default_path)) return i;
  for (int i = 0; i < st->n_entries; i++)
    if (st->entries[i].enabled && st->entries[i].volume >= 0) return i;
  return 0;
}

static void draw_menu(const PaiState *st, int sel, int top, int countdown, const char *msg) {
  int total = st->n_entries + ACT_COUNT;
  header("Boot Menu");
  if (st->n_entries == 0) { plat_color(COLOR_DIM); plat_puts("  No bootable entries found. Use Rescan.\n"); plat_color(COLOR_NORMAL); }
  for (int i = top; i < total && i < top + VISIBLE_ROWS; i++) {
    int is_def = i < st->n_entries && st->cfg.default_path[0] && str_eq_nocase(st->entries[i].path, st->cfg.default_path);
    plat_color(i == sel ? COLOR_SELECT : (i < st->n_entries && !st->entries[i].enabled ? COLOR_DIM : COLOR_NORMAL));
    plat_puts(i == sel ? " > " : "   ");
    if (i < st->n_entries) {
      plat_puts(st->entries[i].name);
      if (!st->entries[i].enabled) plat_puts(" [off]");
      if (is_def) plat_puts(" *");
    } else plat_puts(action_names[i - st->n_entries]);
    plat_color(COLOR_NORMAL); plat_puts("\n");
  }
  plat_puts("\n");
  if (sel < st->n_entries) {
    const BootEntry *e = &st->entries[sel];
    plat_color(COLOR_DIM);
    plat_puts("  Type:   "); plat_puts(kind_label(e->kind)); plat_puts("\n");
    plat_puts("  Volume: "); plat_puts(e->vol_desc); plat_puts("\n");
    plat_puts("  Path:   "); plat_puts(e->path); plat_puts("\n");
    if (e->initrd[0]) { plat_puts("  Initrd: "); plat_puts(e->initrd); plat_puts("\n"); }
    if (e->options[0]) { plat_puts("  Options: "); plat_puts(e->options); plat_puts("\n"); }
    plat_color(COLOR_NORMAL);
  }
  plat_color(COLOR_DIM);
  plat_puts("\n  Up/Down select | Enter boot/open | D set default | * = default\n");
  plat_color(COLOR_NORMAL);
  if (countdown > 0) {
    char b[48] = "  Booting default in "; str_append_u(b, sizeof(b), (u64)countdown);
    str_append(b, sizeof(b), "s (any key cancels)\n"); plat_color(COLOR_OK); plat_puts(b); plat_color(COLOR_NORMAL);
  }
  { char lo[128]; plat_load_options(lo, sizeof(lo));
    if (lo[0]) { plat_color(COLOR_DIM); plat_puts("  Started with options: "); plat_puts(lo); plat_puts("\n"); plat_color(COLOR_NORMAL); } }
  if (msg && msg[0]) { plat_color(COLOR_OK); plat_puts("  "); plat_puts(msg); plat_puts("\n"); plat_color(COLOR_NORMAL); }
}

static void boot_manager(PaiState *st) {
  int sel = 0, top = 0;
  for (;;) {
    header("Boot Manager");
    if (st->n_entries == 0) plat_puts("  No entries.\n");
    for (int i = top; i < st->n_entries && i < top + VISIBLE_ROWS; i++) {
      plat_color(i == sel ? COLOR_SELECT : COLOR_NORMAL);
      plat_puts(i == sel ? " > " : "   ");
      plat_puts(st->entries[i].enabled ? "[x] " : "[ ] ");
      plat_puts(st->entries[i].name); plat_color(COLOR_NORMAL); plat_puts("\n");
    }
    plat_color(COLOR_DIM);
    plat_puts("\n  Enter/Space toggle | Esc back | changes are saved from Settings\n");
    plat_color(COLOR_NORMAL);
    Key k = wait_key();
    if (k.code == KEY_ESC) return;
    if (k.code == KEY_UP && sel > 0) sel--;
    if (k.code == KEY_DOWN && sel + 1 < st->n_entries) sel++;
    if ((k.code == KEY_ENTER || (k.code == KEY_CHAR && k.ch == ' ')) && st->n_entries) {
      BootEntry *e = &st->entries[sel];
      e->enabled = !e->enabled;
      if (e->custom) { for (int c = 0; c < st->cfg.n_custom; c++) if (str_eq_nocase(st->cfg.custom[c].path, e->path)) st->cfg.custom[c].enabled = e->enabled; }
      else config_set_disabled(&st->cfg, e->path, !e->enabled);
    }
    if (sel < top) top = sel;
    if (sel >= top + VISIBLE_ROWS) top = sel - VISIBLE_ROWS + 1;
  }
}

static void settings(PaiState *st) {
  int sel = 0;
  for (;;) {
    header("Settings");
    const char *labels[5] = {"Timeout", "Rescan on startup", "Largest console mode", "Save configuration to boot volume", "Back"};
    for (int i = 0; i < 5; i++) {
      plat_color(i == sel ? COLOR_SELECT : COLOR_NORMAL);
      plat_puts(i == sel ? " > " : "   "); plat_puts(labels[i]);
      if (i == 0) { plat_puts(": "); char b[16] = ""; str_append_u(b, sizeof(b), st->cfg.timeout); plat_puts(b); plat_puts("s"); }
      if (i == 1) plat_puts(st->cfg.rescan_on_startup ? ": yes" : ": no");
      if (i == 2) plat_puts(st->cfg.console_max ? ": yes" : ": no (80x25)");
      plat_color(COLOR_NORMAL); plat_puts("\n");
    }
    plat_color(COLOR_DIM);
    plat_puts("\n  Left/Right change timeout | Enter toggle/select | Esc back\n");
    plat_puts("  Nothing is written until you choose Save.\n");
    plat_color(COLOR_NORMAL);
    Key k = wait_key();
    if (k.code == KEY_ESC) return;
    if (k.code == KEY_UP && sel > 0) sel--;
    if (k.code == KEY_DOWN && sel < 4) sel++;
    if (sel == 0 && k.code == KEY_RIGHT && st->cfg.timeout < 60) st->cfg.timeout++;
    if (sel == 0 && k.code == KEY_LEFT && st->cfg.timeout > 0) st->cfg.timeout--;
    if (k.code == KEY_ENTER) {
      if (sel == 1) st->cfg.rescan_on_startup = !st->cfg.rescan_on_startup;
      if (sel == 2) { st->cfg.console_max = !st->cfg.console_max; plat_console_setup(st->cfg.console_max); }
      if (sel == 3) {
        char err[64] = "";
        if (config_save(st, err, sizeof(err))) pause_msg(err, COLOR_ERROR); else pause_msg("Configuration saved.", COLOR_OK);
      }
      if (sel == 4) return;
    }
  }
}

static void sysinfo(const PaiState *st) {
  char buf[512], line[96];
  header("System Information");
  plat_sysinfo(buf, sizeof(buf)); plat_puts(buf);
  plat_puts("\n  Volumes: ");
  line[0] = 0; str_append_u(line, sizeof(line), (u64)plat_volume_count()); plat_puts(line);
  plat_puts("\n  Entries: ");
  line[0] = 0; str_append_u(line, sizeof(line), (u64)st->n_entries); plat_puts(line);
  plat_puts("\n  Config:  "); plat_puts(st->config_loaded ? "loaded from boot volume" : "defaults (no file)");
  if (st->config_errors) { line[0] = 0; str_append(line, sizeof(line), ", parse errors: "); str_append_u(line, sizeof(line), (u64)st->config_errors); plat_puts(line); }
  plat_puts("\n\n  Disks:\n");
  for (int i = 0; i < plat_disk_count() && i < 8; i++) { plat_disk_info(i, line, sizeof(line)); plat_puts("   "); plat_puts(line); plat_puts("\n"); }
  plat_color(COLOR_DIM); plat_puts("\n  Esc back\n"); plat_color(COLOR_NORMAL);
  for (;;) { Key k = wait_key(); if (k.code == KEY_ESC) return; }
}

static void do_rescan(PaiState *st, const char *why) {
  header("Scanning"); plat_puts("  "); plat_puts(why); plat_puts("\n");
  scan_all(st);
}

static void try_boot(PaiState *st, int idx) {
  char err[96] = "";
  header("Booting"); plat_puts("  "); plat_puts(st->entries[idx].name); plat_puts("\n");
  if (boot_entry(&st->entries[idx], err, sizeof(err))) pause_msg(err, COLOR_ERROR);
}

void tui_run(PaiState *st) {
  int sel, top = 0, countdown = 0, ms_left = 0;
  char msg[64] = "";
  if (st->cfg.rescan_on_startup || st->n_entries == 0) do_rescan(st, "Scanning devices (read-only)...");
  sel = default_index(st);
  if (st->cfg.timeout > 0 && st->n_entries > 0 && st->entries[sel].enabled && st->entries[sel].volume >= 0) {
    countdown = (int)st->cfg.timeout; ms_left = countdown * 1000;
  }
  draw_menu(st, sel, top, countdown, msg);
  for (;;) {
    Key k;
    if (!plat_key_poll(&k)) {
      plat_sleep_ms(100);
      if (countdown > 0) {
        ms_left -= 100;
        int secs = 0;
        for (int t = ms_left + 999; t >= 1000; t -= 1000) secs++;
        if (ms_left <= 0) { countdown = 0; try_boot(st, sel); draw_menu(st, sel, top, 0, msg); }
        else if (secs != countdown) { countdown = secs; draw_menu(st, sel, top, countdown, msg); }
      }
      continue;
    }
    countdown = 0; msg[0] = 0;
    int total = st->n_entries + ACT_COUNT;
    if (k.code == KEY_UP && sel > 0) sel--;
    else if (k.code == KEY_DOWN && sel + 1 < total) sel++;
    else if (k.code == KEY_CHAR && (k.ch == 'd' || k.ch == 'D') && sel < st->n_entries) {
      str_copy(st->cfg.default_path, sizeof(st->cfg.default_path), st->entries[sel].path);
      str_copy(msg, sizeof(msg), "Default set (save it in Settings)");
    } else if (k.code == KEY_ENTER) {
      if (sel < st->n_entries) try_boot(st, sel);
      else switch (sel - st->n_entries) {
        case ACT_BOOTMGR: boot_manager(st); break;
        case ACT_SETTINGS: settings(st); break;
        case ACT_INFO: sysinfo(st); break;
        case ACT_RESCAN: do_rescan(st, "Rescanning devices (read-only)..."); sel = default_index(st); break;
        case ACT_REBOOT: plat_reboot(); break;
        default: return;
      }
    }
    if (sel < top) top = sel;
    if (sel >= top + VISIBLE_ROWS) top = sel - VISIBLE_ROWS + 1;
    draw_menu(st, sel, top, 0, msg);
  }
}
