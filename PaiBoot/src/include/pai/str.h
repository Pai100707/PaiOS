/* Minimal string and memory helpers (no libc available). */
#ifndef PAI_STR_H
#define PAI_STR_H
#include "types.h"
void *memcpy(void *d, const void *s, usize n);
void *memset(void *d, int c, usize n);
void *memmove(void *d, const void *s, usize n);
int memcmp(const void *a, const void *b, usize n);
usize str_len(const char *s);
int str_eq(const char *a, const char *b);
int str_eq_nocase(const char *a, const char *b);
int str_ends_nocase(const char *s, const char *suffix);
int str_starts_nocase(const char *s, const char *prefix);
void str_copy(char *dst, usize cap, const char *src);
void str_append(char *dst, usize cap, const char *src);
void str_append_u(char *dst, usize cap, u64 value);
char *str_trim(char *s);
#endif
