local mock = nodemcu_mock

describe("job", function()
  local job, player
  local CFG = { min_unit = 40 }

  before_each(function()
    mock.reset()
    for _, m in ipairs({ "relay", "player", "job" }) do package.loaded[m] = nil end
    require("relay").init({ active_low = true })
    player = require("player")
    job = require("job")
  end)

  after_each(function() job.stop() end)

  it("defaults to 8 WPM (150 ms unit)", function()
    assert.equals(150, job.start({ mode = "morse", text = "E" }, CFG))
  end)

  it("derives the Morse unit from WPM", function()
    assert.equals(60, job.start({ mode = "morse", text = "E", wpm = 20 }, CFG))
  end)

  it("never goes below the configured shortest segment", function()
    assert.equals(40, job.start({ mode = "morse", text = "E", wpm = 40 }, CFG))
  end)

  it("uses a half-bit unit for Manchester", function()
    assert.equals(100, job.start({ mode = "manchester", text = "A", bit_ms = 200 }, CFG))
  end)

  it("plays light rhythms at 50 ms per unit, forever", function()
    assert.equals(50, job.start({ mode = "light", light = { kind = "F" }, ["repeat"] = 0 }, CFG))
    for _ = 1, 5 do assert.equals(1000, mock.tick()) end
    assert.equals("sending", player.state)
  end)

  it("rejects bad requests before anything plays", function()
    local bad = {
      { mode = "morse", text = "" },
      { mode = "nope", text = "x" },
      { mode = "morse", text = string.rep("E", 513) },
      { mode = "morse", text = "###" },
      { mode = "light", light = { kind = "XX" } },
    }
    for _, j in ipairs(bad) do
      assert.has_error(function() job.start(j, CFG) end)
    end
    assert.equals("idle", player.state)
  end)

  it("persists a job for resume and clears it on stop", function()
    job.start({ mode = "light", light = { kind = "Q", n = 0 }, persist = true }, CFG)
    assert.is_true(file.exists("job.json"))
    job.stop()
    assert.is_false(file.exists("job.json"))
  end)

  it("counts progress in input characters", function()
    job.start({ mode = "morse", text = "EE", wpm = 12 }, CFG)
    assert.equals(3, player.len)
    assert.equals(2, player.pos) -- first piece plus one look-ahead for merging
  end)

  it("reports measured switches per hour once it has 10 s of data", function()
    job.start({ mode = "morse", text = "E", wpm = 12, ["repeat"] = 0 }, CFG) -- a flash per 800 ms
    assert.is_nil(job.status().rate)
    local elapsed = 0
    while elapsed < 20000 do elapsed = elapsed + mock.tick() end
    local rate = job.status().rate
    assert.is_true(math.abs(rate - 4500) <= 250, "rate " .. rate)
    job.stop()
    assert.is_nil(job.status().rate)
  end)

  it("includes the firmware version in the status", function()
    assert.equals("test", job.status().version)
  end)
end)
