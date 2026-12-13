-- luacheck configuration. NodeMCU firmware modules are globals on the chip.
std = "lua51"
max_line_length = 120
exclude_files = { "build/" }

local nodemcu = { "bit", "encoder", "file", "gpio", "net", "node", "sjson", "tmr", "wifi" }

files["src"] = {
  read_globals = nodemcu,
  globals = { "ORION_ABORT" }, -- typed at the prompt to stop booting
}
files["spec"] = {
  std = "+busted",
  -- The helper installs mock NodeMCU modules and test clock state as globals.
  globals = { "bit", "encoder", "file", "gpio", "net", "node", "sjson", "tmr", "wifi",
    "nodemcu_mock" },
}
