local text = {}

function text.identifier(name)
    return type(name) == "string" and name:match("^[A-Za-z_][A-Za-z0-9_]*$") ~= nil
end

function text.rawKey(name)
    return text.identifier(name) and name ~= "true" and name ~= "false"
        and name ~= "null" and name ~= "garbage"
end

function text.patternKey(name)
    return text.identifier(name) or name:match("^[{}>%*%+%=</%-]$") ~= nil
end

local errors = {
    stack_count_not_one = "请只放入一个物品",
    invalid_peripheral_name = "外设名称无效",
    empty_slot = "指定槽位或另一只手为空",
    not_iota_holder = "该物品不能保存 Iota",
    item_rejected_iota = "该物品拒绝写入此 Iota",
    not_pocket_computer = "请使用掌上电脑",
    pocket_not_in_hand = "请将掌上电脑拿在手中",
    pocket_not_carried_by_player = "请让玩家携带掌上电脑",
    expected_spell_list = "法术必须是 Iota 列表",
    empty_spell = "法术为空",
    mishap = "施法时发生失误",
    requires_enlightenment = "需要先获得启迪",
    spectator_cannot_cast = "旁观者无法施法",
    peripheral_not_found = "找不到外设",
    not_inventory = "外设不是容器",
    inventory_unloaded = "容器未加载",
    inventory_read_only = "容器只读",
    slot_out_of_range = "槽位编号超出范围",
    invalid_iota_argument = "Iota 参数无效，请检查类型、列表索引、大小和嵌套深度",
    invalid_iota_snbt = "Iota 的 SNBT 数据无效",
    invalid_iota = "Iota 无效",
}

local details = {
    ["expected an Iota value or a consecutive list starting at 1"] = "需要一个 Iota 或从 1 开始的连续列表，也请检查法术是否过大",
    ["Iota is too large or deeply nested"] = "Iota 过大或嵌套过深",
    ["invalid pattern"] = "图案无效",
    ["Iota list is too deeply nested"] = "Iota 列表嵌套过深",
    ["missing or unknown type/data"] = "Iota 的类型或数据缺失、无法识别",
    ["expected list data"] = "需要列表数据",
    ["expected an Iota in the list"] = "列表中存在无效的 Iota",
    ["data does not match type"] = "Iota 数据与类型不匹配",
    ["unknown or malformed block/item type"] = "方块或物品类型未知或格式有误",
}

function text.reason(reason)
    local detail = tostring(reason)
    for code in detail:gmatch("[a-z_]+") do
        if errors[code] then
            local suffix = detail:match(code .. ":%s*(.+)$")
            local message = errors[code]
            if suffix then
                local limit = suffix:match("^expected 1 to (%d+) characters$")
                local slots = suffix:match("^expected 1%.%.(%d+)$")
                if limit then message = "SNBT 长度应为 1 到 " .. limit .. " 个字符"
                elseif slots then message = "槽位编号应为 1 到 " .. slots
                else message = details[suffix] or (message .. "，" .. suffix) end
            end
            return message .. " (" .. code .. ")"
        end
    end
    return detail
end

return text
