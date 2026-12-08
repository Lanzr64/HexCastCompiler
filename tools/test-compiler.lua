-- Run from the repository root with Lua 5.2+: lua tools/test-compiler.lua
-- An embedded Lua host may provide compilerTestSources instead of host file IO.
local function source(name)
    if compilerTestSources then return assert(compilerTestSources[name], name) end
    local file = assert(io.open(name, "r"))
    local contents = file:read("*a")
    file:close()
    return contents
end

local compiler = source("hex.lua")
local bridgeSource, mapSource = source("iotaBridge.lua"), source("hexMap")
local function normal(path)
    local parts = {}
    for part in path:gmatch("[^/]+") do
        if part == ".." then table.remove(parts)
        elseif part ~= "." then parts[#parts + 1] = part end
    end
    return table.concat(parts, "/")
end

local function run(code, options, program)
    options = options or {}
    local files, messages, writes, calls = {}, {}, {}, 0
    local cwd = options.cwd or "work"
    local input = options.input or "demo.hex"
    local function resolve(path)
        return normal(path:sub(1, 1) == "/" and path or cwd .. "/" .. path)
    end
    files[resolve(input)] = code
    if options.missingInput then files[resolve(input)] = nil end
    for file, contents in pairs(options.files or {}) do files[resolve(file)] = contents end
    local env = setmetatable({}, { __index = _G })
    env._G, env.arg = env, { input }
    env.print = function(text) messages[#messages + 1] = tostring(text) end
    env.fs = {
        combine = function(a, b) return normal(a .. "/" .. b) end,
        getDir = function(path) return normal(path):match("^(.*)/") or "" end,
        exists = function(path) return files[normal(path)] ~= nil end,
        isDir = function(path) return options.directory and normal(path) == resolve(input) end,
    }
    env.io = { open = function(path)
        if options.openFailure then return nil, "Access denied" end
        local contents = files[normal(path)]
        if contents == nil then return nil, "No such file" end
        return {
            read = function() if options.readFailure then return nil end; return contents end,
            close = function() end,
        }
    end }
    env.shell = {
        resolve = resolve, setCompletionFunction = function() end,
        getRunningProgram = function() return "/hex.lua" end,
    }
    env.hexIota = {
        isIotaHolder = function()
            if options.missingInventory then error("peripheral_not_found: top") end
            return not options.missingCore
        end,
        writeIota = function(name, slot, snbt)
            assert(name == "top" and slot == 1)
            calls = calls + 1
            if options.writeFailure then error("inventory_unloaded") end
            writes[#writes + 1] = snbt
            return true
        end,
    }
    if options.missingApi then env.hexIota = nil end
    local modules = {}
    env.require = function(name)
        if modules[name] then return modules[name] end
        local value
        if name == "hexMap" then
            assert(load(options.map or mapSource, "hexMap", "t", env))()
            value = true
        elseif name == "hccConfig" then value = { inventoryName = "top", slot = 1 }
        elseif name == "iotaBridge" then value = assert(load(bridgeSource, name, "t", env))()
        elseif name == "cc.shell.completion" then value = { file = function() end, build = function() end }
        else error("Unexpected module: " .. name) end
        modules[name] = value
        return value
    end
    local ticks = 0
    debug.sethook(function()
        ticks = ticks + 1
        if ticks > 1000 then error("TEST_INSTRUCTION_LIMIT") end
    end, "", 100000)
    local ok, reason = pcall(assert(load(program or compiler, "hex.lua", "t", env)))
    debug.sethook()
    assert(ok, tostring(reason))
    return { messages = messages, writes = writes, calls = calls, env = env }
end

local count = 0
local function check(name, code, errorText, options, inspect)
    local result = run(code, options)
    local messages = table.concat(result.messages, "\n")
    if errorText then
        assert(result.calls == 0, name .. ": attempted to write invalid input")
        assert(messages:find(errorText, 1, true), name .. ": " .. messages)
        assert(not messages:find("Error:", 1, true), name .. ": unexpected Lua error: " .. messages)
    else
        assert(#result.messages == 0, name .. ": " .. messages)
        assert(result.calls == 1 and #result.writes == 1, name .. ": did not write exactly once")
    end
    if inspect then inspect(result) end
    count = count + 1
end

check("unrecognized line", "me\n???\n", "/work/demo.hex:2: Invalid syntax")
check("unknown pattern", "me\nmissingPattern\n", "/work/demo.hex:2: Unknown pattern")
check("unknown directive", "@what\n", "Unknown directive")
check("missing include", "me\n@include absent.hex\n", "/work/demo.hex:2: File not found: /work/absent.hex")
check("invalid include", "@include bad.hex\nme\n", "/work/bad.hex:2: Unknown pattern", {
    files = { ["bad.hex"] = "pos\nmissingPattern\n" },
})
check("undefined function", "missingFunction()\n", ":1: Undefined function: missingFunction")
check("unclosed function", "me\n@func f()\npos\n", ":2: Missing @end for function f")
check("stray end", "@end\n", ":1: Unexpected @end")
check("malformed declaration", "@func f(a-b)\nme\n@end\n", "Invalid parameter name")
check("nested declaration", "@func f()\n@func g()\n@end\n@end\n", "Nested function")
check("duplicate parameter", "@func f(a,a)\n@end\n", "Duplicate parameter")
check("unknown parameter", "@func f(a)\n$b\n@end\n", ":2: Unknown parameter: $b")
check("invalid body", "@func f()\npos\nmissingPattern\n@end\nf()\nme\n", ":3: Unknown pattern", nil, function(r)
    assert(table.concat(r.messages, "\n"):find("called from /work/demo.hex:5 (f)", 1, true))
end)
check("missing argument", "@func f(a)\n$a\n@end\nf()\n", "expects 1 argument(s), got 0")
check("extra argument", "@func f(a)\n$a\n@end\nf(me,pos)\n", "expects 1 argument(s), got 2")
check("empty argument", "@func f(a,b)\n@end\nf(me,)\n", "Empty function argument")
check("unclosed call", "f(me\n", "Invalid syntax")
check("unclosed list", "me\n[\nme\n", ":2: Unclosed '['")
check("stray list end", "]\n", ":1: Unexpected ']'")
check("bad list include", "@include bad.hex\n", "/work/bad.hex:1: Unexpected ']'", { files = { ["bad.hex"] = "]\n" } })
check("recursive function", "@func f()\nf()\n@end\nf()\n", "Recursive function call: f")
check("indirect recursion", "@func f()\ng()\n@end\n@func g()\nf()\n@end\nf()\n", "Recursive function call")
check("circular include", "@include loop.hex\n", "Circular include", { files = { ["loop.hex"] = "@include loop.hex\n" } })
check("normalized circular include", "@include ./lib/../demo.hex\n", "Circular include: /work/demo.hex")
check("directory input", "", "Not a file", { directory = true })
check("missing input", "", "File not found", { missingInput = true })
check("cannot open", "me\n", "Cannot open", { openFailure = true })
check("cannot read", "me\n", "Cannot read", { readFailure = true })
check("invalid raw", "%wat\n", "Unknown raw Iota")
check("infinite number", "%%1e9999\n", "Invalid raw Iota")
check("invalid vector", "%(1,nope,3)\n", "Invalid vector Iota")
check("zero rm", "rm 0\n", "rm position")
check("oversized rm", "rm 9999999999999999999999\n", "rm position")
check("deep list", string.rep("[\n", 16), "List nesting limit")
do
    local files, definitions = {}, {}
    for i = 1, 66 do
        files["d" .. i .. ".hex"] = i == 66 and "me\n" or "@include d" .. (i + 1) .. ".hex\n"
        definitions[#definitions + 1] = "@func f" .. i .. "()\n" .. (i == 66 and "me" or "f" .. (i + 1) .. "()") .. "\n@end\n"
    end
    check("include depth", "@include d1.hex\n", "Include depth exceeded", { files = files })
    check("expansion depth", table.concat(definitions) .. "f1()\n", "Function expansion depth exceeded")
    definitions = { "@func f0()\nme\n@end\n" }
    for i = 1, 16 do
        definitions[#definitions + 1] = "@func f" .. i .. "()\nf" .. (i - 1) .. "()\nf" .. (i - 1) .. "()\n@end\n"
    end
    check("expansion budget", table.concat(definitions) .. "f16()\n", "Compilation limit exceeded")
end
for _, options in ipairs({ { missingCore = true }, { missingInventory = true }, { missingApi = true } }) do
    check("missing core", "me\n", "Core not found.", options, function(r)
        assert(#r.messages == 1 and r.messages[1] == "Core not found.")
    end)
end

local function sameAs(name, code, expected, options)
    local reference = run(expected, options)
    check(name, code, nil, options, function(r) assert(r.writes[1] == reference.writes[1], name .. ": changed Iotas") end)
end
sameAs("parameter prefix", "@func f(a,ab)\n$a\n$ab\n@end\nf(me,pos)\n", "me\npos\n")
sameAs("negative argument", "@func f(a)\n$a\n@end\nf(-1)\n", "-1\n")
sameAs("nested same function", "@func id(a)\n$a\n@end\nid(id(me))\n", "me\n")
sameAs("nested callback", "@func cb()\nme\npos\n@end\n@func f(cb)\n$cb\n@end\nf(cb())\n", "me\npos\n")
sameAs("CRLF callback retains last line", "@func cb()\r\nme\r\npos\r\n@end\r\n@func f(cb)\r\n$cb\r\n@end\r\nf(cb())\r\n", "me\npos\n")
sameAs("vector argument", "@func f(v)\n$v\n@end\nf(%(1,2.5,-3))\n", "%(1,2.5,-3)\n")
sameAs("raw placeholder", "@func f(x)\n%$x\n@end\nf(-1.25)\n", "%-1.25\n")
sameAs("many parameters", "@func f(p1,p2,p3,p4,p5,p6,p7,p8,p9,p10,p11)\n$p1\n$p10\n$p11\n@end\nf(me,me,me,me,me,me,me,me,me,pos,sight)\n", "me\npos\nsight\n")
sameAs("nested call substitution", "@func id(a)\n$a\n@end\n@func f(x)\nid($x)\n@end\nf(me)\n", "me\n")
sameAs("multiline argument in call", "@func cb()\nme\npos\n@end\n@func id(a)\n$a\n@end\n@func f(x)\nid($x)\n@end\nf(cb())\n", "me\npos\n")
sameAs("nested relative include", "@include lib/a.hex\n", "me\n", {
    files = { ["lib/a.hex"] = "@include b.hex\n", ["lib/b.hex"] = "me\n" },
})
sameAs("include relative to absolute entry", "@include lib.hex\n", "me\n", {
    cwd = "elsewhere", input = "/project/main.hex", files = { ["/project/lib.hex"] = "me\n" },
})
sameAs("absolute include", "@include /library.hex\n", "me\n", { files = { ["/library.hex"] = "me\n" } })
sameAs("quoted include", '@include "lib/my file.hex"\n', "me\n", { files = { ["lib/my file.hex"] = "me\n" } })
sameAs("comments and CRLF", "me # comment\r\n\tpos\r\n", "me\npos\n")
check("empty macro", "@func empty()\n@end\nempty()\n")
check("raw values and lists", "%%false\n%true\n%null\n%garbage\n%%(1,2,3)\n%%[\n[\n%%42\n]\n]\n")
check("large integer", string.rep("9", 400) .. "\n")
check("raw mapping fidelity", "%%flag\n%%opaque\n", nil, {
    map = mapSource .. '\nrawMap.flag = false\nrawMap.opaque = {type="addon:custom",snbt="{custom:1b}"}\n',
}, function(r)
    assert(r.writes[1]:find("{custom:1b}", 1, true))
    assert(r.writes[1]:find('"hexcasting:boolean"', 1, true))
end)
check("invalid pattern mapping", "me\n", "Invalid pattern mapping", { map = mapSource .. '\nhexMap.me = "invalid"\n' })
check("invalid raw mapping", "%%broken\n", ":1: Invalid raw Iota", { map = mapSource .. '\nrawMap.broken = {unknown=true}\n' })
do
    local result = run("me\n", { writeFailure = true })
    assert(result.calls == 1 and #result.writes == 0)
    assert(result.messages[1]:find("/work/demo.hex:1: Write failed:", 1, true))
    count = count + 1
end

-- Compare valid output with the previous compiler when a host supplies it.
local baseline = compilerTestSources and compilerTestSources.baseline
for _, name in ipairs({ "test/chain.hex", "test/chain_realList.hex", "test/squredig.hex" }) do
    local code, options = source(name), { map = source("test/hexMap"), cwd = "", input = "/demo.hex" }
    check(name, code, nil, options, function(r)
        if baseline then
            -- The previous compiler silently drops the last callback line on
            -- CRLF input (substitution produces a doubled CR). Compare against
            -- its LF output; the dedicated CRLF callback test covers that fix.
            local old = run((code:gsub("\r\n", "\n")), options, baseline)
            assert(#old.messages == 0, name .. ": previous compiler reported: " .. table.concat(old.messages, " | "))
            if old.writes[1] ~= r.writes[1] then
                local a, b, index = old.writes[1] or "", r.writes[1], 1
                while a:sub(index, index) == b:sub(index, index) and index <= #a and index <= #b do index = index + 1 end
                error(name .. ": differs at byte " .. index .. "\nold: " .. a:sub(index - 50, index + 100)
                    .. "\nnew: " .. b:sub(index - 50, index + 100))
            end
        end
    end)
end
print("COMPILER_REGRESSIONS_PASS: " .. count .. " cases")
