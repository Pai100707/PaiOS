/* UEFI backend implementing pai/platform.h. */
#include "efi.h"
#include <pai/platform.h>
#include <pai/str.h>

#define MAX_VOLUMES 16
#define MAX_DISKS 16
#define MAX_PATH_W 160

static EFI_GUID g_simple_fs = {0x964e5b22, 0x6459, 0x11d2, {0x8e, 0x39, 0x00, 0xa0, 0xc9, 0x69, 0x72, 0x3b}};
static EFI_GUID g_block_io = {0x964e5b21, 0x6459, 0x11d2, {0x8e, 0x39, 0x00, 0xa0, 0xc9, 0x69, 0x72, 0x3b}};
static EFI_GUID g_loaded_image = {0x5b1b31a1, 0x9562, 0x11d2, {0x8e, 0x3f, 0x00, 0xa0, 0xc9, 0x69, 0x72, 0x3b}};
static EFI_GUID g_device_path = {0x09576e91, 0x6d3f, 0x11d2, {0x8e, 0x39, 0x00, 0xa0, 0xc9, 0x69, 0x72, 0x3b}};
static EFI_GUID g_file_info = {0x09576e92, 0x6d3f, 0x11d2, {0x8e, 0x39, 0x00, 0xa0, 0xc9, 0x69, 0x72, 0x3b}};
static EFI_GUID g_gop = {0x9042a9de, 0x23dc, 0x4a38, {0x96, 0xfb, 0x7a, 0xde, 0xd0, 0x80, 0x51, 0x6a}};

typedef struct { u32 Version, HorizontalResolution, VerticalResolution, PixelFormat; u32 PixelInformation[4]; u32 PixelsPerScanLine; } GOP_INFO;
typedef struct { u32 MaxMode, Mode; GOP_INFO *Info; UINTN SizeOfInfo; u64 FrameBufferBase, FrameBufferSize; } GOP_MODE;
struct GOP;
typedef struct { u8 Blue, Green, Red, Reserved; } GOP_PIXEL;
typedef EFI_STATUS (EFIAPI *GOP_BLT)(struct GOP *, GOP_PIXEL *, u32, UINTN, UINTN, UINTN, UINTN, UINTN, UINTN, UINTN);
typedef struct GOP {
  EFI_STATUS (EFIAPI *QueryMode)(struct GOP *, u32, UINTN *, GOP_INFO **);
  EFI_STATUS (EFIAPI *SetMode)(struct GOP *, u32);
  GOP_BLT Blt;
  GOP_MODE *Mode;
} GOP;
static GOP *g_display;

static u64 rd64(const u8 *p) { u64 v; memcpy(&v, p, sizeof(v)); return v; }

static EFI_HANDLE g_image;
static EFI_SYSTEM_TABLE *g_st;
static EFI_HANDLE g_vols[MAX_VOLUMES];
static int g_nvols, g_self = -1;
static char g_own_opts[256];
static EFI_HANDLE g_disks[MAX_DISKS];
static int g_ndisks;

#define BS (g_st->BootServices)

static void select_largest_display_mode(void) {
  EFI_HANDLE *handles = NULL; UINTN count = 0;
  if (BS->LocateHandleBuffer(EFI_BY_PROTOCOL, &g_gop, NULL, &count, &handles) != EFI_SUCCESS) return;
  for (UINTN h = 0; h < count; h++) {
    GOP *g = NULL;
    if (BS->HandleProtocol(handles[h], &g_gop, (void **)&g) != EFI_SUCCESS || !g || !g->Mode) continue;
    u32 best = g->Mode->Mode; u64 area = 0;
    for (u32 m = 0; m < g->Mode->MaxMode; m++) {
      UINTN size = 0; GOP_INFO *info = NULL;
      if (g->QueryMode(g, m, &size, &info) != EFI_SUCCESS || !info) continue;
      u64 candidate = (u64)info->HorizontalResolution * info->VerticalResolution;
      if (candidate > area && info->HorizontalResolution <= 16384 && info->VerticalResolution <= 16384) {
        area = candidate; best = m;
      }
      BS->FreePool(info);
    }
    if (area && best != g->Mode->Mode) g->SetMode(g, best);
    if (g->Mode && g->Mode->Info &&
        (u64)g->Mode->Info->HorizontalResolution * g->Mode->Info->VerticalResolution >
        (g_display && g_display->Mode && g_display->Mode->Info ?
         (u64)g_display->Mode->Info->HorizontalResolution * g_display->Mode->Info->VerticalResolution : 0))
      g_display = g;
  }
  BS->FreePool(handles);
}

