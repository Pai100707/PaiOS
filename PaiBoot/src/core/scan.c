/* Read-only discovery of bootable EFI applications on all volumes. */
#include <pai/core.h>
#include <pai/platform.h>
#include <pai/str.h>

#if defined(PAI_ARCH_X86_64)
#define FALLBACK_NAME "BOOTX64.EFI"
#elif defined(PAI_ARCH_IA32)
#define FALLBACK_NAME "BOOTIA32.EFI"
#elif defined(PAI_ARCH_ARM32)
#define FALLBACK_NAME "BOOTARM.EFI"
#elif defined(PAI_ARCH_RISCV64)
#define FALLBACK_NAME "BOOTRISCV64.EFI"
#else
#define FALLBACK_NAME "BOOTAA64.EFI"
#endif

const char *kind_label(BootKind k) {
  switch (k) {
    case KIND_WINDOWS: return "Windows Boot Manager";
    case KIND_GRUB: return "GRUB";
    case KIND_SHIM: return "Shim (Linux)";
    case KIND_SYSTEMD_BOOT: return "systemd-boot";
    case KIND_LIMINE: return "Limine";
    case KIND_REFIND: return "rEFInd";
    case KIND_UKI: return "Unified kernel image";
    case KIND_FALLBACK: return "Fallback bootloader";
    case KIND_CUSTOM: return "Custom entry";
    case KIND_LINUX: return "Linux kernel (EFI stub)";
    default: return "EFI application";
  }
}

static int add_entry(PaiState *st, int vol, const char *name, const char *path, BootKind kind, int custom) {
  if (st->n_entries >= MAX_ENTRIES) return 0;
  for (int i = 0; i < st->n_entries; i++) {
    BootEntry *e = &st->entries[i];
    if (e->volume == vol && str_eq_nocase(e->path, path) && !custom) return 0;
  }
  BootEntry *e = &st->entries[st->n_entries++];
  memset(e, 0, sizeof(*e));
  str_copy(e->name, sizeof(e->name), name);
  str_copy(e->path, sizeof(e->path), path);
  e->volume = vol; e->kind = kind; e->custom = custom;
  e->enabled = !config_is_disabled(&st->cfg, path);
  if (vol >= 0) plat_volume_desc(vol, e->vol_desc, sizeof(e->vol_desc));
  else str_copy(e->vol_desc, sizeof(e->vol_desc), "not found");
  return 1;
}

/* Reads the header and checks it is a valid image for this CPU. */
static int image_ok(int vol, const char *path) {
  static u8 hdr[4096];
  usize got = 0, size = 0;
  if (plat_read_file(vol, path, hdr, sizeof(hdr), &got, &size)) return 0;
  return pe_check(hdr, got, PAI_PE_MACHINE) == NULL;
}

typedef struct { char file[PLAT_DIR_ENTRY_NAME]; BootKind kind; } Cand;

static int skip_helper(const char *f) {
  return str_starts_nocase(f, "mm") || str_starts_nocase(f, "fb") || str_starts_nocase(f, "bootx64.csv");
}

static BootKind classify(const char *f) {
  if (str_starts_nocase(f, "shim")) return KIND_SHIM;
  if (str_starts_nocase(f, "grub")) return KIND_GRUB;
  if (str_starts_nocase(f, "systemd-boot")) return KIND_SYSTEMD_BOOT;
  if (str_starts_nocase(f, "limine")) return KIND_LIMINE;
  if (str_starts_nocase(f, "refind")) return KIND_REFIND;
  return KIND_EFI_APP;
}

