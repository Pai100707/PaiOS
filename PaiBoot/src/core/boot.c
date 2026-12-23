/* Boot execution and configuration persistence. */
#include <pai/core.h>
#include <pai/platform.h>
#include <pai/str.h>

#define CONFIG_PATH "\\PAIBOOT\\paiboot.toml"

int boot_entry(const BootEntry *e, char *err, usize cap) {
  static u8 hdr[4096];
  usize got = 0, size = 0;
  if (!e->enabled) { str_copy(err, cap, "entry is disabled"); return 1; }
  if (e->volume < 0) { str_copy(err, cap, "file not found on any volume"); return 1; }
  if (plat_read_file(e->volume, e->path, hdr, sizeof(hdr), &got, &size)) {
    str_copy(err, cap, "cannot read file"); return 1;
  }
  const char *why = pe_check(hdr, got, PAI_PE_MACHINE);
  if (why) { str_copy(err, cap, "refused: "); str_append(err, cap, why); return 1; }
  static char opts[512];
  opts[0] = 0;
  if (e->initrd[0]) { str_append(opts, sizeof(opts), "initrd="); str_append(opts, sizeof(opts), e->initrd); }
  if (e->options[0]) { if (opts[0]) str_append(opts, sizeof(opts), " "); str_append(opts, sizeof(opts), e->options); }
  return plat_chainload(e->volume, e->path, opts, err, cap);
}

void config_load(PaiState *st) {
  static char text[16384];
  usize got = 0, size = 0;
  config_defaults(&st->cfg);
  st->config_loaded = 0; st->config_errors = 0;
  if (plat_self_volume() < 0) return;
  if (plat_read_file(plat_self_volume(), CONFIG_PATH, text, sizeof(text) - 1, &got, &size)) return;
  text[got] = 0;
  st->config_errors = config_parse(&st->cfg, text, got);
  st->config_loaded = 1;
}

int config_save(const PaiState *st, char *err, usize cap) {
  static char text[16384];
  usize len = config_serialize(&st->cfg, text, sizeof(text));
  if (plat_self_volume() < 0) { str_copy(err, cap, "no writable boot volume"); return 1; }
  if (plat_write_file(plat_self_volume(), CONFIG_PATH, text, len)) {
    str_copy(err, cap, "write failed (volume read-only?)"); return 1;
  }
  return 0;
}