void plat_uefi_init(EFI_HANDLE image, EFI_SYSTEM_TABLE *st) {
  EFI_HANDLE *h = NULL; UINTN n = 0;
  g_image = image; g_st = st;
  BS->SetWatchdogTimer(0, 0, 0, NULL);
  select_largest_display_mode();
  if (st->ConOut->EnableCursor) st->ConOut->EnableCursor(st->ConOut, 0);
  /* Connect all drivers so every disk and file system becomes visible. */
  if (BS->LocateHandleBuffer(EFI_ALL_HANDLES, NULL, NULL, &n, &h) == EFI_SUCCESS) {
    for (UINTN i = 0; i < n; i++) BS->ConnectController(h[i], NULL, NULL, 1);
    BS->FreePool(h);
  }
  h = NULL; n = 0;
  EFI_LOADED_IMAGE *li = NULL;
  BS->HandleProtocol(image, &g_loaded_image, (void **)&li);
  if (li && li->LoadOptions && li->LoadOptionsSize >= 2) {
    CHAR16 *o = li->LoadOptions; usize k = 0;
    for (; o[k] && k + 1 < sizeof(g_own_opts) && k < li->LoadOptionsSize / 2; k++) g_own_opts[k] = o[k] < 128 ? (char)o[k] : '?';
    g_own_opts[k] = 0;
  }
  if (BS->LocateHandleBuffer(EFI_BY_PROTOCOL, &g_simple_fs, NULL, &n, &h) == EFI_SUCCESS) {
    for (UINTN i = 0; i < n && g_nvols < MAX_VOLUMES; i++) {
      if (li && h[i] == li->DeviceHandle) g_self = g_nvols;
      g_vols[g_nvols++] = h[i];
    }
    BS->FreePool(h);
  }
  h = NULL; n = 0;
  if (BS->LocateHandleBuffer(EFI_BY_PROTOCOL, &g_block_io, NULL, &n, &h) == EFI_SUCCESS) {
    for (UINTN i = 0; i < n && g_ndisks < MAX_DISKS; i++) {
      EFI_BLOCK_IO *bio = NULL;
      if (BS->HandleProtocol(h[i], &g_block_io, (void **)&bio) != EFI_SUCCESS || !bio->Media) continue;
      if (bio->Media->LogicalPartition || !bio->Media->MediaPresent) continue;
      g_disks[g_ndisks++] = h[i];
    }
    BS->FreePool(h);
  }
}

/* ---- console ---- */
static int g_cols = 80, g_rows = 25;

static void read_console_size(void) {
  UINTN c = 80, r = 25;
  if (g_st->ConOut->Mode && g_st->ConOut->QueryMode(g_st->ConOut, (UINTN)g_st->ConOut->Mode->Mode, &c, &r) == EFI_SUCCESS) {
    g_cols = (int)c; g_rows = (int)r;
  }
}

/* max=1 selects the largest text mode the firmware offers, max=0 the 80x25 default. */
void plat_console_setup(int max) {
  UINTN best = 0, best_area = 0;
  if (g_st->ConOut->Mode) {
    for (UINTN m = 0; m < (UINTN)g_st->ConOut->Mode->MaxMode; m++) {
      UINTN c, r;
      if (g_st->ConOut->QueryMode(g_st->ConOut, m, &c, &r) != EFI_SUCCESS) continue;
      if (!max) { if (c == 80 && r == 25) { best = m; break; } continue; }
      if (c * r > best_area && c <= 400 && r <= 200) { best = m; best_area = c * r; }
    }
    if ((UINTN)g_st->ConOut->Mode->Mode != best) g_st->ConOut->SetMode(g_st->ConOut, best);
  }
  g_st->ConOut->ClearScreen(g_st->ConOut);
  read_console_size();
}

void plat_screen_size(int *cols, int *rows) { *cols = g_cols; *rows = g_rows; }

void plat_cls(void) {
  g_st->ConOut->ClearScreen(g_st->ConOut);
  if (g_display && g_display->Mode && g_display->Mode->Info && g_display->Blt) {
    GOP_PIXEL bg = {0x00, 0x00, 0x00, 0xFF};
    g_display->Blt(g_display, &bg, 0, 0, 0, 0, 0,
                   g_display->Mode->Info->HorizontalResolution,
                   g_display->Mode->Info->VerticalResolution, 0);
  }
}

