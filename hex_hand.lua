-- Use the compiler installed alongside this command, even from a different cwd.
if not arg[1] then
    print("用法 hex_hand <路径>")
    return
end
local directory = fs.getDir(shell.getRunningProgram())
return shell.execute("/" .. fs.combine(directory, "hex.lua"), "--hand", arg[1])
