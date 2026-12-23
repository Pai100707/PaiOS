/* Core data structures and entry points, firmware independent. */
#ifndef PAI_CORE_H
#define PAI_CORE_H
#include "types.h"

#define MAX_ENTRIES 64
#define MAX_PATH 128
#define MAX_CUSTOM 16
#define MAX_DISABLED 16

typedef enum {
  KIND_WINDOWS, KIND_GRUB, KIND_SHIM, KIND_SYSTEMD_BOOT, KIND_LIMINE,
  KIND_REFIND, KIND_UKI, KIND_FALLBACK, KIND_EFI_APP, KIND_CUSTOM, KIND_LINUX
} BootKind;

typedef struct {
  char name[64];
  char path[MAX_PATH];
  char initrd[MAX_PATH];
  char options[256];
  char vol_desc[48];
  int volume;      /* -1 when the file was not found */
  BootKind kind;
  int enabled;
  int custom;
} BootEntry;

typedef struct { char name[64]; char path[MAX_PATH]; char initrd[MAX_PATH]; char options[256]; int enabled; } CustomEntry;

typedef struct {
  u32 timeout;
  char default_path[MAX_PATH];
  char kernel_options[256];
  int rescan_on_startup;
  int console_max;
  char disabled[MAX_DISABLED][MAX_PATH];
  int n_disabled;
  CustomEntry custom[MAX_CUSTOM];
  int n_custom;
} Config;

typedef struct {
  Config cfg;
  BootEntry entries[MAX_ENTRIES];
  int n_entries;
  int config_loaded;
  int config_errors;
  int boot_ok;
} PaiState;

/* config.c */
void config_defaults(Config *cfg);
int config_parse(Config *cfg, const char *text, usize len); /* returns error count */
usize config_serialize(const Config *cfg, char *buf, usize cap);
int config_is_disabled(const Config *cfg, const char *path);
void config_set_disabled(Config *cfg, const char *path, int disabled);

/* pe.c */
const char *pe_check(const u8 *buf, usize len, u16 machine); /* NULL when valid */

/* scan.c */
void scan_all(PaiState *st);
const char *kind_label(BootKind kind);

/* boot.c */
int boot_entry(const BootEntry *e, char *err, usize cap);
int config_save(const PaiState *st, char *err, usize cap);
void config_load(PaiState *st);

/* tui.c */
void tui_run(PaiState *st);
#endif
