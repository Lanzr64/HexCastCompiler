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
local modulesByName = { hccCompiler = source("hccCompiler.lua"), hccText = source("hccText.lua") }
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
    env._G, env.arg = env, options.hand and { "--hand", input } or { input }
    for _, value in ipairs(options.args or {}) do table.insert(env.arg, value) end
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
        cast = function(result)
            calls = calls + 1
            if options.castFailure then return false, options.castFailure end
            writes[#writes + 1] = env.require("iotaBridge").encode(result)
            return true
        end,
        isIotaHolder = function()
            assert(not options.hand, "unexpected inventory query")
            if options.missingInventory then error("peripheral_not_found: top") end
            return not options.missingCore
        end,
        writeIota = function(name, slot, snbt)
            assert(not options.hand, "unexpected inventory write")
            assert(name == "top" and slot == 1)
            calls = calls + 1
            if options.writeFailure then error("inventory_unloaded") end
            writes[#writes + 1] = snbt
            return true
        end,
        writeOtherHandIota = function(snbt)
            assert(options.hand, "unexpected hand write")
            calls = calls + 1
            if options.handException then error(options.handException) end
            if options.handFailure then return false, options.handFailure end
            writes[#writes + 1] = snbt
            return true
        end,
    }
    if options.oldApi then env.hexIota.writeOtherHandIota = nil end
    if options.missingApi then env.hexIota = nil end
    local modules = {}
    env.require = function(name)
        if modules[name] then return modules[name] end
        local value
        if modulesByName[name] then value = assert(load(modulesByName[name], name, "t", env))()
        elseif name == "hexMap" then
            assert(load(options.map or mapSource, "hexMap", "t", env))()
            value = true
        elseif name == "hccConfig" then
            assert(not options.hand, "unexpected inventory configuration lookup")
            value = { inventoryName = "top", slot = 1 }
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
        assert(not messages:find("编译异常:", 1, true), name .. ": unexpected Lua error: " .. messages)
    else
        assert(#result.messages == 0, name .. ": " .. messages)
        assert(result.calls == 1 and #result.writes == 1, name .. ": did not write exactly once")
    end
    if inspect then inspect(result) end
    count = count + 1
end

check("unrecognized line", "me\n???\n", "/work/demo.hex:2: 语法错误")
check("unknown pattern", "me\nmissingPattern\n", "/work/demo.hex:2: 未知图案")
check("unknown directive", "@what\n", "未知指令")
check("missing include", "me\n@include absent.hex\n", "/work/demo.hex:2: 找不到文件: /work/absent.hex")
check("invalid include", "@include bad.hex\nme\n", "/work/bad.hex:2: 未知图案", {
    files = { ["bad.hex"] = "pos\nmissingPattern\n" },
})
check("undefined function", "missingFunction()\n", ":1: 未定义的函数: missingFunction")
check("unclosed function", "me\n@func f()\npos\n", ":2: 缺少 @end，函数名为 f")
check("stray end", "@end\n", ":1: 多余的 @end")
check("malformed declaration", "@func f(a-b)\nme\n@end\n", "参数名无效")
check("nested declaration", "@func f()\n@func g()\n@end\n@end\n", "不支持嵌套定义函数")
check("duplicate parameter", "@func f(a,a)\n@end\n", "参数名重复")
check("unknown parameter", "@func f(a)\n$b\n@end\n", ":2: 未知参数: $b")
check("invalid body", "@func f()\npos\nmissingPattern\n@end\nf()\nme\n", ":3: 未知图案", nil, function(r)
    assert(table.concat(r.messages, "\n"):find("调用位置 /work/demo.hex:5 (f)", 1, true))
end)
check("missing argument", "@func f(a)\n$a\n@end\nf()\n", "需要 1 个参数，实际传入 0")
check("extra argument", "@func f(a)\n$a\n@end\nf(me,pos)\n", "需要 1 个参数，实际传入 2")
check("empty argument", "@func f(a,b)\n@end\nf(me,)\n", "函数参数不能为空")
check("unclosed call", "f(me\n", "语法错误")
check("unclosed list", "me\n[\nme\n", ":2: 未闭合的 '['")
check("stray list end", "]\n", ":1: 多余的 ']'")
check("bad list include", "@include bad.hex\n", "/work/bad.hex:1: 多余的 ']'", { files = { ["bad.hex"] = "]\n" } })
check("recursive function", "@func f()\nf()\n@end\nf()\n", "检测到递归调用: f")
check("indirect recursion", "@func f()\ng()\n@end\n@func g()\nf()\n@end\nf()\n", "检测到递归调用")
check("circular include", "@include loop.hex\n", "循环导入", { files = { ["loop.hex"] = "@include loop.hex\n" } })
check("normalized circular include", "@include ./lib/../demo.hex\n", "循环导入: /work/demo.hex")
check("directory input", "", "路径不是文件", { directory = true })
check("missing input", "", "找不到文件", { missingInput = true })
check("cannot open", "me\n", "无法打开文件", { openFailure = true })
check("cannot read", "me\n", "无法读取文件", { readFailure = true })
check("invalid raw", "%wat\n", "未知的原始 Iota")
check("infinite number", "%%1e9999\n", "原始 Iota 无效")
check("invalid vector", "%(1,nope,3)\n", "向量 Iota 无效，请提供三个有限数值")
check("zero rm", "rm 0\n", "rm 位置")
check("oversized rm", "rm 9999999999999999999999\n", "rm 位置")
check("deep list", string.rep("[\n", 16), "列表嵌套不能超过")
do
    local files, definitions = {}, {}
    for i = 1, 66 do
        files["d" .. i .. ".hex"] = i == 66 and "me\n" or "@include d" .. (i + 1) .. ".hex\n"
        definitions[#definitions + 1] = "@func f" .. i .. "()\n" .. (i == 66 and "me" or "f" .. (i + 1) .. "()") .. "\n@end\n"
    end
    check("include depth", "@include d1.hex\n", "导入层数超出限制", { files = files })
    check("expansion depth", table.concat(definitions) .. "f1()\n", "函数展开层数超出限制")
    definitions = { "@func f0()\nme\n@end\n" }
    for i = 1, 16 do
        definitions[#definitions + 1] = "@func f" .. i .. "()\nf" .. (i - 1) .. "()\nf" .. (i - 1) .. "()\n@end\n"
    end
    check("expansion budget", table.concat(definitions) .. "f16()\n", "编译步数超出限制")
end
for _, options in ipairs({ { missingCore = true }, { missingInventory = true }, { missingApi = true } }) do
    check("missing core", "me\n", "未找到核心，请检查容器、槽位和服务端插件。", options, function(r)
        assert(#r.messages == 1 and r.messages[1] == "未找到核心，请检查容器、槽位和服务端插件。")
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
check("invalid pattern mapping", "me\n", "图案映射无效", { map = mapSource .. '\nhexMap.me = "invalid"\n' })
check("invalid raw mapping", "%%broken\n", ":1: 原始 Iota 无效", { map = mapSource .. '\nrawMap.broken = {unknown=true}\n' })
do
    local block = '{"hexcasting:data":{block:"minecraft:stone"},"hexcasting:type":"moreiotas:item_type"}'
    local map = mapSource .. ('\nrawMap.stone = {type="moreiotas:item_type", snbt=%q}\n'):format(block)
    local code = "%stone\n%%[\n%%stone\n]\n"
    local inventory = run(code, { map = map })
    local hand = run(code, { map = map, hand = true })
    local escape = { startDir = "East", angles = "qqqaw" }
    local expected = inventory.env.require("iotaBridge").encode({ escape, { snbt = block }, { { snbt = block } } })
    assert(inventory.writes[1] == expected and hand.writes[1] == expected, "block type or escape changed")
    count = count + 1
end
do
    local result = run("me\n", { writeFailure = true })
    assert(result.calls == 1 and #result.writes == 0)
    assert(result.messages[1]:find("/work/demo.hex:1: 写入失败:", 1, true))
    count = count + 1
end

do
    local code = "@include lib.hex\nf(me)\n[\n%%false\n%(1,2,3)\n]\n"
    local files = { ["lib.hex"] = "@func f(x)\n$x\npos\n@end\n" }
    local reference = run(code, { files = files })
    local result = run(code, { hand = true, files = files })
    assert(result.calls == 1 and #result.writes == 1 and result.writes[1] == reference.writes[1])
    assert(#result.messages == 1 and result.messages[1] == "已写入另一只手中的物品。")
    count = count + 1
    check("hand parse error", "me\n???\n", "/work/demo.hex:2: 语法错误", { hand = true })
    for _, options in ipairs({ { hand = true, missingApi = true }, { hand = true, oldApi = true } }) do
        check("hand API unavailable", "me\n", "cc_hex_plugin 1.0.5+", options)
    end
    for _, options in ipairs({
        { hand = true, handFailure = "empty_slot" },
        { hand = true, handFailure = "not_iota_holder" },
        { hand = true, handFailure = "item_rejected_iota" },
        { hand = true, handException = "not_pocket_computer" },
        { hand = true, handException = "pocket_not_in_hand" },
    }) do
        local failed = run("me\n", options)
        assert(failed.calls == 1 and #failed.writes == 0 and #failed.messages == 1)
        assert(failed.messages[1]:find(options.handFailure or options.handException, 1, true))
        count = count + 1
    end
end

do
    local opts = { map = mapSource .. '\nrawMap.stone_A2 = {snbt="{stone:1b}"}\nhexMap["自己"] = "qaq"\nrawMap["石头"] = 1' }
    check("non-ASCII pattern", "me\n自己\n", ":2: 语法错误: 自己", opts)
    check("non-ASCII raw key", "%石头\n", ":1: 原始 Iota 无效: 石头", opts)
    check("non-ASCII function", "@func 施法(x)\n$x\n@end\n", "函数声明无效")
    check("non-ASCII parameter", "@func f(目标)\n@end\n", "参数名无效")
    local expected = run("me\n%stone_A2\n%%stone_A2\n%-2.5\n", opts)
    assert(expected.writes[1] and expected.writes[1]:find("{stone:1b}", 1, true))
    local inline = run("", opts, 'local result = require("hccCompiler").execute("test", {"inline.hex"}, "me\\n%%stone_A2")\n'
        .. 'assert(result[1].angles == hexMap.me and result[2] == rawMap["stone_A2"])')
    assert(inline.calls == 0 and #inline.messages == 0)
    local cast = source("runhex.lua")
    local code = "me\n%stone_A2\n%%stone_A2\n$1\n"
    local missing = run(code, opts, cast)
    assert(missing.calls == 0 and missing.messages[1]:find("缺少数字参数 $1", 1, true))
    opts.args = { "错" }
    local invalid = run(code, opts, cast)
    assert(invalid.calls == 0 and invalid.messages[1]:find("必须是有限数字", 1, true))
    opts.args = { "-2.5" }
    local result = run(code, opts, cast)
    assert(result.calls == 1 and result.writes[1] == expected.writes[1], table.concat(result.messages))
    opts.castFailure = "requires_enlightenment"
    local failed = run(code, opts, cast)
    assert(failed.messages[1]:find("需要先获得启迪 (requires_enlightenment)", 1, true))
    local helper = result.env.require("hccText")
    local detail = helper.reason("iotaBridge.lua:225: invalid_iota_argument: expected an Iota value or a consecutive list starting at 1")
    assert(detail:find("连续列表", 1, true) and detail:find("invalid_iota_argument", 1, true))
    assert(helper.identifier("test_z3") and not helper.identifier("1test"))
    assert(not helper.rawKey("null") and not helper.rawKey("+") and helper.patternKey("+"))
    assert(not helper.rawKey("石头") and not helper.patternKey("自己"))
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
