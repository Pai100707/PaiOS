/* Minimal UEFI definitions (UEFI spec 2.x). Only what PaiBoot uses. */
#ifndef PAI_EFI_H
#define PAI_EFI_H
#include <pai/types.h>

typedef usize UINTN; typedef usize EFI_STATUS; typedef void *EFI_HANDLE;
typedef u16 CHAR16; typedef u8 BOOLEAN;
#if defined(PAI_ARCH_X86_64)
#define EFIAPI __attribute__((ms_abi))
#else
#define EFIAPI
#endif
#define EFI_SUCCESS ((EFI_STATUS)0)
#define EFI_ERR(x) ((EFI_STATUS)(x) | ((EFI_STATUS)1 << (sizeof(EFI_STATUS) * 8 - 1)))
#define EFI_NOT_READY EFI_ERR(6)
#define EFI_BUFFER_TOO_SMALL EFI_ERR(5)

typedef struct { u32 a; u16 b, c; u8 d[8]; } EFI_GUID;
typedef struct { u64 Signature; u32 Revision, HeaderSize, CRC32, Reserved; } EFI_TABLE_HEADER;
typedef struct { u16 ScanCode; CHAR16 UnicodeChar; } EFI_INPUT_KEY;

typedef struct EFI_SIMPLE_TEXT_INPUT {
  EFI_STATUS (EFIAPI *Reset)(struct EFI_SIMPLE_TEXT_INPUT *, BOOLEAN);
  EFI_STATUS (EFIAPI *ReadKeyStroke)(struct EFI_SIMPLE_TEXT_INPUT *, EFI_INPUT_KEY *);
  void *WaitForKey;
} EFI_SIMPLE_TEXT_INPUT;

typedef struct { i32 MaxMode, Mode, Attribute, CursorColumn, CursorRow; BOOLEAN CursorVisible; } EFI_TEXT_MODE;

typedef struct EFI_SIMPLE_TEXT_OUTPUT {
  void *Reset;
  EFI_STATUS (EFIAPI *OutputString)(struct EFI_SIMPLE_TEXT_OUTPUT *, CHAR16 *);
  void *TestString;
  EFI_STATUS (EFIAPI *QueryMode)(struct EFI_SIMPLE_TEXT_OUTPUT *, UINTN, UINTN *, UINTN *);
  EFI_STATUS (EFIAPI *SetMode)(struct EFI_SIMPLE_TEXT_OUTPUT *, UINTN);
  EFI_STATUS (EFIAPI *SetAttribute)(struct EFI_SIMPLE_TEXT_OUTPUT *, UINTN);
  EFI_STATUS (EFIAPI *ClearScreen)(struct EFI_SIMPLE_TEXT_OUTPUT *);
  void *SetCursorPosition;
  EFI_STATUS (EFIAPI *EnableCursor)(struct EFI_SIMPLE_TEXT_OUTPUT *, BOOLEAN);
  EFI_TEXT_MODE *Mode;
} EFI_SIMPLE_TEXT_OUTPUT;

typedef struct EFI_BOOT_SERVICES {
  EFI_TABLE_HEADER Hdr;
  void *RaiseTPL, *RestoreTPL, *AllocatePages, *FreePages, *GetMemoryMap;
  EFI_STATUS (EFIAPI *AllocatePool)(UINTN type, UINTN size, void **buf);
  EFI_STATUS (EFIAPI *FreePool)(void *buf);
  void *CreateEvent, *SetTimer, *WaitForEvent, *SignalEvent, *CloseEvent, *CheckEvent;
  void *InstallProtocolInterface, *ReinstallProtocolInterface, *UninstallProtocolInterface;
  EFI_STATUS (EFIAPI *HandleProtocol)(EFI_HANDLE, EFI_GUID *, void **);
  void *Reserved, *RegisterProtocolNotify, *LocateHandle, *LocateDevicePath, *InstallConfigurationTable;
  EFI_STATUS (EFIAPI *LoadImage)(BOOLEAN, EFI_HANDLE, void *, void *, UINTN, EFI_HANDLE *);
  EFI_STATUS (EFIAPI *StartImage)(EFI_HANDLE, UINTN *, CHAR16 **);
  void *Exit;
  EFI_STATUS (EFIAPI *UnloadImage)(EFI_HANDLE);
  void *ExitBootServices, *GetNextMonotonicCount;
  EFI_STATUS (EFIAPI *Stall)(UINTN);
  EFI_STATUS (EFIAPI *SetWatchdogTimer)(UINTN, u64, UINTN, CHAR16 *);
  EFI_STATUS (EFIAPI *ConnectController)(EFI_HANDLE, EFI_HANDLE *, void *, BOOLEAN);
  void *DisconnectController, *OpenProtocol, *CloseProtocol,
       *OpenProtocolInformation, *ProtocolsPerHandle;
  EFI_STATUS (EFIAPI *LocateHandleBuffer)(u32 search, EFI_GUID *, void *, UINTN *, EFI_HANDLE **);
} EFI_BOOT_SERVICES;

