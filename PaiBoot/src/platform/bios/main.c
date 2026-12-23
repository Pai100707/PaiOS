/* PaiBoot BIOS stage 2: lists bootable disks/partitions and chainloads them (real mode). */
typedef unsigned char u8; typedef unsigned short u16; typedef unsigned int u32;
#define NULL ((void *)0)

#ifndef PAI_BIOS_TIMEOUT
#define PAI_BIOS_TIMEOUT 5
#endif
#define MAX_ENTRIES 16
#define COLS 80

typedef struct { u8 boot, chs1[3], type, chs2[3]; u32 lba, sectors; } __attribute__((packed)) PartEntry;
typedef struct { u8 size, res; u16 count, off, seg; u32 lba_lo, lba_hi; } __attribute__((packed)) Dap;
typedef struct { char text[56]; u8 drive; u32 lba; int has_part; PartEntry part; } Entry;

static Entry entries[MAX_ENTRIES];
static int n_entries;
static u8 sector[512] __attribute__((aligned(16)));
static u8 own_drive;
static PartEntry chain_part;

static void *memset(void *d, int c, u32 n) { u8 *p = d; while (n--) *p++ = (u8)c; return d; }

static u32 slen(const char *s) { u32 n = 0; while (s[n]) n++; return n; }
static void scat(char *d, u32 cap, const char *s) {
  u32 n = slen(d);
  while (*s && n + 1 < cap) d[n++] = *s++;
  d[n] = 0;
}
static void scat_u(char *d, u32 cap, u32 v) {
  char t[12]; int i = 11; t[i] = 0;
  do { t[--i] = (char)('0' + v % 10); v /= 10; } while (v);
  scat(d, cap, &t[i]);
}
static void scat_hex8(char *d, u32 cap, u8 v) {
  char t[3] = {"0123456789ABCDEF"[v >> 4], "0123456789ABCDEF"[v & 15], 0};
  scat(d, cap, t);
}

/* ---- video (direct text memory) ---- */
static void vga_w(u16 off, u16 val) {
  __asm__ volatile("pushw %%es\n movw $0xB800, %%ax\n movw %%ax, %%es\n movw %1, %%es:(%0)\n popw %%es"
                   : : "b"(off), "c"(val) : "ax", "memory");
}
static void put(int x, int y, const char *s, u8 attr) {
  for (; *s && x < COLS; s++, x++) vga_w((u16)((y * COLS + x) * 2), (u16)((attr << 8) | (u8)*s));
}
static void fill_row(int y, u8 attr) {
  for (int x = 0; x < COLS; x++) vga_w((u16)((y * COLS + x) * 2), (u16)((attr << 8) | ' '));
}
static void cls(void) {
  u16 ax = 0x0003;
  __asm__ volatile("int $0x10" : "+a"(ax) : : "memory", "cc");
  u16 cx = 0x2000, dx = 0;
  ax = 0x0100;
  __asm__ volatile("int $0x10" : "+a"(ax), "+c"(cx) : "d"(dx) : "memory", "cc"); /* hide cursor */
}

/* ---- keyboard and timer ---- */
static int key_poll(u8 *scan, u8 *ascii) {
  u16 ax = 0x0100; u8 zf;
  __asm__ volatile("int $0x16; setz %1" : "+a"(ax), "=q"(zf) : : "memory", "cc");
  if (zf) return 0;
  ax = 0;
  __asm__ volatile("int $0x16" : "+a"(ax) : : "memory", "cc");
  *scan = (u8)(ax >> 8); *ascii = (u8)ax;
  return 1;
}
static u32 ticks(void) {
  u16 ax = 0, cx, dx;
  __asm__ volatile("int $0x1A" : "+a"(ax), "=c"(cx), "=d"(dx) : : "memory", "cc");
  return ((u32)cx << 16) | dx;
}

/* ---- disk ---- */
static int ext_supported(u8 drive) {
  u16 ax = 0x4100, bx = 0x55AA; u8 cf;
  __asm__ volatile("int $0x13; setc %2" : "+a"(ax), "+b"(bx), "=q"(cf) : "d"((u16)drive) : "cx", "memory", "cc");
  return !cf && bx == 0xAA55;
}
static int disk_read(u8 drive, u32 lba, void *buf) {
  static Dap d; u8 cf;
  d.size = 16; d.res = 0; d.count = 1; d.off = (u16)(u32)buf; d.seg = 0; d.lba_lo = lba; d.lba_hi = 0;
  __asm__ volatile("int $0x13; setc %0" : "=q"(cf) : "a"((u16)0x4200), "d"((u16)drive), "S"((u16)(u32)&d) : "memory", "cc");
  return cf;
}

static int sig_ok(const u8 *s) { return s[510] == 0x55 && s[511] == 0xAA; }
static int match(const u8 *s, int off, const char *m) {
  for (int i = 0; m[i]; i++) if (s[off + i] != (u8)m[i]) return 0;
  return 1;
}

static void add_entry(const char *name, u8 drive, u32 lba, const PartEntry *p) {
  if (n_entries >= MAX_ENTRIES) return;
  Entry *e = &entries[n_entries++];
  memset(e, 0, sizeof(*e));
  e->text[0] = 0; scat(e->text, sizeof(e->text), name);
  e->drive = drive; e->lba = lba;
  if (p) { e->has_part = 1; e->part = *p; }
}

