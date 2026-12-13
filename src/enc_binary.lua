-- Machine-readable optical framing, for a photodiode/phototransistor receiver.
--
-- Frame bytes: 0x55 0x55 (preamble), 0x02 (STX), payload..., 0x03 (ETX),
--              XOR of all payload bytes (checksum).
--
-- "uart"       Asynchronous 8N1, LSB first. Light ON = logic 0, OFF = logic 1
--              (idle dark = mark). A phototransistor with a pull-up resistor
--              wired straight to a UART RX pin at the same baud decodes it.
--              1 unit = 1 bit time.
-- "manchester" IEEE 802.3 convention, LSB first: bit 0 = ON->OFF,
--              bit 1 = OFF->ON. Self-clocking, DC balanced.
--              1 unit = half a bit time.

local kstr = require("kstr")

local function uart_byte(c)
  local b = kstr.new()
  kstr.emit(b, true, 1) -- start bit (logic 0 = ON)
  for _ = 1, 8 do
    kstr.emit(b, c % 2 == 0, 1)
    c = math.floor(c / 2)
  end
  kstr.emit(b, false, 1) -- stop bit
  return kstr.done(b)
end

local function manchester_byte(c)
  local b = kstr.new()
  for _ = 1, 8 do
    local one = c % 2 == 1
    kstr.emit(b, not one, 1)
    kstr.emit(b, one, 1)
    c = math.floor(c / 2)
  end
  return kstr.done(b)
end

-- Streaming encoder (see kstr.lua): idle, one piece per frame byte, idle.
return function(text, kind)
  local x = 0
  for i = 1, #text do x = bit.bxor(x, text:byte(i)) end
  local frame = "\85\85\2" .. text .. "\3" .. string.char(x)
  local byte_fn = kind == "manchester" and manchester_byte or uart_byte
  local idle = kind == "manchester" and 8 or 10
  local i, n = -1, #frame

  local function next_piece()
    i = i + 1
    if i == 0 or i == n + 1 then return kstr.seg(false, idle) end
    if i > n then return nil end
    return byte_fn(frame:byte(i))
  end

  return next_piece, n + 2
end
