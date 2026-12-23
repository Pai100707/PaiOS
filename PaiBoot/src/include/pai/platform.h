/* Platform abstraction. Each firmware backend implements this interface. */
#ifndef PAI_PLATFORM_H
#define PAI_PLATFORM_H
#include "types.h"

#define KEY_NONE 0
#define KEY_UP 1
#define KEY_DOWN 2
#define KEY_RIGHT 3
#define KEY_LEFT 4
#define KEY_ESC 5
#define KEY_ENTER 6
#define KEY_CHAR 7

typedef struct { int code; char ch; } Key;

#define COLOR_NORMAL 0
#define COLOR_TITLE 1
#define COLOR_SELECT 2
#define COLOR_DIM 3
#define COLOR_ERROR 4
#define COLOR_OK 5

#define PLAT_DIR_ENTRY_NAME 64
typedef struct { char name[PLAT_DIR_ENTRY_NAME]; int is_dir; } DirItem;

/* Console */
void plat_cls(void);
void plat_console_setup(int max);
void plat_screen_size(int *cols, int *rows);
void plat_color(int color);
void plat_puts(const char *s);
int plat_key_poll(Key *key);
void plat_sleep_ms(u32 ms);

/* Volumes (file systems the firmware can read) */
int plat_volume_count(void);
int plat_self_volume(void);
void plat_volume_desc(int vol, char *buf, usize cap);
int plat_list_dir(int vol, const char *path, DirItem *items, int max);
/* Returns 0 on success. Reads up to cap bytes, reports total file size. */
int plat_read_file(int vol, const char *path, void *buf, usize cap, usize *got, usize *file_size);
/* Writes (creates/truncates) a file. Only called on explicit user save. */
int plat_write_file(int vol, const char *path, const void *data, usize len);
/* Loads and starts an EFI image; returns only on failure. */
int plat_chainload(int vol, const char *path, const char *load_options, char *err, usize err_cap);
void plat_load_options(char *buf, usize cap);

/* System */
void plat_disk_info(int index, char *buf, usize cap);
int plat_disk_count(void);
void plat_sysinfo(char *buf, usize cap);
void plat_reboot(void);
#endif
