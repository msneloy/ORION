-- Captive-portal DNS: answers every A query with the access point address,
-- so phones joining the network open the ORION page automatically.

local M = {}

-- Build a response for one query packet (pure function, unit tested).
function M.answer(d)
  if #d < 17 then return nil end
  if bit.band(d:byte(3), 0x80) ~= 0 then return nil end -- not a query
  local i = 13
  while i <= #d do
    local l = d:byte(i)
    if l == 0 then break end
    if l >= 0xC0 then return nil end -- compression in a question: ignore
    i = i + l + 1
  end
  if i + 4 > #d then return nil end
  local qtype = d:byte(i + 1) * 256 + d:byte(i + 2)
  local q = d:sub(13, i + 4)
  local hdr = d:sub(1, 2) .. "\129\128\0\1"
  if qtype == 1 then
    return hdr .. "\0\1\0\0\0\0" .. q ..
      "\192\12\0\1\0\1\0\0\0\60\0\4\192\168\4\1"
  end
  return hdr .. "\0\0\0\0\0\0" .. q -- no AAAA etc.: empty NOERROR
end

function M.start()
  local s = net.createUDPSocket()
  s:on("receive", function(sock, d, port, ip)
    local r = M.answer(d)
    if r then sock:send(port, ip, r) end
  end)
  s:listen(53)
  M.sock = s
end

return M