static void scan_vendor_dir(PaiState *st, int vol, const char *dir) {
  static DirItem items[48];
  static Cand cands[48];
  char path[MAX_PATH], full[MAX_PATH], name[64];
  int n_cand = 0, has_shim = 0;
  str_copy(path, sizeof(path), "\\EFI\\"); str_append(path, sizeof(path), dir);
  int n = plat_list_dir(vol, path, items, 48);
  for (int i = 0; i < n; i++) {
    if (items[i].is_dir || !str_ends_nocase(items[i].name, ".efi")) continue;
    if (skip_helper(items[i].name)) continue;
    Cand *c = &cands[n_cand++];
    str_copy(c->file, sizeof(c->file), items[i].name);
    c->kind = str_eq_nocase(dir, "Linux") ? KIND_UKI : classify(items[i].name);
    if (c->kind == KIND_SHIM) has_shim = 1;
  }
  for (int i = 0; i < n_cand; i++) {
    if (has_shim && cands[i].kind == KIND_GRUB) continue; /* shim chains to grub */
    str_copy(full, sizeof(full), path); str_append(full, sizeof(full), "\\"); str_append(full, sizeof(full), cands[i].file);
    if (!image_ok(vol, full)) continue;
    str_copy(name, sizeof(name), kind_label(cands[i].kind));
    str_append(name, sizeof(name), " ("); 
    str_append(name, sizeof(name), cands[i].kind == KIND_UKI || cands[i].kind == KIND_EFI_APP ? cands[i].file : dir);
    str_append(name, sizeof(name), ")");
    add_entry(st, vol, name, full, cands[i].kind, 0);
  }
}

static void slash_to_backslash(char *s) { for (; *s; s++) if (*s == '/') *s = '\\'; }

/* Boot Loader Specification entries: \loader\entries\*.conf */
static void scan_bls(PaiState *st, int vol) {
  static DirItem items[32];
  static char text[2048];
  int n = plat_list_dir(vol, "\\loader\\entries", items, 32);
  for (int i = 0; i < n; i++) {
    char path[MAX_PATH], title[64] = "", linux_[MAX_PATH] = "", initrd[MAX_PATH] = "", opts[256] = "";
    usize got = 0, size = 0;
    if (items[i].is_dir || !str_ends_nocase(items[i].name, ".conf")) continue;
    str_copy(path, sizeof(path), "\\loader\\entries\\"); str_append(path, sizeof(path), items[i].name);
    if (plat_read_file(vol, path, text, sizeof(text) - 1, &got, &size)) continue;
    text[got] = 0;
    for (char *p = text; *p;) {
      char *eol = p; while (*eol && *eol != '\n') eol++;
      char save = *eol; *eol = 0;
      char *line = str_trim(p), *sp = line;
      while (*sp && *sp != ' ' && *sp != '\t') sp++;
      if (*sp) { *sp++ = 0; sp = str_trim(sp); }
      if (str_eq(line, "title")) str_copy(title, sizeof(title), sp);
      else if (str_eq(line, "linux")) str_copy(linux_, sizeof(linux_), sp);
      else if (str_eq(line, "initrd") && !initrd[0]) str_copy(initrd, sizeof(initrd), sp);
      else if (str_eq(line, "options")) str_copy(opts, sizeof(opts), sp);
      if (!save) break;
      p = eol + 1;
    }
    if (!linux_[0]) continue;
    slash_to_backslash(linux_); slash_to_backslash(initrd);
    if (linux_[0] != '\\') { char t[MAX_PATH] = "\\"; str_append(t, sizeof(t), linux_); str_copy(linux_, sizeof(linux_), t); }
    if (initrd[0] && initrd[0] != '\\') { char t[MAX_PATH] = "\\"; str_append(t, sizeof(t), initrd); str_copy(initrd, sizeof(initrd), t); }
    if (!image_ok(vol, linux_)) continue;
    if (add_entry(st, vol, title[0] ? title : items[i].name, linux_, KIND_LINUX, 0)) {
      BootEntry *e = &st->entries[st->n_entries - 1];
      str_copy(e->initrd, sizeof(e->initrd), initrd); str_copy(e->options, sizeof(e->options), opts);
    }
  }
}

