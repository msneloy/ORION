local kstr = require("kstr")
local support = require("support")
local drain, levels = support.drain, support.levels

local function morse(s) return drain(require("enc_morse")(s)) end
local function tap(s) return drain(require("enc_tap")(s)) end
local function light(p) return drain(require("enc_light")(p)) end
local function binary(s, kind) return drain(require("enc_binary")(s, kind)) end

describe("kstr", function()
  it("splits segments longer than 26 units", function()
    local b = kstr.new()
    kstr.emit(b, true, 30)
    kstr.emit(b, false, 52)
    assert.equals("ZDzz", kstr.done(b))
  end)

  it("builds single segments and counts units", function()
    assert.equals("C", kstr.seg(true, 3))
    assert.equals(3 + 4, kstr.units("Cd"))
  end)
end)

describe("Morse encoder", function()
  it("encodes letters with 1/3/7 unit timing", function()
    assert.equals("AaAaAcCaCaCcAaAaAg", morse("sos"))
  end)

  it("runs prosigns together without letter gaps", function()
    assert.equals("AaAaAaCaCaCaAaAaAg", morse("<SOS>"))
    assert.equals("AaCaAaCaAgAg", morse("<AR> E"))
  end)

  it("collapses repeated spaces into one word gap", function()
    assert.equals("AgAg", morse("E E"))
    assert.equals("AgAg", morse("E   E"))
  end)

  it("makes PARIS exactly 50 units (the WPM standard)", function()
    assert.equals(50, kstr.units(morse("PARIS")))
  end)

  it("skips unknown characters", function()
    assert.equals("AcAg", morse("E#E"))
    assert.equals("", morse("###"))
  end)

  it("encodes digits and punctuation", function()
    assert.equals("AaAaAaAaAg", morse("5"))
    assert.equals("AaAaCaCaAaAg", morse("?"))
  end)

  it("streams one piece per input character", function()
    local next_piece, count = require("enc_morse")("AB")
    assert.equals(3, count)
    assert.equals("AaC", next_piece())
    assert.equals("cCaAaAaA", next_piece())
    assert.equals("g", next_piece())
    assert.is_nil(next_piece())
  end)

  it("streams 20,000 characters in small pieces", function()
    local next_piece = require("enc_morse")(string.rep("PARIS ", 4000))
    local units, longest = 0, 0
    for p in next_piece do
      longest = math.max(longest, #p)
      units = units + kstr.units(p)
    end
    assert.equals(50 * 4000, units)
    assert.is_true(longest <= 16)
  end)
end)

describe("tap code encoder", function()
  it("sends A as 1,1", function()
    assert.equals("AcAn", tap("a"))
  end)

  it("sends K as C", function()
    assert.equals("AcAaAaAn", tap("C"))
    assert.equals(tap("C"), tap("K"))
  end)

  it("sends Z as 5,5", function()
    assert.equals("AaAaAaAaAcAaAaAaAaAn", tap("Z"))
  end)

  it("uses a 14-unit word gap and spells out digits", function()
    assert.equals("AcAnAcAn", tap("A A"))
    assert.equals(tap("ONE"), tap("1"))
  end)
end)

describe("light rhythm encoder (IALA)", function()
  it("pads Fl to the period", function()
    assert.equals(100, kstr.units(light({ kind = "Fl", n = 1, period = 5 })))
  end)

  it("builds Fl(3) 15s as three 0.5 s flashes 1 s apart", function()
    local ks = light({ kind = "Fl", n = 3, period = 15 })
    assert.equals(300, kstr.units(ks))
    assert.equals("JtJtJ", ks:sub(1, 5))
  end)

  it("builds the south cardinal Q(6)+LFl 15s", function()
    local ks = light({ kind = "Q", n = 6, period = 15, lfl = true })
    assert.equals(300, kstr.units(ks))
    local lit = 0
    for _, on in ipairs(levels(ks)) do
      if on then lit = lit + 1 end
    end
    assert.equals(6 * 6 + 40, lit)
  end)

  it("builds continuous quick rhythms", function()
    assert.equals("Fn", light({ kind = "Q", n = 0 }))
    assert.equals("Df", light({ kind = "VQ", n = 0 }))
    assert.equals("Bc", light({ kind = "UQ", n = 0 }))
  end)

  it("builds Iso as half on, half off", function()
    assert.equals("ZNzn", light({ kind = "Iso", period = 4 }))
  end)

  it("builds Oc ending lit, starting with the eclipse", function()
    local ks = light({ kind = "Oc", n = 1, period = 4 })
    assert.equals(80, kstr.units(ks))
    assert.equals("t", ks:sub(1, 1))
  end)

  it("builds Mo(A) 6s", function()
    local ks = light({ kind = "Mo", letter = "a", period = 6 })
    assert.equals(120, kstr.units(ks))
    assert.equals("JjZ", ks:sub(1, 3))
  end)

  it("rejects unknown kinds", function()
    assert.has_error(function() require("enc_light")({ kind = "XX" }) end)
  end)
end)

describe("binary framing", function()
  local x = 0
  for c in ("HELLO"):gmatch(".") do x = bit.bxor(x, c:byte()) end
  local FRAME = "\85\85\2HELLO\3" .. string.char(x)

  it("decodes back as UART 8N1 (light on = logic 0)", function()
    local L = levels(binary("HELLO", "uart"))
    local out, i = {}, 1
    while i <= #L do
      if L[i] then -- start bit
        local c = 0
        for k = 0, 7 do
          if not L[i + 1 + k] then c = c + 2 ^ k end
        end
        assert.is_false(L[i + 9], "stop bit")
        out[#out + 1] = string.char(c)
        i = i + 10
      else
        i = i + 1
      end
    end
    assert.equals(FRAME, table.concat(out))
  end)

  it("decodes back as Manchester with a transition in every bit", function()
    local L = levels(binary("HELLO", "manchester"))
    assert.equals(8 + #FRAME * 16 + 8, #L)
    local out = {}
    for byte = 0, #FRAME - 1 do
      local c = 0
      for k = 0, 7 do
        local first, second = L[9 + byte * 16 + k * 2], L[10 + byte * 16 + k * 2]
        assert.are_not.equal(first, second)
        if second then c = c + 2 ^ k end
      end
      out[#out + 1] = string.char(c)
    end
    assert.equals(FRAME, table.concat(out))
  end)
end)
