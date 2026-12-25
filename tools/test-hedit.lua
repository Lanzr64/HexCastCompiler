-- Run in HexCastCompiler with Lua 5.2+ and the Chinese CC:Tweaked ROM:
-- lua tools/test-hedit.lua <rom>/modules/main/cc/internal/cjk.lua
local cjk = assert(loadfile(assert(..., "provide the path to cc/internal/cjk.lua")))()
local function noop() end
local function check(name, layout, width, events, expected)
    local x, y, step, saved = 1, 1, 0, ""
    local env = setmetatable({
        keys = setmetatable({}, { __index = function(_, key) return key end }),
        colours = { black = 1, white = 2, yellow = 3, green = 4, red = 5, orange = 6, lime = 7, lightBlue = 8 },
        hexMap = { me = "qaq" }, rawMap = {}, preMap = {},
        shell = { resolve = function(s) return s end, setCompletionFunction = noop },
        settings = { get = function() return false end },
        peripheral = { find = noop },
        fs = {
            isReadOnly = noop, exists = function(path) return path == "" end,
            getFreeSpace = function() return 10000 end, getName = function(s) return s end,
            open = function()
                return { write = function(s) saved = saved .. s end, close = noop }
            end,
        },
        term = {
            getSize = function() return width, 4 end, isColour = function() return true end,
            setCursorPos = function(cx, cy) x, y = cx, cy end,
            setCursorBlink = noop, clear = noop, clearLine = noop,
            setTextColour = noop, setBackgroundColour = noop,
            write = function(s)
                s = tostring(s)
                -- A highlighter must never send a partial Han character to term.write.
                local rest = s:gsub("[\224-\239][\128-\191][\128-\191]", "")
                assert(not rest:find("[\128-\255]"), name .. ": split UTF-8 output")
                x = x + (layout and layout.width(s) or #s)
            end,
        },
        require = function(module)
            if module == "cc.internal.cjk" then return assert(layout, "stock ROM") end
            if module == "hexMap" then return true end
            if module == "cc.shell.completion" then return { build = noop } end
            if module == "iotaBridge" then return { isAvailable = noop } end
            error(module)
        end,
    }, { __index = _G })
    for _, action in ipairs({ "leftCtrl", {"char", "s"}, "leftCtrl", {"char", "e"} }) do
        events[#events + 1] = action
    end
    env.os = { pullEvent = function()
        step = step + 1
        local event = assert(events[step], name .. ": did not exit")
        while type(event) == "number" do
            assert(x == event, name .. ": expected column " .. event .. ", got " .. x)
            step = step + 1
            event = events[step]
        end
        if type(event) == "string" then return "key", event end
        return table.unpack(event)
    end }
    assert(loadfile("hedit.lua", "t", env))("demo.hex")
    assert(saved == expected, name .. ": " .. saved)
end

-- Numbers check the cursor column after the preceding event.
check("input", cjk, 24, {
    {"char", "A"}, {"char", "中"}, 4, {"paste", "文，B"}, 9,
    "left", 8, "backspace", 6, "left", 4, "delete", 4, "left", 2, "right", 4,
    {"char", "字"}, 6,
}, "A中字B\n")
check("comment", cjk, 24, {
    {"paste", "me #注释"}, 9, "left", "enter", 1, "backspace", 7, {"char", "文"}, 9,
}, "me #注文释\n")
check("vertical", cjk, 24, {
    {"paste", "中文"}, "enter", {"paste", "abcd"}, "up", 5, "down", 5,
    "left", "pageUp", 3, "pageDown", 3, {"char", "X"},
}, "中文\nabXcd\n")
check("scroll and click", cjk, 6, {
    {"paste", "甲乙丙"}, 5, {"mouse_click", 1, 2, 1}, 1, "delete",
    "home", 1, "end", 5, "backspace", 3,
}, "甲\n")
check("stock CC", nil, 12, {
    {"char", "m"}, {"char", "e"}, 3, "left", "delete", {"paste", "e #ok"}, 7,
}, "me #ok\n")
print("HEDIT_PASS")
