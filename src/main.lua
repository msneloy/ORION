-- ORION: Optical Relay for Information and Operational Navigation.

local cfg = require("config").load()

require("wifi_ap").start(cfg)
require("dns").start()
require("relay").init(cfg)
local job = require("job")
require("httpd").start(cfg)
job.resume(cfg)
collectgarbage()
