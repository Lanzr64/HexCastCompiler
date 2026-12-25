-- Convert the compiler's Lua Iota values to Hex Casting's serialized Iota SNBT.
-- The global hexIota API is supplied by the cc_hex_plugin server mod.
local bridge = {}

local dirs = {
    NORTH_EAST = 0, EAST = 1, SOUTH_EAST = 2,
    SOUTH_WEST = 3, WEST = 4, NORTH_WEST = 5,
}
local dirNames = {
    "NORTH_EAST", "EAST", "SOUTH_EAST", "SOUTH_WEST", "WEST", "NORTH_WEST",
}
local angles = { w = 0, e = 1, d = 2, s = 3, a = 4, q = 5 }
local angleNames = { "w", "e", "d", "s", "a", "q" }

local function target()
    local config = require("hccConfig")
    if type(config.inventoryName) ~= "string" or config.inventoryName == "" then
        error("hccConfig.inventoryName 必须是外设名称", 2)
    end
    if type(config.slot) ~= "number" or config.slot % 1 ~= 0 or config.slot < 1 then
        error("hccConfig.slot 必须是正整数", 2)
    end
    if type(hexIota) ~= "table" then
        error("hexIota 不可用，请在服务端安装 cc_hex_plugin", 2)
    end
    return config.inventoryName, config.slot
end

function bridge.isAvailable()
    local config = require("hccConfig")
    if type(hexIota) ~= "table" or type(config.inventoryName) ~= "string"
        or type(config.slot) ~= "number" then return false end
    local ok, holder = pcall(hexIota.isIotaHolder, config.inventoryName, config.slot)
    return ok and holder == true
end

local function numberTag(value)
    if type(value) ~= "number" or value ~= value
        or value == math.huge or value == -math.huge then
        error("Iota 数值必须是有限数字", 2)
    end
    return string.format("%.17g", value) .. "d"
end

local function wrap(kind, data)
    return '{"hexcasting:type":"hexcasting:' .. kind
        .. '","hexcasting:data":' .. data .. '}'
end

