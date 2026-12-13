# Third-party software

ORION's own code is MIT licensed (see `LICENSE`). The released flash image
`orion.bin` also contains the following software, built from source at the
commit pinned in the `Makefile`:

| Component | License | Source |
|---|---|---|
| NodeMCU firmware (Lua 5.1 runtime and modules) | MIT | <https://github.com/nodemcu/nodemcu-firmware> |
| Espressif ESP8266 NONOS SDK 3.0 (bundled by NodeMCU) | ESPRESSIF MIT License | <https://github.com/espressif/ESP8266_NONOS_SDK> |
| lwIP TCP/IP stack (bundled by NodeMCU) | BSD 3-Clause | <https://savannah.nongnu.org/projects/lwip/> |

The web flasher page loads, but does not redistribute,
[ESP Web Tools](https://github.com/esphome/esp-web-tools) (Apache-2.0).

Build and test tools (not distributed): esptool (GPL-2.0), busted, luassert,
luacheck and luacov (MIT), and the `marcelstoer/nodemcu-build` container image.
