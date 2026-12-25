-- Run from the compiler directory with Lua 5.2+.
local decompiler = require("iotaDecompiler")
local patterns = { me = "qaq", escape = "qqqaw" }
local function pattern(dir, angles)
    return { startDir = dir, angles = angles }
end
local aliases = {
    other = pattern("EAST", "wew"),
    saved = { pattern("WEST", "qaq") },
}

for _, dir in ipairs({ "NORTH_EAST", "EAST", "SOUTH_EAST", "SOUTH_WEST", "WEST", "NORTH_WEST" }) do
    local me = pattern(dir, "qaq")
    local escape = pattern(dir, "qqqaw")
    local other = pattern(dir, "wew")
    local function check(input, expected)
        local actual = decompiler.render(input, patterns, aliases)
        assert(actual == expected, dir .. ": " .. actual)
    end
    check({ me, pattern(dir, "aqaaw"), pattern(dir, "wqw") }, "me\n1\nwqw\n")
    check({ escape, 42, escape, false }, "%42\n%false\n")
    check({ escape, { me, escape, 1 } }, "[\n    me\n    %1\n]\n")
    check({ escape, me }, "escape\nme\n")
    check({ other, escape, other }, "%%other\n%other\n")
    check({ { me } }, "%%saved\n")
    check({ {} }, "%%[\n]\n")
    check({ me, { me, { me, me } } }, "me\n%%[\n    me\n    %%[\n        me\n        me\n    ]\n]\n")
    check({ escape, { { false }, escape, {} } }, "[\n    %%[\n        %%false\n    ]\n    [\n    ]\n]\n")
end
assert(decompiler.render({ pattern("EAST", "wew") }, { ["中文"] = "wew" }, {}) == "wew\n")
print("DECOMPILER_DIRECTIONS_PASS")
