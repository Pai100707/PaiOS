/* Firmware independent entry point called by each platform backend. */
#include <pai/core.h>
#include <pai/str.h>
#include <pai/platform.h>

void pai_main(void) {
  static PaiState state;
  memset(&state, 0, sizeof(state));
  config_load(&state);
  plat_console_setup(state.cfg.console_max);
  tui_run(&state);
}
