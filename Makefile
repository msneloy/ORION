# ORION build, test and flash.  Run `make` for the list of targets.
#
# Needs: lua-5.1, busted, luacheck, luacov (LuaRocks), esptool (pip),
#        git, gzip, podman or docker for the firmware build, and
#        ImageMagick for `make social` only.

# ---- Pinned inputs (change deliberately, then rebuild) -----------------------
NODEMCU_REPO   := https://github.com/nodemcu/nodemcu-firmware.git
NODEMCU_COMMIT := c8faff28e7e1676c7d14ece13e2cbb293860337e
NODEMCU_IMAGE  := docker.io/marcelstoer/nodemcu-build@sha256:27eeca6ee8a71e68da763bf97db799b1901b3a38f5641b92e2894b6beb43299e

# ---- Tools and settings --------------------------------------------------------
LUA       ?= lua-5.1
BUSTED    ?= busted
LUACHECK  ?= luacheck
LUACOV    ?= luacov
ESPTOOL   ?= esptool --chip esp8266
CONTAINER ?= $(shell command -v podman || command -v docker)
PORT      ?= /dev/ttyUSB0
BAUD      ?= 460800
VERSION   ?= $(shell git describe --tags --always --dirty 2>/dev/null || echo dev)

BUILD := build
SRC   := $(BUILD)/nodemcu-firmware
FW    := $(BUILD)/nodemcu.bin
LUAC  := $(BUILD)/luac.cross
LFS   := $(BUILD)/lfs.img
IMAGE := $(BUILD)/orion.bin
SITE  := $(BUILD)/site
LUA_SRC := $(wildcard src/*.lua)

# Where the firmware will put the Lua Flash Store, read from the partition
# table inside the image (tools/lfs_offset.lua); luac.cross -a wants it as a
# mapped address.
LFS_OFFSET = $$($(LUA) tools/lfs_offset.lua $(FW))
LFS_ADDR   = $$(printf '0x%x' $$(( 0x40200000 + $(LFS_OFFSET) )))
FLASH_ARGS := --flash-mode dout --flash-size 1MB

.DEFAULT_GOAL := help
.PHONY: help check test lint coverage hil firmware lfs image site social flash flash-clean update clean distclean FORCE

help: ## Show this help
	@grep -hE '^[a-z-]+:.*## ' $(MAKEFILE_LIST) | awk -F':.*## ' '{printf "  make %-12s %s\n", $$1, $$2}'

# ---- Quality -------------------------------------------------------------------
check: lint test ## Lint and test (what CI runs)

test: ## Run the unit tests (busted)
	$(BUSTED)

lint: ## Static analysis (luacheck)
	$(LUACHECK) src spec tools

coverage: ## Unit tests with a coverage report (luacov)
	rm -f luacov.stats.out luacov.report.out
	$(BUSTED) --coverage
	$(LUACOV)
	@sed -n '/^Summary/,$$p' luacov.report.out

# ---- Hardware-in-the-loop tests (board attached; see hil/README.md) ----------
# Not part of `check`: CI has no board. Uses .venv if it exists.
HIL_PY   ?= $(if $(wildcard .venv/bin/python),.venv/bin/python,python3)
HIL_ARGS ?=

hil: ## Hardware-in-the-loop tests on the attached board (HIL_ARGS=... for pytest)
	$(HIL_PY) -m pytest hil --port $(PORT) --junitxml=hil/report.xml $(HIL_ARGS)

# ---- Firmware: NodeMCU at a pinned commit, our module/LFS config -------------
firmware: $(FW) ## Build the NodeMCU firmware and luac.cross in a container

$(SRC)/.git/HEAD:
	mkdir -p $(SRC)
	git -C $(SRC) init -q
	git -C $(SRC) fetch -q --depth 1 $(NODEMCU_REPO) $(NODEMCU_COMMIT)
	git -C $(SRC) checkout -q FETCH_HEAD
	git -C $(SRC) submodule update -q --init --recursive --depth 1

$(FW) $(LUAC) &: $(SRC)/.git/HEAD firmware/config/user_config.h firmware/config/user_modules.h
	cp firmware/config/user_config.h firmware/config/user_modules.h $(SRC)/app/include/
	$(CONTAINER) run --rm -e IMAGE_NAME=orion -v "$(CURDIR)/$(SRC)":/opt/nodemcu-firmware:Z \
		$(NODEMCU_IMAGE) build
	cp $(SRC)/bin/nodemcu_float_orion.bin $(FW)
	cp $(SRC)/luac.cross $(LUAC)

# ---- ORION: code, page and version compiled into one LFS image ---------------
$(BUILD)/version.lua: FORCE
	@mkdir -p $(BUILD)
	@echo 'return "$(VERSION)"' > $@.tmp
	@cmp -s $@.tmp $@ && rm $@.tmp || mv $@.tmp $@

$(BUILD)/www.lua: www/index.html tools/embed.lua
	@mkdir -p $(BUILD)
	gzip -9 -n -c www/index.html > $(BUILD)/index.html.gz
	$(LUA) tools/embed.lua $(BUILD)/index.html.gz $@

lfs: $(LFS) ## Compile the Lua code, web page and version into the LFS image

$(LFS): $(LUA_SRC) $(BUILD)/www.lua $(BUILD)/version.lua $(FW) $(LUAC) tools/lfs_offset.lua
	$(LUAC) -f -m 0x10000 -a $(LFS_ADDR) -o $@ $(LUA_SRC) $(BUILD)/www.lua $(BUILD)/version.lua
	@echo "LFS image for flash offset $(LFS_OFFSET): $$(stat -c %s $@) of 65536 bytes"

image: $(IMAGE) ## One flashable image: firmware + LFS (settings area untouched)

$(IMAGE): $(FW) $(LFS)
	$(ESPTOOL) merge-bin $(FLASH_ARGS) -o $@ 0x0 $(FW) $(LFS_OFFSET) $(LFS)

site: $(IMAGE) site/index.html ## Web flasher page (ESP Web Tools) for GitHub Pages
	rm -rf $(SITE) && mkdir -p $(SITE)
	cp site/index.html $(IMAGE) $(SITE)/
	sed 's/@VERSION@/$(VERSION)/' site/manifest.json > $(SITE)/manifest.json

social: $(BUILD)/social-preview.png ## Render the GitHub social preview PNG (ImageMagick)

# GitHub's recommended 1280x640: the dashboard screenshot, scaled to fit and
# padded with the page's background colour (--bg in www/index.html).
$(BUILD)/social-preview.png: docs/dashboard-transmit.png
	@mkdir -p $(BUILD)
	magick $< -resize 1280x640 -background '#06090c' -gravity center -extent 1280x640 -strip $@

# ---- Device --------------------------------------------------------------------
flash: $(IMAGE) ## Flash firmware + ORION, keeping saved settings
	$(ESPTOOL) --port $(PORT) --baud $(BAUD) write-flash $(FLASH_ARGS) 0x0 $(IMAGE)

flash-clean: $(IMAGE) ## Erase the whole chip, then flash (factory state)
	$(ESPTOOL) --port $(PORT) --baud $(BAUD) erase-flash
	$(ESPTOOL) --port $(PORT) --baud $(BAUD) write-flash $(FLASH_ARGS) 0x0 $(IMAGE)

update: $(LFS) ## Flash only the ORION code (fast; firmware and settings kept)
	$(ESPTOOL) --port $(PORT) --baud $(BAUD) write-flash $(LFS_OFFSET) $(LFS)

clean: ## Remove ORION build outputs (keeps the firmware build)
	rm -f $(LFS) $(IMAGE) $(BUILD)/www.lua $(BUILD)/version.lua $(BUILD)/index.html.gz
	rm -rf $(SITE) luacov.stats.out luacov.report.out

distclean: clean ## Remove everything, including the firmware build
	rm -rf $(BUILD)