static void scan_disk(u8 drive) {
  PartEntry parts[4]; char name[56]; int gpt = 0, code = 0;
  if (!ext_supported(drive) || disk_read(drive, 0, sector) || !sig_ok(sector)) return;
  for (int i = 0; i < 440; i++) if (sector[i]) { code = 1; break; }
  for (int i = 0; i < 4; i++) {
    const u8 *src = sector + 446 + i * 16; u8 *dst = (u8 *)&parts[i];
    for (int k = 0; k < 16; k++) dst[k] = src[k];
    if (parts[i].type == 0xEE) gpt = 1;
  }
  if (code) {
    name[0] = 0; scat(name, sizeof(name), "Disk "); scat_hex8(name, sizeof(name), drive);
    scat(name, sizeof(name), gpt ? "h: boot code (GPT disk)" : "h: boot code (MBR)");
    add_entry(name, drive, 0, NULL);
  }
  if (gpt) return;
  for (int i = 0; i < 4; i++) {
    const char *fs = "boot sector";
    if (!parts[i].type || parts[i].type == 0x05 || parts[i].type == 0x0F || parts[i].type == 0x85) continue;
    if (disk_read(drive, parts[i].lba, sector) || !sig_ok(sector)) continue;
    if (match(sector, 3, "NTFS    ")) fs = "NTFS (Windows?)";
    else if (match(sector, 3, "EXFAT   ")) fs = "exFAT";
    else if (match(sector, 82, "FAT32   ")) fs = "FAT32";
    else if (match(sector, 54, "FAT")) fs = "FAT";
    name[0] = 0; scat(name, sizeof(name), "Disk "); scat_hex8(name, sizeof(name), drive);
    scat(name, sizeof(name), "h part "); scat_u(name, sizeof(name), (u32)(i + 1));
    scat(name, sizeof(name), ": "); scat(name, sizeof(name), fs);
    scat(name, sizeof(name), ", "); scat_u(name, sizeof(name), parts[i].sectors >> 11); scat(name, sizeof(name), " MiB");
    if (parts[i].boot == 0x80) scat(name, sizeof(name), ", active");
    add_entry(name, drive, parts[i].lba, &parts[i]);
  }
}

static void rescan(void) {
  n_entries = 0;
  for (u8 d = 0x80; d < 0x88; d++) if (d != own_drive) scan_disk(d);
}

/* Loads the sector to 0x7C00 and jumps to it. Returns only on failure. */
static const char *chainload(const Entry *e) {
  u8 *dst = (u8 *)0x7C00;
  if (disk_read(e->drive, e->lba, sector)) return "disk read failed";
  if (!sig_ok(sector)) return "no boot signature (0xAA55)";
  for (int i = 0; i < 512; i++) dst[i] = sector[i];
  if (e->has_part) chain_part = e->part;
  cls();
  __asm__ volatile("movw %0, %%si\n xorw %%ax, %%ax\n movw %%ax, %%ds\n movw %%ax, %%es\n ljmp $0, $0x7C00"
                   : : "r"((u16)(u32)&chain_part), "d"((u16)e->drive) : "ax", "memory");
  return "returned";
}

static void reboot(void) {
  __asm__ volatile("movb $0xFE, %%al\n outb %%al, $0x64\n 1: hlt\n jmp 1b" : : : "ax");
}

static void draw(int sel, int secs, const char *msg) {
  char line[80];
  cls();
  fill_row(0, 0x1F);
  put(1, 0, "PaiBoot " "1.0.0-dev" " (x86 BIOS) - Boot Menu", 0x1F);
  int total = n_entries + 2;
  if (!n_entries) put(2, 2, "No bootable disks or partitions found.", 0x08);
  for (int i = 0; i < total; i++) {
    const char *t = i < n_entries ? entries[i].text : (i == n_entries ? "Rescan disks" : "Reboot");
    u8 a = i == sel ? 0x70 : 0x07;
    if (i == sel) for (int x = 1; x < 70; x++) vga_w((u16)(((2 + i) * COLS + x) * 2), (u16)((a << 8) | ' '));
    put(1, 2 + i, i == sel ? ">" : " ", a); put(3, 2 + i, t, a);
  }
  put(2, 21, "Up/Down select, Enter boot", 0x08);
  if (secs > 0) { line[0] = 0; scat(line, sizeof(line), "Booting first entry in "); scat_u(line, sizeof(line), (u32)secs); scat(line, sizeof(line), "s (any key cancels)"); put(2, 22, line, 0x0A); }
  if (msg) put(2, 23, msg, 0x0C);
}

void bios_main(u32 boot_drive) {
  int sel = 0, secs = 0; u32 last = 0; const char *msg = NULL;
  own_drive = (u8)boot_drive;
  rescan();
  if (n_entries && PAI_BIOS_TIMEOUT > 0) { secs = PAI_BIOS_TIMEOUT; last = ticks(); }
  draw(sel, secs, msg);
  for (;;) {
    u8 sc, ch;
    if (!key_poll(&sc, &ch)) {
      if (secs > 0 && ticks() - last >= 18) {
        last = ticks();
        if (--secs == 0) { msg = chainload(&entries[sel]); draw(sel, 0, msg); }
        else draw(sel, secs, msg);
      }
      continue;
    }
    secs = 0; msg = NULL;
    int total = n_entries + 2;
    if (sc == 0x48 && sel > 0) sel--;
    else if (sc == 0x50 && sel + 1 < total) sel++;
    else if (ch == '\r') {
      if (sel < n_entries) msg = chainload(&entries[sel]);
      else if (sel == n_entries) { rescan(); sel = 0; }
      else reboot();
    }
    draw(sel, 0, msg);
  }
}