void plat_color(int c) {
  static const UINTN attr[] = {0x07, 0x1F, 0x70, 0x08, 0x0C, 0x0A};
  g_st->ConOut->SetAttribute(g_st->ConOut, attr[c]);
}

void plat_puts(const char *s) {
  CHAR16 buf[96]; int n = 0;
  for (; *s; s++) {
    if (n > 90) { buf[n] = 0; g_st->ConOut->OutputString(g_st->ConOut, buf); n = 0; }
    if (*s == '\n') buf[n++] = '\r';
    buf[n++] = (CHAR16)(u8)*s;
  }
  buf[n] = 0;
  g_st->ConOut->OutputString(g_st->ConOut, buf);
}

int plat_key_poll(Key *k) {
  EFI_INPUT_KEY ek;
  if (g_st->ConIn->ReadKeyStroke(g_st->ConIn, &ek) != EFI_SUCCESS) return 0;
  k->ch = 0; k->code = KEY_NONE;
  switch (ek.ScanCode) {
    case 1: k->code = KEY_UP; return 1;
    case 2: k->code = KEY_DOWN; return 1;
    case 3: k->code = KEY_RIGHT; return 1;
    case 4: k->code = KEY_LEFT; return 1;
    case 0x17: k->code = KEY_ESC; return 1;
  }
  if (ek.UnicodeChar == '\r' || ek.UnicodeChar == '\n') k->code = KEY_ENTER;
  else if (ek.UnicodeChar == 0x1B) k->code = KEY_ESC;
  else if (ek.UnicodeChar >= 32 && ek.UnicodeChar < 127) { k->code = KEY_CHAR; k->ch = (char)ek.UnicodeChar; }
  else return 0;
  return 1;
}

void plat_sleep_ms(u32 ms) { BS->Stall((UINTN)ms * 1000); }

/* ---- volumes and files ---- */
static void to_wide(const char *s, CHAR16 *out, usize cap) {
  usize i = 0;
  for (; s[i] && i + 1 < cap; i++) out[i] = (CHAR16)(u8)s[i];
  out[i] = 0;
}

static EFI_FILE *open_root(int vol) {
  EFI_SIMPLE_FS *fs = NULL; EFI_FILE *root = NULL;
  if (vol < 0 || vol >= g_nvols) return NULL;
  if (BS->HandleProtocol(g_vols[vol], &g_simple_fs, (void **)&fs) != EFI_SUCCESS) return NULL;
  if (fs->OpenVolume(fs, &root) != EFI_SUCCESS) return NULL;
  return root;
}

int plat_volume_count(void) { return g_nvols; }
int plat_self_volume(void) { return g_self; }

void plat_volume_desc(int vol, char *buf, usize cap) {
  EFI_BLOCK_IO *bio = NULL;
  buf[0] = 0;
  str_append(buf, cap, "Volume "); str_append_u(buf, cap, (u64)vol);
  if (vol == g_self) str_append(buf, cap, " (boot)");
  if (BS->HandleProtocol(g_vols[vol], &g_block_io, (void **)&bio) == EFI_SUCCESS && bio->Media) {
    str_append(buf, cap, ", ");
    str_append_u(buf, cap, ((bio->Media->LastBlock + 1) * bio->Media->BlockSize) >> 20);
    str_append(buf, cap, " MiB");
    if (bio->Media->RemovableMedia) str_append(buf, cap, ", removable");
  }
}

int plat_list_dir(int vol, const char *path, DirItem *items, int max) {
  static u8 info[640] __attribute__((aligned(8)));
  CHAR16 wpath[MAX_PATH_W]; EFI_FILE *root = open_root(vol), *dir = NULL;
  int count = 0;
  if (!root) return 0;
  to_wide(path, wpath, MAX_PATH_W);
  if (root->Open(root, &dir, wpath, EFI_FILE_MODE_READ, 0) == EFI_SUCCESS) {
    for (;;) {
      UINTN size = sizeof(info);
      if (dir->Read(dir, &size, info) != EFI_SUCCESS || size == 0) break;
      CHAR16 *name = (CHAR16 *)(info + 80);
      u64 attr = rd64(info + 72);
      if (name[0] == '.' && (name[1] == 0 || (name[1] == '.' && name[2] == 0))) continue;
      if (count >= max) break;
      usize i = 0;
      for (; name[i] && i + 1 < PLAT_DIR_ENTRY_NAME; i++) items[count].name[i] = name[i] < 128 ? (char)name[i] : '?';
      items[count].name[i] = 0;
      items[count].is_dir = (attr & EFI_FILE_DIRECTORY) != 0;
      count++;
    }
    dir->Close(dir);
  }
  root->Close(root);
  return count;
}