local function encode(value, depth)
    if depth > 16 then error("Iota 列表嵌套过深", 2) end
    local t = type(value)
    if t == "number" then return wrap("double", numberTag(value)) end
    if t == "boolean" then return wrap("boolean", value and "1b" or "0b") end
    if t ~= "table" then error("不支持的 Lua 值类型: " .. t, 2) end

    if type(value.snbt) == "string" then return value.snbt end

    if value.startDir ~= nil or value.angles ~= nil then
        local dir = dirs[string.upper(value.startDir or "")]
        if dir == nil or type(value.angles) ~= "string" then
            error("图案 Iota 无效", 2)
        end
        local bytes = {}
        for i = 1, #value.angles do
            local angle = angles[value.angles:sub(i, i)]
            if angle == nil then error("图案角度无效", 2) end
            bytes[#bytes + 1] = tostring(angle) .. "b"
        end
        return wrap("pattern", "{start_dir:" .. dir .. "b,angles:[B;"
            .. table.concat(bytes, ",") .. "]}")
    end
    if value.x ~= nil or value.y ~= nil or value.z ~= nil then
        return wrap("vec3", "{x:" .. numberTag(value.x) .. ",y:"
            .. numberTag(value.y) .. ",z:" .. numberTag(value.z) .. "}")
    end
    if value.null then return wrap("null", "{}") end
    if value.garbage then return wrap("garbage", "{}") end

    local count = #value
    for key in pairs(value) do
        if type(key) ~= "number" or key % 1 ~= 0 or key < 1 or key > count then
            error("无法识别的 Iota 表", 2)
        end
    end
    local parts = {}
    for i = 1, count do parts[i] = encode(value[i], depth + 1) end
    return wrap("list", "[" .. table.concat(parts, ",") .. "]")
end

-- Split an NBT compound or list without splitting nested values or quoted keys.
local function splitTopLevel(contents)
    local parts, start, nesting, quote, escaped = {}, 1, 0, nil, false
    for i = 1, #contents do
        local ch = contents:sub(i, i)
        if quote then
            if escaped then escaped = false
            elseif ch == "\\" then escaped = true
            elseif ch == quote then quote = nil end
        elseif ch == '"' or ch == "'" then quote = ch
        elseif ch == "{" or ch == "[" then nesting = nesting + 1
        elseif ch == "}" or ch == "]" then nesting = nesting - 1
        elseif ch == "," and nesting == 0 then
            parts[#parts + 1] = contents:sub(start, i - 1)
            start = i + 1
        end
        if nesting < 0 then error("Iota 的 SNBT 格式无效", 2) end
    end
    if quote or nesting ~= 0 then error("Iota 的 SNBT 格式无效", 2) end
    if start <= #contents then parts[#parts + 1] = contents:sub(start) end
    return parts
end

local function trim(value)
    return value:match("^%s*(.-)%s*$")
end

local function fields(compound)
    if compound:sub(1, 1) ~= "{" or compound:sub(-1) ~= "}" then
        error("应为 Iota 复合标签", 2)
    end
    local result = {}
    for _, part in ipairs(splitTopLevel(compound:sub(2, -2))) do
        local quote, escaped, colon = nil, false, nil
        for i = 1, #part do
            local ch = part:sub(i, i)
            if quote then
                if escaped then escaped = false
                elseif ch == "\\" then escaped = true
                elseif ch == quote then quote = nil end
            elseif ch == '"' or ch == "'" then quote = ch
            elseif ch == ":" then colon = i; break end
        end
        if not colon then error("Iota 复合标签字段无效", 2) end
        local key = trim(part:sub(1, colon - 1))
        if key:sub(1, 1) == '"' or key:sub(1, 1) == "'" then
            key = key:sub(2, -2)
        end
        result[key] = trim(part:sub(colon + 1))
    end
    return result
end

local function byteValue(raw)
    local number = raw and tonumber(raw:match("^(%-?%d+)[bB]$"))
    if number == nil then error("Iota 字节无效", 2) end
    return number
end

local function decode(snbt, depth)
    if depth > 16 then error("Iota 列表嵌套过深", 2) end
    local outer = fields(snbt)
    local kind = outer["hexcasting:type"]
    local data = outer["hexcasting:data"]
    if not kind or not data then error("Iota 的 SNBT 格式无效", 2) end
    kind = kind:match('^["\']hexcasting:([%w_]+)["\']$')
    if kind == "double" then
        local number = tonumber(data:match("^(.-)[dD]$"))
        if number == nil then error("数字 Iota 无效", 2) end
        return number
    elseif kind == "boolean" then
        return byteValue(data) ~= 0
    elseif kind == "null" then
        return { null = true }
    elseif kind == "garbage" then
        return { garbage = true }
    elseif kind == "vec3" then
        local xyz = fields(data)
        local x = tonumber((xyz.x or ""):match("^(.-)[dD]$"))
        local y = tonumber((xyz.y or ""):match("^(.-)[dD]$"))
        local z = tonumber((xyz.z or ""):match("^(.-)[dD]$"))
        if not x or not y or not z then error("向量 Iota 无效", 2) end
        return { x = x, y = y, z = z }
    elseif kind == "pattern" then
        local pat = fields(data)
        local dir = dirNames[byteValue(pat.start_dir) + 1]
        if not dir or not pat.angles or not pat.angles:match("^%[B;.*%]$") then
            error("图案 Iota 无效", 2)
        end
        local seq = {}
        local body = pat.angles:sub(4, -2)
        for _, part in ipairs(splitTopLevel(body)) do
            local angle = angleNames[byteValue(trim(part)) + 1]
            if not angle then error("图案角度无效", 2) end
            seq[#seq + 1] = angle
        end
        return { startDir = dir, angles = table.concat(seq) }
    elseif kind == "list" then
        if data:sub(1, 1) ~= "[" or data:sub(-1) ~= "]" then
            error("列表 Iota 无效", 2)
        end
        local list = {}
        for _, part in ipairs(splitTopLevel(data:sub(2, -2))) do
            list[#list + 1] = decode(trim(part), depth + 1)
        end
        return list
    end
    error("不支持的 Iota 类型: " .. tostring(kind), 2)
end

function bridge.readIota(raw)
    local name, slot = target()
    local result, reason = hexIota.readIota(name, slot)
    if result == nil then error("读取 Iota 失败: " .. tostring(reason), 2) end
    -- Raw mappings preserve the value returned by the server, including opaque addon Iotas.
    if raw then return result end
    if type(result) == "table" and type(result.snbt) == "string" then
        return decode(result.snbt, 0)
    end
    return result
end

function bridge.writeOtherHandIota(value)
    if type(hexIota) ~= "table" or type(hexIota.writeOtherHandIota) ~= "function" then
        error("写入另一只手需要服务端安装 cc_hex_plugin 1.0.5+", 2)
    end
    local ok, reason = hexIota.writeOtherHandIota(encode(value, 0))
    if not ok then error("写入另一只手失败: " .. tostring(reason), 2) end
    return true
end

function bridge.writeIota(value)
    local name, slot = target()
    local snbt = encode(value, 0)
    local ok, reason = hexIota.writeIota(name, slot, snbt)
    if not ok then error("写入容器失败: " .. tostring(reason), 2) end
    return true
end

bridge.encode = function(value) return encode(value, 0) end
bridge.decode = function(snbt) return decode(snbt, 0) end
return bridge
