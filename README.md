# HexCastCompiler
Chinese | [English](README_EN.md)

一个在 CC:Tweaked 中运行的 Hex Casting 编译器。通过服务端 `cc_hex_plugin` 提供的 `hexIota` API，可将法术写入玩家手中的焦点或库存中的 Iota 物品，无需 Ducky Peripherals 的 focal port。

## 安装 CC Hex Inventory Bridge

将 `cc_hex_plugin` 放进 Minecraft 实例的 `mods` 目录。**手持写入需要 1.0.5 或更高版本**。仓库随附的 [1.0.4](mods/cc_hex_plugin-1.0.4.jar) 只支持库存模式。适用于 Minecraft 1.20.1，需要 CC:Tweaked 和 Hex Casting。

- **多人游戏**需要在服务端安装该 Mod 来提供 `hexIota`。玩家可在客户端选装同一个 JAR，启用图案编辑、上传和桌面编辑器。客户端仍需安装服务器要求的 CC:Tweaked 和 Hex Casting。
- **单人游戏**只需把 JAR 放进本地实例的 `mods`，即可使用 `hexIota` 和客户端工具。

### 编译提示

在 CC 中运行新版 `HCCInstaller`。手动更新时请一并复制 `hccText.lua` 和 `hccCompiler.lua`。编译错误直接用 `print` 输出中文，需要终端支持中文显示。映射键、函数名和参数名使用 ASCII 标识符，图案仍可使用原有运算符。

掌上电脑使用 `runhex demo.hex 3` 直接施法，源码中的 `$1` 取值为 3。

### 写入另一只手的焦点

在掌上电脑上安装编译器，一手拿这台电脑，另一手拿一个可写焦点。主副手可以互换。在掌上电脑中运行 `hex_hand demo.hex`（等同于 `hex --hand demo.hex`）。

编译成功后会覆盖焦点中的 Iota，不会施法。此模式无需配置库存，写入失败也不会改写库存。`empty_slot` 表示另一只手为空，`not_iota_holder` 表示物品无法存储 Iota，`item_rejected_iota` 表示物品拒绝写入，请检查焦点是否已封印。

### 写入库存

使用 `hex demo.hex` 前，编辑安装目录中的 `hccConfig.lua`。`inventoryName` 填紧邻 CC 电脑的库存方位 `top`、`bottom`、`front`、`back`、`left` 或 `right`，`slot` 从 1 开始。

```lua
return { inventoryName = "top", slot = 1 }
```

目标槽位必须有可写 Iota 的物品。空槽、错误物品、只读库存等情况会由 `hexIota` 返回错误。写入扩展 Mod 的任意已注册 Iota 类型需要服务端安装 `cc_hex_plugin` 1.0.16 或更高版本。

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

安装器已内嵌 `hex.lua`、`hex_hand.lua`、`runhex.lua`、`hccCompiler.lua`、`hccText.lua`、`hex_old.lua`、`hedit.lua`、`iotaTools.lua`、`iotaDecompiler.lua`、`iotaBridge.lua`、`hexMap`、`hccConfig.lua` 和 `startup.lua`，运行时无需 HTTP。默认将程序、`hexMap` 和配置直接安装到根目录 `/`，将自动补全脚本安装到 `/startup.lua`。也可用 `HCCInstaller <目录>` 指定程序目录。如果根目录已有自己的 `startup.lua`，则改用 `/startup/hcc.lua`，不覆盖原脚本。`hex`、`hex_hand`、`hedit`、`iotaTools` 等程序安装后即可从任意目录运行，参数自动补全也会生效，重启后继续可用。已有的 `/hexMap` 和 `/hccConfig.lua` 会保留，更新过的程序文件会先备份为 `.hcc-backup`。

修改运行文件后，可在开发机执行 `node tools/build-installer.js` 重新生成安装器。

## 快速入门
[点此查看教程](TUTORIAL.md)

`hex` 仅在整个输入及其导入文件、函数展开全部解析成功后写入核心。编译错误以中文显示，保留文件路径、行号、导入和调用位置，以及服务端错误码。`@include` 的相对路径以当前源码文件所在目录为基准，函数参数数量必须一致，循环导入和递归宏调用会中止编译。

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

`iotaTools append raw` 将服务器返回的值原样序列化到 `rawMap`，包括扩展 Mod 的 `{type, snbt}` 单项。`iotaTools append raw list` 将读取列表的每一项分别命名保存，嵌套列表保留层级。假设录入时命名为 `sample`，在源码中写 `%sample` 即可将它压栈，写 `%%sample` 可直接插入原始值。服务端仍需能解析该值，例如实体引用可能随实体消失而失效。

`iotaBridge.lua` 负责 Lua Iota 与 Hex Casting SNBT 的转换；`hccConfig.lua` 保存库存外设名和槽位。安装器会保留已有的 `hccConfig.lua`。

5. startup.lua  
   安装到主目录 `/startup.lua`（已有启动脚本时安装到 `/startup/hcc.lua`），提供程序搜索路径和参数自动补全功能

## 测试内容  
   提供我的测试hexMap映射表及两个测试法术

在仓库根目录用 Lua 5.2 或以上版本运行 `lua tools/test-compiler.lua`，可检查错误输入不写入核心、函数参数、导入路径、嵌套列表和现有法术样例。

## vscode 语法支持插件
[HexCast Compiler Support - Visual Studio Marketplace](https://marketplace.visualstudio.com/items?itemName=Lanzr.hexcast-compiler-support)
