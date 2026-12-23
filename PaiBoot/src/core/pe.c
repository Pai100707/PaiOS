/* Validation of PE/COFF images before they are executed. */
#include <pai/core.h>

static u32 rd32(const u8 *p) { return p[0] | (p[1] << 8) | (p[2] << 16) | ((u32)p[3] << 24); }
static u16 rd16(const u8 *p) { return (u16)(p[0] | (p[1] << 8)); }

const char *pe_check(const u8 *buf, usize len, u16 machine) {
  if (len < 0x40) return "file too small";
  if (buf[0] != 'M' || buf[1] != 'Z') return "missing MZ header";
  u32 pe = rd32(buf + 0x3C);
  if (pe < 0x40 || (usize)pe + 24 + 96 > len) return "PE header out of bounds";
  if (buf[pe] != 'P' || buf[pe + 1] != 'E' || buf[pe + 2] || buf[pe + 3]) return "missing PE signature";
  if (rd16(buf + pe + 4) != machine) return "wrong CPU architecture";
  if (rd16(buf + pe + 24) != PAI_PE_MAGIC) return "wrong PE image format";
  if (rd16(buf + pe + 24 + 68) != 10) return "not an EFI application";
  return NULL;
}