/* Kernels (vmlinuz*) with a matching initramfs in the root or \boot. */
static void scan_kernels(PaiState *st, int vol, const char *dir) {
  static DirItem items[64];
  int n = plat_list_dir(vol, dir, items, 64);
  for (int i = 0; i < n; i++) {
    if (items[i].is_dir || !str_starts_nocase(items[i].name, "vmlinuz")) continue;
    char path[MAX_PATH], name[64], initrd[MAX_PATH] = "";
    const char *suffix = items[i].name + 7;
    if (*suffix == '-' || *suffix == '.') suffix++;
    if (str_eq(dir, "\\")) str_copy(path, sizeof(path), "\\");
    else { str_copy(path, sizeof(path), dir); str_append(path, sizeof(path), "\\"); }
    str_append(path, sizeof(path), items[i].name);
    if (!image_ok(vol, path)) continue;
    for (int j = 0; j < n; j++) {
      const char *f = items[j].name; usize fl = str_len(f);
      if (items[j].is_dir || !(str_starts_nocase(f, "initramfs") || str_starts_nocase(f, "initrd"))) continue;
      if (str_ends_nocase(f, "fallback.img") && initrd[0]) continue;
      int has_suffix = 0;
      for (usize k = 0; *suffix && k + str_len(suffix) <= fl; k++) if (str_starts_nocase(f + k, suffix)) { has_suffix = 1; break; }
      if (*suffix && !has_suffix) continue;
      if (str_ends_nocase(f, "fallback.img") && *suffix) continue;
      if (str_eq(dir, "\\")) str_copy(initrd, sizeof(initrd), "\\");
      else { str_copy(initrd, sizeof(initrd), dir); str_append(initrd, sizeof(initrd), "\\"); }
      str_append(initrd, sizeof(initrd), f);
      break;
    }
    str_copy(name, sizeof(name), "Linux ("); str_append(name, sizeof(name), items[i].name); str_append(name, sizeof(name), ")");
    if (add_entry(st, vol, name, path, KIND_LINUX, 0)) {
      BootEntry *e = &st->entries[st->n_entries - 1];
      str_copy(e->initrd, sizeof(e->initrd), initrd); str_copy(e->options, sizeof(e->options), st->cfg.kernel_options);
    }
  }
}

void scan_all(PaiState *st) {
  static DirItem dirs[48];
  st->n_entries = 0;
  int self = plat_self_volume();
  for (int v = 0; v < plat_volume_count(); v++) {
    scan_bls(st, v);
    scan_kernels(st, v, "\\boot");
    scan_kernels(st, v, "\\");
    int n = plat_list_dir(v, "\\EFI", dirs, 48);
    for (int i = 0; i < n; i++) {
      if (!dirs[i].is_dir) continue;
      if (str_eq_nocase(dirs[i].name, "Microsoft")) {
        const char *p = "\\EFI\\Microsoft\\Boot\\bootmgfw.efi";
        if (image_ok(v, p)) add_entry(st, v, "Windows Boot Manager", p, KIND_WINDOWS, 0);
      } else if (str_eq_nocase(dirs[i].name, "BOOT")) {
        const char *p = "\\EFI\\BOOT\\" FALLBACK_NAME;
        if (v != self && image_ok(v, p)) add_entry(st, v, "Fallback bootloader", p, KIND_FALLBACK, 0);
      } else {
        scan_vendor_dir(st, v, dirs[i].name);
      }
    }
  }
  for (int i = 0; i < st->cfg.n_custom; i++) {
    CustomEntry *c = &st->cfg.custom[i];
    int found = -1;
    for (int v = 0; v < plat_volume_count() && found < 0; v++) if (image_ok(v, c->path)) found = v;
    if (add_entry(st, found, c->name[0] ? c->name : c->path, c->path, KIND_CUSTOM, 1)) {
      BootEntry *e = &st->entries[st->n_entries - 1];
      e->enabled = c->enabled;
      str_copy(e->initrd, sizeof(e->initrd), c->initrd); str_copy(e->options, sizeof(e->options), c->options);
    }
  }
}