typedef struct {
  EFI_TABLE_HEADER Hdr;
  CHAR16 *FirmwareVendor; u32 FirmwareRevision;
  EFI_HANDLE ConIn_h; EFI_SIMPLE_TEXT_INPUT *ConIn;
  EFI_HANDLE ConOut_h; EFI_SIMPLE_TEXT_OUTPUT *ConOut;
  EFI_HANDLE StdErr_h; EFI_SIMPLE_TEXT_OUTPUT *StdErr;
  void **RuntimeServices; EFI_BOOT_SERVICES *BootServices;
} EFI_SYSTEM_TABLE;

typedef struct {
  u32 Revision; void *ParentHandle; EFI_SYSTEM_TABLE *SystemTable; EFI_HANDLE DeviceHandle;
  void *FilePath, *Reserved; u32 LoadOptionsSize; void *LoadOptions;
} EFI_LOADED_IMAGE;

typedef struct EFI_FILE {
  u64 Revision;
  EFI_STATUS (EFIAPI *Open)(struct EFI_FILE *, struct EFI_FILE **, CHAR16 *, u64, u64);
  EFI_STATUS (EFIAPI *Close)(struct EFI_FILE *);
  EFI_STATUS (EFIAPI *Delete)(struct EFI_FILE *);
  EFI_STATUS (EFIAPI *Read)(struct EFI_FILE *, UINTN *, void *);
  EFI_STATUS (EFIAPI *Write)(struct EFI_FILE *, UINTN *, void *);
  void *GetPosition, *SetPosition;
  EFI_STATUS (EFIAPI *GetInfo)(struct EFI_FILE *, EFI_GUID *, UINTN *, void *);
  void *SetInfo;
  EFI_STATUS (EFIAPI *Flush)(struct EFI_FILE *);
} EFI_FILE;

typedef struct EFI_SIMPLE_FS {
  u64 Revision;
  EFI_STATUS (EFIAPI *OpenVolume)(struct EFI_SIMPLE_FS *, EFI_FILE **);
} EFI_SIMPLE_FS;

typedef struct {
  u32 MediaId; u8 RemovableMedia, MediaPresent, LogicalPartition, ReadOnly, WriteCaching;
  u32 BlockSize, IoAlign; u64 LastBlock;
} EFI_BLOCK_IO_MEDIA;

typedef struct EFI_BLOCK_IO {
  u64 Revision; EFI_BLOCK_IO_MEDIA *Media; void *Reset;
  EFI_STATUS (EFIAPI *ReadBlocks)(struct EFI_BLOCK_IO *, u32, u64, UINTN, void *);
} EFI_BLOCK_IO;

typedef struct { u8 Type, SubType; u16 Length; } EFI_DEVICE_PATH;

#define EFI_FILE_MODE_READ 1ULL
#define EFI_FILE_MODE_WRITE 2ULL
#define EFI_FILE_MODE_CREATE 0x8000000000000000ULL
#define EFI_FILE_DIRECTORY 0x10ULL
#define EFI_ALL_HANDLES 0
#define EFI_BY_PROTOCOL 2
#endif
