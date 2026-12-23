#include <pai/str.h>

/* Compilers may emit these calls even in freestanding mode. */
void *memcpy(void *d, const void *s, usize n) {
  u8 *dp = d; const u8 *sp = s;
  while (n--) *dp++ = *sp++;
  return d;
}
void *memset(void *d, int c, usize n) {
  u8 *dp = d;
  while (n--) *dp++ = (u8)c;
  return d;
}
void *memmove(void *d, const void *s, usize n) {
  u8 *dp = d; const u8 *sp = s;
  if (dp < sp) { while (n--) *dp++ = *sp++; }
  else { dp += n; sp += n; while (n--) *--dp = *--sp; }
  return d;
}
int memcmp(const void *a, const void *b, usize n) {
  const u8 *x = a, *y = b;
  for (; n; n--, x++, y++) if (*x != *y) return *x - *y;
  return 0;
}

static char lower(char c) { return (c >= 'A' && c <= 'Z') ? (char)(c + 32) : c; }

usize str_len(const char *s) { usize n = 0; while (s[n]) n++; return n; }
int str_eq(const char *a, const char *b) {
  while (*a && *a == *b) { a++; b++; }
  return *a == *b;
}
int str_eq_nocase(const char *a, const char *b) {
  while (*a && lower(*a) == lower(*b)) { a++; b++; }
  return lower(*a) == lower(*b);
}
int str_starts_nocase(const char *s, const char *p) {
  while (*p) { if (lower(*s) != lower(*p)) return 0; s++; p++; }
  return 1;
}
int str_ends_nocase(const char *s, const char *suf) {
  usize a = str_len(s), b = str_len(suf);
  return a >= b && str_eq_nocase(s + a - b, suf);
}
void str_copy(char *dst, usize cap, const char *src) {
  usize i = 0;
  if (!cap) return;
  for (; src[i] && i + 1 < cap; i++) dst[i] = src[i];
  dst[i] = 0;
}
void str_append(char *dst, usize cap, const char *src) {
  usize n = str_len(dst);
  if (n < cap) str_copy(dst + n, cap - n, src);
}
/* Division-free so 32-bit targets need no runtime library. */
void str_append_u(char *dst, usize cap, u64 value) {
  static const u32 pow10[] = {1000000000u, 100000000u, 10000000u, 1000000u, 100000u, 10000u, 1000u, 100u, 10u, 1u};
  u32 x = value > 0xFFFFFFFFull ? 0xFFFFFFFFu : (u32)value;
  char tmp[12]; int n = 0, started = 0;
  for (int i = 0; i < 10; i++) {
    int d = 0;
    while (x >= pow10[i]) { x -= pow10[i]; d++; }
    if (d || started || pow10[i] == 1) { tmp[n++] = (char)('0' + d); started = 1; }
  }
  tmp[n] = 0;
  str_append(dst, cap, tmp);
}
char *str_trim(char *s) {
  while (*s == ' ' || *s == '\t' || *s == '\r') s++;
  usize n = str_len(s);
  while (n && (s[n - 1] == ' ' || s[n - 1] == '\t' || s[n - 1] == '\r' || s[n - 1] == '\n')) s[--n] = 0;
  return s;
}