int plat_read_file(int vol, const char *path, void *buf, usize cap, usize *got, usize *file_size) {
  CHAR16 wpath[MAX_PATH_W]; EFI_FILE *root = open_root(vol), *f = NULL;
  int rc = 1;
  if (!root) return 1;
  to_wide(path, wpath, MAX_PATH_W);
  if (root->Open(root, &f, wpath, EFI_FILE_MODE_READ, 0) == EFI_SUCCESS) {
    u8 info[512] __attribute__((aligned(8))); UINTN isz = sizeof(info), n = cap;
    if (file_size) {
      *file_size = 0;
      if (f->GetInfo(f, &g_file_info, &isz, info) == EFI_SUCCESS) *file_size = (usize)rd64(info + 8);
    }
    if (f->Read(f, &n, buf) == EFI_SUCCESS) { if (got) *got = n; rc = 0; }
    f->Close(f);
  }
  root->Close(root);
  return rc;
}

int plat_write_file(int vol, const char *path, const void *data, usize len) {
  CHAR16 wpath[MAX_PATH_W], wdir[MAX_PATH_W]; EFI_FILE *root = open_root(vol), *f = NULL, *d = NULL;
  int rc = 1;
  if (!root) return 1;
  usize last = 0;
  for (usize i = 0; path[i]; i++) if (path[i] == '\\') last = i;
  if (last > 0) {
    char dir[MAX_PATH_W]; str_copy(dir, sizeof(dir), path); dir[last] = 0;
    to_wide(dir, wdir, MAX_PATH_W);
    if (root->Open(root, &d, wdir, EFI_FILE_MODE_READ | EFI_FILE_MODE_WRITE | EFI_FILE_MODE_CREATE, EFI_FILE_DIRECTORY) == EFI_SUCCESS) d->Close(d);
  }
  to_wide(path, wpath, MAX_PATH_W);
  if (root->Open(root, &f, wpath, EFI_FILE_MODE_READ | EFI_FILE_MODE_WRITE, 0) == EFI_SUCCESS) f->Delete(f);
  f = NULL;
  if (root->Open(root, &f, wpath, EFI_FILE_MODE_READ | EFI_FILE_MODE_WRITE | EFI_FILE_MODE_CREATE, 0) == EFI_SUCCESS) {
    UINTN n = len;
    if (f->Write(f, &n, (void *)data) == EFI_SUCCESS && n == len) rc = 0;
    if (f->Flush) f->Flush(f);
    f->Close(f);
  }
  root->Close(root);
  return rc;
}

static void hex(char *buf, usize cap, u64 v) {
  static const char d[] = "0123456789abcdef";
  char t[19] = "0x"; int n = 2;
  for (int s = 60; s >= 0; s -= 4) if (n > 2 || (v >> s) || s == 0) t[n++] = d[(v >> s) & 15];
  t[n] = 0; str_append(buf, cap, t);
}

void plat_load_options(char *buf, usize cap) { str_copy(buf, cap, g_own_opts); }

