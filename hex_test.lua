-- 临时编译测试。把下面的内容换成 Hex 源码，运行 hex_test 即可。
-- result 是编译好的 Lua 列表，测试代码可放在文件末尾的 return 之前。
local code = [=[
me
pos
%(1, 2, 3)
+
]=]

local result, reason = require("hccCompiler").execute("test", { "inline.hex" }, code)
if not result then return nil, reason end

-- 在这里检查 result，例如 result[1].angles。
print(textutils and textutils.serialize(result) or require("iotaBridge").encode(result))
return result
