-- Shared by hex, hex_hand, runhex and hex_test.
local hccText = require("hccText")
local compiler = {}

local function trim(text)
    return text:match("^%s*(.-)%s*$")
end

local function clean(text)
    return trim((text:gsub("#.*$", "")))
end

local function location(file, line, trace)
    return { file = file, line = line, trace = trace or {} }
end

local function fail(where, message)
    error({ diagnostic = true, where = where, message = message }, 0)
end

local function resolveInclude(parent, name)
    if fs then
        local dir = name:sub(1, 1) == "/" and "" or fs.getDir(parent)
        return "/" .. fs.combine(dir, name):gsub("^/+", "")
    end
    if name:match("^/") or name:match("^%a:[/\\]") then return name end
    return (parent:match("^(.*[/\\])") or "") .. name
end

local function splitLines(text, where)
    local lines, number = {}, where.line
    for line in (text .. "\n"):gmatch("(.-)\n") do
        lines[#lines + 1] = { text = clean(line), file = where.file, line = number, trace = where.trace }
        number = number + 1
    end
    return lines
end

local function traced(where, caller, kind, name)
    local trace = {}
    for _, frame in ipairs(caller.trace) do trace[#trace + 1] = frame end
    trace[#trace + 1] = { file = caller.file, line = caller.line, kind = kind, name = name }
    return location(where.file, where.line, trace)
end

local function finite(number)
    return number and number == number and number ~= math.huge and number ~= -math.huge
end

local function compile(entry, bridge, numbers, sourceText)
    local functions, activeFiles, activeCalls = {}, {}, {}
    local output, lists = {}, {}
    local current = output
    local steps = 0
    local maxDepth, maxSteps = 64, 50000
    local parseLines, parseFile, expand

    local function step(where)
        steps = steps + 1
        if steps > maxSteps then fail(where, "编译步数超出限制") end
    end

    local function append(value, where)
        step(where)
        current[#current + 1] = value
    end

    local function pattern(angles, where)
        if type(angles) ~= "string" or angles:find("[^wedsaq]") then
            fail(where, "图案映射无效")
        end
        append({ startDir = "East", angles = angles }, where)
    end

    local function mapped(name, where)
        if hexMap[name] == nil then fail(where, "未知图案: " .. name) end
        pattern(hexMap[name], where)
    end

    local function escape(where)
        pattern("qqqaw", where)
    end

    -- Split only top-level commas, preserving vectors and nested macro calls.
    local function arguments(text, where)
        if trim(text) == "" then return {} end
        local parts, depth, start = {}, 0, 1
        local function add(last)
            local value = trim(text:sub(start, last))
            if value == "" then fail(where, "函数参数不能为空") end
            parts[#parts + 1] = value
        end
        for i = 1, #text do
            local char = text:sub(i, i)
            if char == "(" then depth = depth + 1
            elseif char == ")" then
                depth = depth - 1
                if depth < 0 then fail(where, "函数参数中有多余的右括号") end
            elseif char == "," and depth == 0 then
                add(i - 1)
                start = i + 1
            end
        end
        if depth ~= 0 then fail(where, "函数参数中有未闭合的左括号") end
        add(#text)
        return parts
    end

    local identifier = "([A-Za-z_][A-Za-z_0-9]*)"
    local function call(text)
        local name, parentheses = text:match("^" .. identifier .. "%s*(%b())$")
        if name then return name, parentheses:sub(2, -2) end
    end

    local function readFile(file, where)
        if fs and not fs.exists(file) then fail(where, "找不到文件: " .. file) end
        if fs and fs.isDir(file) then fail(where, "路径不是文件: " .. file) end
        local handle, reason = io.open(file, "r")
        if not handle then fail(where, "无法打开文件 " .. file .. ": " .. tostring(reason)) end
        local ok, contents = pcall(function() return handle:read("*a") end)
        handle:close()
        if not ok or type(contents) ~= "string" then
            fail(where, "无法读取文件 " .. file .. ": " .. tostring(contents))
        end
        return contents
    end

    -- Fully expand macro calls and retain source locations for diagnostics.
    expand = function(text, where, depth)
        step(where)
        if depth > maxDepth then fail(where, "函数展开层数超出限制") end
        local name, params = call(text)
        if not name then
            if text:find("\n", 1, true) then
                local result = {}
                for _, row in ipairs(splitLines(text, where)) do
                    for _, line in ipairs(expand(row.text, where, depth + 1)) do result[#result + 1] = line end
                end
                return result
            end
            return { { text = text, file = where.file, line = where.line, trace = where.trace } }
        end
        local definition = functions[name]
        if not definition then fail(where, "未定义的函数: " .. name) end
        local args = arguments(params, where)
        if #args ~= #definition.params then
            fail(where, "函数 " .. name .. " 需要 " .. #definition.params .. " 个参数，实际传入 " .. #args)
        end
        if activeCalls[name] then fail(where, "检测到递归调用: " .. name) end

        -- id(id(me)) is finite: expand arguments before activating the outer call.
        local replacements, argumentLines = {}, {}
        for i, param in ipairs(definition.params) do
            local lines, texts = expand(args[i], where, depth + 1), {}
            for _, line in ipairs(lines) do texts[#texts + 1] = line.text end
            replacements[param], argumentLines[param] = table.concat(texts, "\n"), lines
        end
        activeCalls[name] = true
        local result = {}
        for _, row in ipairs(definition.body) do
            local origin = traced(row, where, "call", name)
            local exact = row.text:match("^%$" .. identifier .. "$")
            if exact then
                for _, line in ipairs(argumentLines[exact]) do
                    result[#result + 1] = {
                        text = line.text, file = line.file, line = line.line,
                        trace = traced(line, origin, "argument", exact).trace,
                    }
                end
            else
                local substituted = row.text:gsub("%$" .. identifier, function(param) return replacements[param] end)
                for _, line in ipairs(expand(substituted, origin, depth + 1)) do result[#result + 1] = line end
            end
        end
        activeCalls[name] = nil
        return result
    end

    local digits = { [0] = "aqaa", "aqaaw", "aqaawa", "aqaawaw", "aqaawaa", "aqaaq",
        "aqaaqw", "aqaawaq", "aqaawwaa", "aqaawaaq" }
    local function numberPattern(text, where)
        local negative = text:sub(1, 1) == "-"
        local value = text:gsub("^-", ""):gsub("^0+", "")
        if value == "" then value, negative = "0", false end
        if negative then pattern(digits[0], where) end
        -- Decimal digits avoid rounding and non-terminating division of infinity.
        for i = 1, #value do
            if i > 1 then pattern("aqaaqa", where); mapped("*", where) end
            pattern(digits[tonumber(value:sub(i, i))], where)
            if i > 1 then mapped("+", where) end
        end
        if negative then mapped("-", where) end
    end

    -- Resolve only numeric operands, after named macro parameters have expanded.
    local function numberValue(text, where)
        if not text then return nil end
        local index = trim(text):match("^%$(%d+)$")
        if not index then return tonumber(text) end
        if index:sub(1, 1) == "0" then fail(where, "参数编号从 $1 开始") end
        if not numbers then fail(where, "请使用 runhex 传入数字参数 $" .. index) end
        local value = numbers[tonumber(index)]
        if value == nil then fail(where, "缺少数字参数 $" .. index) end
        return value
    end

    local function raw(text, where)
        local escaped = text:sub(1, 2) ~= "%%"
        local value = trim(text:sub(escaped and 2 or 3))
        local iota
        if value == "true" then iota = true
        elseif value == "false" then iota = false
        elseif value == "null" then iota = { null = true }
        elseif value == "garbage" then iota = { garbage = true }
        elseif hccText.identifier(value) then
            iota = rawMap[value]
            if iota == nil then fail(where, "未知的原始 Iota: " .. value) end
        elseif value:match("^%b()$") then
            local x, y, z = value:match("^%(%s*([^,]+)%s*,%s*([^,]+)%s*,%s*([^,]+)%s*%)$")
            x, y, z = numberValue(x, where), numberValue(y, where), numberValue(z, where)
            if not finite(x) or not finite(y) or not finite(z) then fail(where, "向量 Iota 无效，请提供三个有限数值") end
            iota = { x = x, y = y, z = z }
        else
            iota = numberValue(value, where)
            if not finite(iota) then fail(where, "原始 Iota 无效: " .. value) end
        end
        local ok, reason = pcall(bridge.encode, iota)
        if not ok then fail(where, "原始 Iota 无效: " .. tostring(reason)) end
        if escaped then escape(where) end
        append(iota, where)
    end

    local function statement(text, where)
        if text == "[" or text == "%%[" then
            if #lists >= 15 then fail(where, "列表嵌套不能超过 15 层") end
            if text == "[" then escape(where) end
            lists[#lists + 1] = { parent = current, where = where }
            current = {}
        elseif text == "]" then
            local frame = lists[#lists]
            if not frame then fail(where, "多余的 ']'") end
            local child = current
            current, lists[#lists] = frame.parent, nil
            append(child, where)
        elseif text:match("^%$%d+$") then
            raw("%" .. text, where)
        elseif text:sub(1, 1) == "%" then
            raw(text, where)
        elseif text:match("^%-?%d+$") then
            numberPattern(text, where)
        elseif text:match("^rm%s+%$?%d+$") then
            local count = numberValue(text:match("(%S+)$"), where)
            if not finite(count) or count % 1 ~= 0 or count < 1 or count > 4096 then
                fail(where, "rm 位置必须是 1 到 4096 之间的整数")
            end
            pattern(count == 1 and "a" or string.rep("w", count - 1) .. "ea", where)
        elseif hccText.patternKey(text) then
            -- Curly braces are pattern Iotas, not literal-list delimiters.
            mapped(text, where)
        else
            fail(where, "语法错误: " .. text)
        end
    end

    parseLines = function(lines, depth)
        local definition
        for _, row in ipairs(lines) do
            step(row)
            local text = row.text
            if text ~= "" then
                if definition then
                    if text == "@end" then
                        functions[definition.name] = definition
                        definition = nil
                    elseif text:match("^@func[%s%(]") or text == "@func" then
                        fail(row, "不支持嵌套定义函数")
                    else
                        for param in text:gmatch("%$" .. identifier) do
                            if not definition.parameters[param] then fail(row, "未知参数: $" .. param) end
                        end
                        definition.body[#definition.body + 1] = row
                    end
                elseif text:match("^@func%s") or text == "@func" then
                    local name, params = call(trim(text:sub(6)))
                    if not name then fail(row, "函数声明无效") end
                    definition = { name = name, params = arguments(params, row), parameters = {}, body = {}, where = row }
                    for _, param in ipairs(definition.params) do
                        if not hccText.identifier(param) then fail(row, "参数名无效: " .. param) end
                        if definition.parameters[param] then fail(row, "参数名重复: " .. param) end
                        definition.parameters[param] = true
                    end
                elseif text == "@end" then
                    fail(row, "多余的 @end")
                elseif text:match("^@include%s") then
                    local name = trim(text:sub(9))
                    local quote = name:sub(1, 1)
                    if quote == '"' or quote == "'" then
                        if name:sub(-1) ~= quote or #name < 3 then fail(row, "导入路径无效") end
                        name = name:sub(2, -2)
                    end
                    if name == "" then fail(row, "缺少导入路径") end
                    local ok, file = pcall(resolveInclude, row.file, name)
                    if not ok then fail(row, "导入路径无效: " .. name) end
                    parseFile(file, row, depth + 1)
                elseif text:sub(1, 1) == "@" then
                    fail(row, "未知指令: " .. text)
                elseif call(text) then
                    parseLines(expand(text, row, 0), depth)
                else
                    statement(text, row)
                end
            end
        end
        if definition then fail(definition.where, "缺少 @end，函数名为 " .. definition.name) end
    end

    parseFile = function(file, caller, depth)
        if activeFiles[file] then fail(caller, "循环导入: " .. file) end
        if depth > maxDepth then fail(caller, "导入层数超出限制") end
        local source = depth == 0 and sourceText or readFile(file, caller)
        source = source:gsub("^\239\187\191", "")
        local origin = location(file, 1)
        if depth > 0 then origin = traced(origin, caller, "include", file) end
        activeFiles[file] = true
        parseLines(splitLines(source, origin), depth)
        activeFiles[file] = nil
    end

    parseFile(entry, location(entry, 1), 0)
    if #lists > 0 then fail(lists[#lists].where, "未闭合的 '['") end
    return output
end

local function main(mode, args, sourceText)
    local hand = args[1] == "--hand"
    local pathIndex = hand and 2 or 1
    local path = args[pathIndex]
    local numbers
    if mode == "runhex" then
        numbers = {}
        for i = pathIndex + 1, #args do
            local value = tonumber(args[i])
            if not finite(value) then
                fail(location(path, 1), "参数 $" .. (i - pathIndex) .. " 必须是有限数字，收到 " .. args[i])
            end
            numbers[i - pathIndex] = value
        end
    end
    local loaded, reason
    if shell then loaded, reason = pcall(require, "hexMap")
    else loaded, reason = pcall(dofile, "hexMap") end
    if not loaded then
        local line = tonumber(tostring(reason):match(":(%d+):")) or 1
        fail(location("hexMap", line), "加载映射失败，请检查 Lua 语法。" .. tostring(reason))
    end
    if type(hexMap) ~= "table" or type(rawMap) ~= "table" then
        fail(location("hexMap", 1), "hexMap 和 rawMap 都必须是表")
    end
    if mode ~= "test" then
        local completion = require("cc.shell.completion")
        shell.setCompletionFunction(shell.getRunningProgram(), completion.build(completion.file))
    end
    local bridge = require("iotaBridge")
    local entry = shell and ("/" .. shell.resolve(path):gsub("^/+", "")) or path
    local result = compile(entry, bridge, numbers, sourceText)
    if mode == "test" then return result end
    if mode == "runhex" then
        if not hexIota or not hexIota.cast then
            fail(location(entry, 1), "无法施法，请检查服务端是否提供 hexIota.cast")
        end
        local ok, success, problem = pcall(hexIota.cast, result)
        if not ok or not success then
            fail(location(entry, 1), "施法失败: " .. hccText.reason(ok and problem or success))
        end
        return true
    end
    if not hand and not bridge.isAvailable() then
        print("未找到核心，请检查容器、槽位和服务端插件。")
        return
    end
    local writer = hand and bridge.writeOtherHandIota or bridge.writeIota
    local ok, problem = pcall(writer, result)
    if not ok then fail(location(entry, 1), "写入失败: " .. hccText.reason(problem)) end
    if hand then print("已写入另一只手中的物品。") end
end

function compiler.execute(mode, args, sourceText)
    if not args[args[1] == "--hand" and 2 or 1] then
        print("用法 " .. (args[0] or mode) .. " [--hand] <路径>" .. (mode == "runhex" and " [数字 ...]" or ""))
        return
    end
    local ok, reason = pcall(main, mode, args, sourceText)
    if ok then return reason end
    if type(reason) == "table" and reason.diagnostic then
        local where = reason.where
        print(where.file .. ":" .. where.line .. ": " .. reason.message)
        for i = #where.trace, 1, -1 do
            local frame = where.trace[i]
            local label = frame.kind == "include" and "导入位置" or frame.kind == "argument" and "参数位置" or "调用位置"
            print("  " .. label .. " " .. frame.file .. ":" .. frame.line .. " (" .. frame.name .. ")")
        end
    else
        print("编译异常: " .. hccText.reason(reason))
    end
    return nil, reason
end

return compiler
