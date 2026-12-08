-- Hex Casting compiler for CC:Tweaked and cc_hex_plugin.
local path = arg[1]
if not path then
    print("Usage: " .. (arg[0] or fs.getName(shell.getRunningProgram())) .. " <path>")
    return
end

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

local function canonical(file)
    return "/" .. fs.combine("", file):gsub("^/+", "")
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

local function compile(entry, bridge)
    local functions, activeFiles, activeCalls = {}, {}, {}
    local output, lists = {}, {}
    local current = output
    local steps = 0
    local maxDepth, maxSteps = 64, 50000
    local parseLines, parseFile, expand

    local function step(where)
        steps = steps + 1
        if steps > maxSteps then fail(where, "Compilation limit exceeded") end
    end

    local function append(value, where)
        step(where)
        current[#current + 1] = value
    end

    local function pattern(angles, where)
        if type(angles) ~= "string" or angles:find("[^wedsaq]") then
            fail(where, "Invalid pattern mapping")
        end
        append({ startDir = "East", angles = angles }, where)
    end

    local function mapped(name, where)
        if hexMap[name] == nil then fail(where, "Unknown pattern: " .. name) end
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
            if value == "" then fail(where, "Empty function argument") end
            parts[#parts + 1] = value
        end
        for i = 1, #text do
            local char = text:sub(i, i)
            if char == "(" then depth = depth + 1
            elseif char == ")" then
                depth = depth - 1
                if depth < 0 then fail(where, "Unmatched ')' in function arguments") end
            elseif char == "," and depth == 0 then
                add(i - 1)
                start = i + 1
            end
        end
        if depth ~= 0 then fail(where, "Unclosed '(' in function arguments") end
        add(#text)
        return parts
    end

    local function call(text)
        local name, parentheses = text:match("^([%a_][%w_]*)%s*(%b())$")
        if name then return name, parentheses:sub(2, -2) end
    end

    local function readFile(file, where)
        if not fs.exists(file) then fail(where, "File not found: " .. file) end
        if fs.isDir(file) then fail(where, "Not a file: " .. file) end
        local handle, reason = io.open(file, "r")
        if not handle then fail(where, "Cannot open " .. file .. ": " .. tostring(reason)) end
        local ok, contents = pcall(function() return handle:read("*all") end)
        handle:close()
        if not ok or type(contents) ~= "string" then
            fail(where, "Cannot read " .. file .. ": " .. tostring(contents))
        end
        return contents
    end

    -- Fully expand macro calls and retain source locations for diagnostics.
    expand = function(text, where, depth)
        step(where)
        if depth > maxDepth then fail(where, "Function expansion depth exceeded") end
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
        if not definition then fail(where, "Undefined function: " .. name) end
        local args = arguments(params, where)
        if #args ~= #definition.params then
            fail(where, "Function " .. name .. " expects " .. #definition.params .. " argument(s), got " .. #args)
        end
        if activeCalls[name] then fail(where, "Recursive function call: " .. name) end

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
            local exact = row.text:match("^%$([%a_][%w_]*)$")
            if exact then
                for _, line in ipairs(argumentLines[exact]) do
                    result[#result + 1] = {
                        text = line.text, file = line.file, line = line.line,
                        trace = traced(line, origin, "argument", exact).trace,
                    }
                end
            else
                local substituted = row.text:gsub("%$([%a_][%w_]*)", function(param) return replacements[param] end)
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

    local function finite(number)
        return number and number == number and number ~= math.huge and number ~= -math.huge
    end

    local function raw(text, where)
        local escaped = text:sub(1, 2) ~= "%%"
        local value = trim(text:sub(escaped and 2 or 3))
        local iota
        if value == "true" then iota = true
        elseif value == "false" then iota = false
        elseif value == "null" then iota = { null = true }
        elseif value == "garbage" then iota = { garbage = true }
        elseif value:match("^[%a_][%w_]*$") then
            iota = rawMap[value]
            if iota == nil then fail(where, "Unknown raw Iota: " .. value) end
        elseif value:match("^%b()$") then
            local x, y, z = value:match("^%(%s*([^,]+)%s*,%s*([^,]+)%s*,%s*([^,]+)%s*%)$")
            x, y, z = tonumber(x), tonumber(y), tonumber(z)
            if not finite(x) or not finite(y) or not finite(z) then fail(where, "Invalid vector Iota") end
            iota = { x = x, y = y, z = z }
        else
            iota = tonumber(value)
            if not finite(iota) then fail(where, "Invalid raw Iota: " .. value) end
        end
        local ok, reason = pcall(bridge.encode, iota)
        if not ok then fail(where, "Invalid raw Iota: " .. tostring(reason)) end
        if escaped then escape(where) end
        append(iota, where)
    end

    local function statement(text, where)
        if text == "[" or text == "%%[" then
            if #lists >= 15 then fail(where, "List nesting limit exceeded (15)") end
            if text == "[" then escape(where) end
            lists[#lists + 1] = { parent = current, where = where }
            current = {}
        elseif text == "]" then
            local frame = lists[#lists]
            if not frame then fail(where, "Unexpected ']'") end
            local child = current
            current, lists[#lists] = frame.parent, nil
            append(child, where)
        elseif text:sub(1, 1) == "%" then
            raw(text, where)
        elseif text:match("^%-?%d+$") then
            numberPattern(text, where)
        elseif text:match("^rm%s+%d+$") then
            local count = tonumber(text:match("(%d+)$"))
            if not finite(count) or count < 1 or count > 4096 then
                fail(where, "rm position must be an integer from 1 to 4096")
            end
            pattern(count == 1 and "a" or string.rep("w", count - 1) .. "ea", where)
        elseif text:match("^[%a_][%w_]*$") or text:match("^[{}>%*%+%=</%-]$") then
            -- Curly braces are pattern Iotas, not literal-list delimiters.
            mapped(text, where)
        else
            fail(where, "Invalid syntax: " .. text)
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
                        fail(row, "Nested function definitions are not supported")
                    else
                        for param in text:gmatch("%$([%a_][%w_]*)") do
                            if not definition.parameters[param] then fail(row, "Unknown parameter: $" .. param) end
                        end
                        definition.body[#definition.body + 1] = row
                    end
                elseif text:match("^@func%s") or text == "@func" then
                    local name, params = call(trim(text:sub(6)))
                    if not name then fail(row, "Invalid function declaration") end
                    definition = { name = name, params = arguments(params, row), parameters = {}, body = {}, where = row }
                    for _, param in ipairs(definition.params) do
                        if not param:match("^[%a_][%w_]*$") then fail(row, "Invalid parameter name: " .. param) end
                        if definition.parameters[param] then fail(row, "Duplicate parameter: " .. param) end
                        definition.parameters[param] = true
                    end
                elseif text == "@end" then
                    fail(row, "Unexpected @end")
                elseif text:match("^@include%s") then
                    local name = trim(text:sub(9))
                    local quote = name:sub(1, 1)
                    if quote == '"' or quote == "'" then
                        if name:sub(-1) ~= quote or #name < 3 then fail(row, "Invalid include path") end
                        name = name:sub(2, -2)
                    end
                    if name == "" then fail(row, "Missing include path") end
                    local ok, file = pcall(function()
                        return canonical(name:sub(1, 1) == "/" and name or fs.combine(fs.getDir(row.file), name))
                    end)
                    if not ok then fail(row, "Invalid include path: " .. name) end
                    parseFile(file, row, depth + 1)
                elseif text:sub(1, 1) == "@" then
                    fail(row, "Unknown directive: " .. text)
                elseif call(text) then
                    parseLines(expand(text, row, 0), depth)
                else
                    statement(text, row)
                end
            end
        end
        if definition then fail(definition.where, "Missing @end for function " .. definition.name) end
    end

    parseFile = function(file, caller, depth)
        if activeFiles[file] then fail(caller, "Circular include: " .. file) end
        if depth > maxDepth then fail(caller, "Include depth exceeded") end
        local source = readFile(file, caller)
        local origin = location(file, 1)
        if depth > 0 then origin = traced(origin, caller, "include", file) end
        activeFiles[file] = true
        parseLines(splitLines(source, origin), depth)
        activeFiles[file] = nil
    end

    parseFile(entry, location(entry, 1), 0)
    if #lists > 0 then fail(lists[#lists].where, "Unclosed '['") end
    return output
end

local function main()
    require("hexMap")
    if type(hexMap) ~= "table" or type(rawMap) ~= "table" then
        fail(location("hexMap", 1), "hexMap and rawMap must be tables")
    end
    local completion = require("cc.shell.completion")
    shell.setCompletionFunction("hex.lua", completion.build(completion.file))
    local bridge = require("iotaBridge")
    local entry = canonical(shell.resolve(path))
    local result = compile(entry, bridge)
    if not bridge.isAvailable() then
        print("Core not found.")
        return
    end
    local ok, reason = pcall(bridge.writeIota, result)
    if not ok then fail(location(entry, 1), "Write failed: " .. tostring(reason)) end
end

local ok, reason = pcall(main)
if not ok then
    if type(reason) == "table" and reason.diagnostic then
        local where = reason.where
        print(where.file .. ":" .. where.line .. ": " .. reason.message)
        for i = #where.trace, 1, -1 do
            local frame = where.trace[i]
            local label = frame.kind == "include" and "included from" or "called from"
            print("  " .. label .. " " .. frame.file .. ":" .. frame.line .. " (" .. frame.name .. ")")
        end
    else
        print("Error: " .. tostring(reason))
    end
end
