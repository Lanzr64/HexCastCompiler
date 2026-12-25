local directory = hccDirectory or fs.getDir(shell.getRunningProgram())
local programPath = "/" .. directory
local currentPath = shell.path()
if not (":" .. currentPath .. ":"):find(":" .. programPath .. ":", 1, true) then
    shell.setPath(currentPath .. ":" .. programPath)
end
for _, name in ipairs({ "hex", "runhex", "hex_hand", "hex_old", "hedit", "iotaTools" }) do
    shell.setAlias(name, "/" .. fs.combine(directory, name .. ".lua"))
end

local ccm = require "cc.completion"
local completion = require("cc.shell.completion")
local path_complete = completion.build(
    completion.file
)
assert(loadfile(fs.combine(directory, "hexMap"), nil, _ENV))()
local hexMapKey = {}
for name, iota in pairs(hexMap) do
    table.insert(hexMapKey, name)
end
local function iotaTools_completion(shell, index, partial, previousArgs)
    if index == 1 then
        return ccm.choice(partial, {"append", "toStr", "dec", "view" })
        
    elseif index == 2 then
        if previousArgs[2] == "append" then
            return ccm.choice(partial, { "pattern", "raw" })
        elseif previousArgs[2] == "view" then
            return ccm.choice(partial, hexMapKey)
        end
    elseif index == 3 then
        if previousArgs[3] == "raw" then
            return ccm.choice(partial, { "list" })
        end
    end
    return nil
end

shell.setCompletionFunction(fs.combine(directory, "iotaTools.lua"), iotaTools_completion)
shell.setCompletionFunction(fs.combine(directory, "hex.lua"), path_complete)
shell.setCompletionFunction(fs.combine(directory, "runhex.lua"), path_complete)
shell.setCompletionFunction(fs.combine(directory, "hex_hand.lua"), path_complete)
shell.setCompletionFunction(fs.combine(directory, "hedit.lua"), path_complete)
