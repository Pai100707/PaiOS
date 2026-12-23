/* Parser and writer for the small TOML subset used by paiboot.toml. */
#include <pai/core.h>
#include <pai/str.h>

void config_defaults(Config *cfg) {
  memset(cfg, 0, sizeof(*cfg));
  cfg->timeout = 5;
  cfg->rescan_on_startup = 1;
  cfg->console_max = 1;
}

/* Parses "..." or '...' into out; returns pointer after the string or NULL. */
static char *parse_string(char *p, char *out, usize cap) {
  char q = *p;
  usize n = 0;
  if (q != '"' && q != '\'') return NULL;
  p++;
  while (*p && *p != q) {
    char c = *p++;
    if (q == '"' && c == '\\' && *p) { c = *p++; if (c == 'n') c = '\n'; }
    if (n + 1 < cap) out[n++] = c;
  }
  if (*p != q) return NULL;
  out[n] = 0;
  return p + 1;
}

static int parse_bool(const char *v, int *out) {
  if (str_eq(v, "true")) { *out = 1; return 1; }
  if (str_eq(v, "false")) { *out = 0; return 1; }
  return 0;
}

static int parse_uint(const char *v, u32 *out) {
  u32 n = 0;
  if (!*v) return 0;
  for (; *v; v++) {
    if (*v < '0' || *v > '9' || n > 100000) return 0;
    n = n * 10 + (u32)(*v - '0');
  }
  *out = n;
  return 1;
}

int config_parse(Config *cfg, const char *text, usize len) {
  char line[320];
  int errors = 0, in_entry = 0;
  usize i = 0;
  while (i < len) {
    usize n = 0;
    while (i < len && text[i] != '\n') { if (n + 1 < sizeof(line)) line[n++] = text[i]; i++; }
    i++;
    line[n] = 0;
    /* strip comments outside of strings */
    char q = 0;
    for (usize k = 0; line[k]; k++) {
      if (q) { if (line[k] == q) q = 0; }
      else if (line[k] == '"' || line[k] == '\'') q = line[k];
      else if (line[k] == '#') { line[k] = 0; break; }
    }
    char *s = str_trim(line);
    if (!*s) continue;
    if (str_eq(s, "[[entry]]")) {
      if (cfg->n_custom >= MAX_CUSTOM) { errors++; in_entry = 0; continue; }
      CustomEntry *c = &cfg->custom[cfg->n_custom++];
      memset(c, 0, sizeof(*c)); c->enabled = 1; in_entry = 1;
      continue;
    }
    char *eq = s;
    while (*eq && *eq != '=') eq++;
    if (!*eq) { errors++; continue; }
    *eq = 0;
    char *key = str_trim(s), *val = str_trim(eq + 1);
    if (in_entry) {
      CustomEntry *c = &cfg->custom[cfg->n_custom - 1];
      if (str_eq(key, "name")) { if (!parse_string(val, c->name, sizeof(c->name))) errors++; }
      else if (str_eq(key, "path")) { if (!parse_string(val, c->path, sizeof(c->path))) errors++; }
      else if (str_eq(key, "initrd")) { if (!parse_string(val, c->initrd, sizeof(c->initrd))) errors++; }
      else if (str_eq(key, "options")) { if (!parse_string(val, c->options, sizeof(c->options))) errors++; }
      else if (str_eq(key, "enabled")) { if (!parse_bool(val, &c->enabled)) errors++; }
      else errors++;
    } else if (str_eq(key, "timeout")) {
      if (!parse_uint(val, &cfg->timeout)) errors++;
    } else if (str_eq(key, "default")) {
      if (!parse_string(val, cfg->default_path, sizeof(cfg->default_path))) errors++;
    } else if (str_eq(key, "console_max")) {
      if (!parse_bool(val, &cfg->console_max)) errors++;
    } else if (str_eq(key, "kernel_options")) {
      if (!parse_string(val, cfg->kernel_options, sizeof(cfg->kernel_options))) errors++;
    } else if (str_eq(key, "rescan_on_startup")) {
      if (!parse_bool(val, &cfg->rescan_on_startup)) errors++;
    } else if (str_eq(key, "disabled")) {
      char *p = val;
      if (*p != '[') { errors++; continue; }
      p++;
      for (;;) {
        while (*p == ' ' || *p == ',') p++;
        if (*p == ']') break;
        if (cfg->n_disabled >= MAX_DISABLED) { errors++; break; }
        p = parse_string(p, cfg->disabled[cfg->n_disabled], MAX_PATH);
        if (!p) { errors++; break; }
        cfg->n_disabled++;
      }
    } else errors++;
  }
  return errors;
}

usize config_serialize(const Config *cfg, char *buf, usize cap) {
  buf[0] = 0;
  str_append(buf, cap, "# PaiBoot configuration\ntimeout = ");
  str_append_u(buf, cap, cfg->timeout);
  str_append(buf, cap, "\nrescan_on_startup = ");
  str_append(buf, cap, cfg->rescan_on_startup ? "true" : "false");
  str_append(buf, cap, "\ndefault = '"); str_append(buf, cap, cfg->default_path); str_append(buf, cap, "'\n");
  str_append(buf, cap, "console_max = "); str_append(buf, cap, cfg->console_max ? "true" : "false"); str_append(buf, cap, "\n");
  str_append(buf, cap, "kernel_options = '"); str_append(buf, cap, cfg->kernel_options); str_append(buf, cap, "'\n");
  str_append(buf, cap, "disabled = [");
  for (int i = 0; i < cfg->n_disabled; i++) {
    if (i) str_append(buf, cap, ", ");
    str_append(buf, cap, "'"); str_append(buf, cap, cfg->disabled[i]); str_append(buf, cap, "'");
  }
  str_append(buf, cap, "]\n");
  for (int i = 0; i < cfg->n_custom; i++) {
    const CustomEntry *c = &cfg->custom[i];
    str_append(buf, cap, "\n[[entry]]\nname = '"); str_append(buf, cap, c->name);
    str_append(buf, cap, "'\npath = '"); str_append(buf, cap, c->path);
    if (c->initrd[0]) { str_append(buf, cap, "'\ninitrd = '"); str_append(buf, cap, c->initrd); }
    if (c->options[0]) { str_append(buf, cap, "'\noptions = '"); str_append(buf, cap, c->options); }
    str_append(buf, cap, "'\nenabled = "); str_append(buf, cap, c->enabled ? "true" : "false");
    str_append(buf, cap, "\n");
  }
  return str_len(buf);
}

int config_is_disabled(const Config *cfg, const char *path) {
  for (int i = 0; i < cfg->n_disabled; i++) if (str_eq_nocase(cfg->disabled[i], path)) return 1;
  return 0;
}

void config_set_disabled(Config *cfg, const char *path, int disabled) {
  for (int i = 0; i < cfg->n_disabled; i++) {
    if (str_eq_nocase(cfg->disabled[i], path)) {
      if (!disabled) {
        for (int j = i; j + 1 < cfg->n_disabled; j++) memcpy(cfg->disabled[j], cfg->disabled[j + 1], MAX_PATH);
        cfg->n_disabled--;
      }
      return;
    }
  }
  if (disabled && cfg->n_disabled < MAX_DISABLED) str_copy(cfg->disabled[cfg->n_disabled++], MAX_PATH, path);
}
