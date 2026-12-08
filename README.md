# HexCastCompiler
Chinese | [English](README_EN.md)

一个在 CC:Tweaked 中运行的 Hex Casting 编译器。本分支使用服务端 `cc_hex_plugin` 的全局 `hexIota` API，读写库存外设指定槽位内的 Iota 物品，无需 Ducky Peripherals 的 focal port。

## 安装 CC Hex Inventory Bridge

下载 [cc_hex_plugin-1.0.4.jar](mods/cc_hex_plugin-1.0.4.jar)，放进 Minecraft 实例的 `mods` 目录。适用于 Minecraft 1.20.1，需要 CC:Tweaked 和 Hex Casting。已在 Forge 47.3.0、CC:Tweaked 1.114.0 和 Hex Casting 0.11.1 上验证。

- **多人游戏**需要在服务端安装该 Mod 来提供 `hexIota`。玩家可在客户端选装同一个 JAR，启用图案编辑、上传和桌面编辑器。客户端仍需安装服务器要求的 CC:Tweaked 和 Hex Casting。
- **单人游戏**只需把 JAR 放进本地实例的 `mods`，即可使用 `hexIota` 和客户端工具。

安装编译器后，编辑安装目录中的 `hccConfig.lua`。`inventoryName` 填紧邻 CC 电脑的库存方位 `top`、`bottom`、`front`、`back`、`left` 或 `right`，`slot` 从 1 开始。

```lua
return { inventoryName = "top", slot = 1 }
```

目标槽位必须有可写 Iota 的物品。空槽、错误物品、只读库存等情况会由 `hexIota` 返回错误。写入支持图案、数字、布尔、向量及其列表，和 mod 的安全类型限制一致。

## 使用客户端工具

1. **编辑 `hexMap`**。进入世界后按 `F9`，选择工作区并添加图案映射。默认工作区是游戏实例下的 `hexcastcompiler`。副手持有远古卷轴时，可记录当前世界的相应卓越法术。

   ![F9 的 hexMap 编辑页，显示加法图案预览和映射关键字](docs/screenshots/pattern-editor.png)

2. **上传脚本和映射**。打开 CC 电脑或海龟终端，按 `F8` 或点击窗口旁的「上传文件」。在同一工作区内展开目录，或按文件名和相对路径搜索，然后选择 `hexMap` 或 `.hex`。文件以原文件名写入 CC shell 当前目录。默认安装到根目录时，可先执行 `cd /` 再上传 `hexMap`；自定义安装目录时，切换到对应目录。

   ![CC 上传窗口中展开的子目录和选中的 survey.hex](docs/screenshots/cc-file-upload.png)

3. **打开桌面编辑器**。Windows x64 客户端可点击「上传文件」下方的「打开编辑器」，使用同一工作区。编辑器支持高亮、补全和标签页拆分，按 `Ctrl+S` 保存。缺少 WebView2 Runtime 时，窗口会提示打开微软下载页。

   ![左右拆分的桌面编辑器同时显示 example.hex 和 survey.hex](docs/screenshots/desktop-editor.png)

## 单文件离线安装

只需将 [HCCInstaller.lua](HCCInstaller.lua) 传入 CC 电脑并运行：

```lua
HCCInstaller
```

安装器已内嵌 `hex.lua`、`hex_old.lua`、`hedit.lua`、`iotaTools.lua`、`iotaDecompiler.lua`、`iotaBridge.lua`、`hexMap`、`hccConfig.lua` 和 `startup.lua`，运行时无需 HTTP。默认将程序、`hexMap` 和配置直接安装到根目录 `/`，将自动补全脚本安装到 `/startup.lua`；也可用 `HCCInstaller <目录>` 指定程序目录。如果根目录已有自己的 `startup.lua`，则改用 `/startup/hcc.lua`，不覆盖原脚本。`hex`、`hedit`、`iotaTools` 等程序安装后即可从任意目录运行，参数自动补全也会生效，重启后继续可用。请编辑 `/hccConfig.lua` 配置库存方位和槽位。已有的 `/hexMap` 和 `/hccConfig.lua` 会保留；更新过的程序文件会先备份为 `.hcc-backup`。

修改运行文件后，可在开发机执行 `node tools/build-installer.js` 重新生成安装器。

## 快速入门
[点此查看教程](TUTORIAL.md)

`hex` 仅在整个输入及其导入文件、函数展开全部解析成功后写入核心。错误使用英文显示为 `文件路径:行号: 原因`，并附带导入或调用位置；找不到核心时只显示 `Core not found.`。`@include` 的相对路径以当前源码文件所在目录为基准，函数参数数量必须一致，循环导入和递归宏调用会中止编译。

## 文件说明

1. hexMap  
   编译器核心映射表，需完成hexMap映射后方可使用。

2. hex.lua  
   编译器脚本  
   使用方法：`hex <法术文件>`

3. hedit.lua  
   游戏内编辑器，用于编辑hex文件（即基于hexMap使用的代码）

4. iotaTools.lua  
   用于辅助完善hexMap和反编译的工具  
   使用方法：`iotaTools <命令> [参数]`  
   命令可选：  
   - `toStr`：将配置的库存槽位中的 Iota 转为字符串并保存至 `_toStr_out` 文件
   - `dec`：根据 hexMap 对该槽位中的 Iota 列表进行反编译，支持图案、数字、矢量、布尔值、空值、垃圾值和嵌套列表，结果存入 `_dec_out` 文件
   - `append`：读取该槽位中的 Iota，将新图案或原始 Iota 追加到 `hexMap`

`iotaTools append raw` 将服务器返回的值原样序列化到 `rawMap`，包括扩展 Mod 的 `{type, snbt}` 单项。`iotaTools append raw list` 将读取列表的每一项分别命名保存，嵌套列表保留层级。保存到 `rawMap` 的扩展值在编译时会保留其 SNBT，最终写入仍由服务端的类型支持决定。

`iotaBridge.lua` 负责 Lua Iota 与 Hex Casting SNBT 的转换；`hccConfig.lua` 保存库存外设名和槽位。安装器会保留已有的 `hccConfig.lua`。

5. startup.lua  
   安装到主目录 `/startup.lua`（已有启动脚本时安装到 `/startup/hcc.lua`），提供程序搜索路径和参数自动补全功能

## 测试内容  
   提供我的测试hexMap映射表及两个测试法术

在仓库根目录用 Lua 5.2 或以上版本运行 `lua tools/test-compiler.lua`，可检查错误输入不写入核心、函数参数、导入路径、嵌套列表和现有法术样例。

## vscode 语法支持插件
[HexCast Compiler Support - Visual Studio Marketplace](https://marketplace.visualstudio.com/items?itemName=Lanzr.hexcast-compiler-support)