int plat_chainload(int vol, const char *path, const char *opts, char *err, usize cap) {
  EFI_DEVICE_PATH *dp = NULL; EFI_HANDLE img = NULL; u8 *node = NULL;
  usize plen = str_len(path);
  if (BS->HandleProtocol(g_vols[vol], &g_device_path, (void **)&dp) != EFI_SUCCESS || !dp) {
    str_copy(err, cap, "volume has no device path"); return 1;
  }
  usize dlen = 0;
  while (!(dp->Type == 0x7f && dp->SubType == 0xff)) {
    u16 l = (u16)(((u8 *)dp)[2] | (((u8 *)dp)[3] << 8));
    if (l < 4 || dlen > 4096) { str_copy(err, cap, "malformed device path"); return 1; }
    dlen += l; dp = (EFI_DEVICE_PATH *)((u8 *)dp + l);
  }
  EFI_DEVICE_PATH *start = (EFI_DEVICE_PATH *)((u8 *)dp - dlen);
  usize flen = 4 + (plen + 1) * 2, total = dlen + flen + 4;
  if (BS->AllocatePool(2, total, (void **)&node) != EFI_SUCCESS) { str_copy(err, cap, "out of memory"); return 1; }
  memcpy(node, start, dlen);
  u8 *f = node + dlen; f[0] = 4; f[1] = 4; f[2] = (u8)flen; f[3] = (u8)(flen >> 8);
  CHAR16 *w = (CHAR16 *)(f + 4); /* node start is 2-byte aligned */
  for (usize i = 0; i <= plen; i++) w[i] = (CHAR16)(u8)path[i];
  u8 *e = f + flen; e[0] = 0x7f; e[1] = 0xff; e[2] = 4; e[3] = 0;
  EFI_STATUS s = BS->LoadImage(0, g_image, node, NULL, 0, &img);
  BS->FreePool(node);
  if (s != EFI_SUCCESS) {
    str_copy(err, cap, "LoadImage failed: "); hex(err, cap, s);
    if (s == EFI_ERR(26)) str_append(err, cap, " (security violation)");
    return 1;
  }
  if (opts[0]) {
    EFI_LOADED_IMAGE *li = NULL; CHAR16 *w16 = NULL; usize ol = str_len(opts);
    if (BS->HandleProtocol(img, &g_loaded_image, (void **)&li) == EFI_SUCCESS && li &&
        BS->AllocatePool(2, (ol + 1) * 2, (void **)&w16) == EFI_SUCCESS) {
      for (usize i = 0; i <= ol; i++) w16[i] = (CHAR16)(u8)opts[i];
      li->LoadOptions = w16; li->LoadOptionsSize = (u32)((ol + 1) * 2);
    }
  }
  plat_color(COLOR_NORMAL);
  s = BS->StartImage(img, NULL, NULL);
  BS->UnloadImage(img);
  str_copy(err, cap, "image returned with status "); hex(err, cap, s);
  return 1;
}

/* ---- system information ---- */
int plat_disk_count(void) { return g_ndisks; }

void plat_disk_info(int idx, char *buf, usize cap) {
  static u8 sector[4096] __attribute__((aligned(4096)));
  EFI_BLOCK_IO *bio = NULL; const char *table = "no table";
  buf[0] = 0;
  str_append(buf, cap, "Disk "); str_append_u(buf, cap, (u64)idx); str_append(buf, cap, ": ");
  if (BS->HandleProtocol(g_disks[idx], &g_block_io, (void **)&bio) != EFI_SUCCESS) { str_append(buf, cap, "unreadable"); return; }
  str_append_u(buf, cap, ((bio->Media->LastBlock + 1) * bio->Media->BlockSize) >> 20); str_append(buf, cap, " MiB, ");
  if (bio->Media->BlockSize <= sizeof(sector) && bio->Media->LastBlock >= 1) {
    if (bio->ReadBlocks(bio, bio->Media->MediaId, 1, bio->Media->BlockSize, sector) == EFI_SUCCESS && !memcmp(sector, "EFI PART", 8)) table = "GPT";
    else if (bio->ReadBlocks(bio, bio->Media->MediaId, 0, bio->Media->BlockSize, sector) == EFI_SUCCESS && sector[510] == 0x55 && sector[511] == 0xAA) table = "MBR";
  }
  str_append(buf, cap, table);
  if (bio->Media->RemovableMedia) str_append(buf, cap, ", removable");
}

void plat_sysinfo(char *buf, usize cap) {
  buf[0] = 0;
  str_append(buf, cap, "  Firmware: ");
  for (CHAR16 *v = g_st->FirmwareVendor; v && *v; v++) { char c[2] = {*v < 128 ? (char)*v : '?', 0}; str_append(buf, cap, c); }
  str_append(buf, cap, "\n  UEFI:     ");
  str_append_u(buf, cap, g_st->Hdr.Revision >> 16); str_append(buf, cap, ".");
  str_append_u(buf, cap, (((g_st->Hdr.Revision & 0xFFFF) * 0xCCCDu) >> 19));
  str_append(buf, cap, "\n  CPU:      " PAI_ARCH_NAME);
}

void plat_reboot(void) {
  typedef void (EFIAPI *ResetFn)(u32, EFI_STATUS, UINTN, void *);
  ((ResetFn)g_st->RuntimeServices[24 / sizeof(void *) + 10])(0, 0, 0, NULL);
}
