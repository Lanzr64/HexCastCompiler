# HexCastCompiler
English | [Chinese](README.md)

An in-game Hex Casting compiler for CC:Tweaked. This branch uses the server-side `cc_hex_plugin` global `hexIota` API to read and write an Iota item in a named inventory peripheral. It does not require Ducky Peripherals or a focal port.

## Install CC Hex Inventory Bridge

Put `cc_hex_plugin` in your Minecraft instance's `mods` directory. **Writing to a held item requires version 1.0.5 or later**. The bundled [1.0.4](mods/cc_hex_plugin-1.0.4.jar) supports inventory access only. This mod targets Minecraft 1.20.1 and requires CC:Tweaked and Hex Casting.

- **Multiplayer** requires the mod on the server for `hexIota`. Players can also install the same JAR locally to use the pattern editor, file uploads, and desktop editor. Clients still need the CC:Tweaked and Hex Casting versions required by the server.
- **Single-player** uses the same JAR in the local instance's `mods` folder for both `hexIota` and the client tools.

### Write to a held focus

Install the compiler on a pocket computer. Hold it in either hand with a writable focus in the other, then run `hex_hand demo.hex` or `hex --hand demo.hex`. Successful compilation overwrites the Iota in the focus without casting. This command skips inventory configuration and never falls back to inventory writes.

### Write to an inventory

Before running `hex demo.hex`, edit `hccConfig.lua` in the installation directory. Set `inventoryName` to an adjacent side (`top`, `bottom`, `front`, `back`, `left`, or `right`) and `slot` to a one-based slot number.

```lua
return { inventoryName = "top", slot = 1 }
```

The slot must contain a writable Iota item. `iotaBridge.lua` converts the compiler's Lua values to Hex Casting SNBT. The downloader preserves an existing `hccConfig.lua`.

With server plugin 1.0.16 or later, both `hex` and `hex_hand` can write any registered Iota type the server can still deserialize. Use `iotaTools append raw` to save a value under a name such as `sample`, then write `%sample` in your spell to push it or `%%sample` to insert it without an escape. Existing mappings continue to work. References to entities that have disappeared may no longer resolve.

## Use the client tools

1. **Edit `hexMap`**. Press `F9` in-game, choose a workspace, and add pattern mappings. The default is the instance's `hexcastcompiler` directory. Hold an ancient scroll in your offhand to record its Great Spell pattern for the current world.

   ![The F9 hexMap editor with the addition pattern preview and mapping key](docs/screenshots/pattern-editor.png)

2. **Upload scripts and mappings**. Open a CC computer or turtle terminal and press `F8` or click **Upload file**. Browse folders or search filenames and relative paths in the same workspace to select a `hexMap` or `.hex` file. CC writes it to the shell's current directory using its original filename. For the default root installation, run `cd /` before uploading `hexMap`; for a custom installation, switch to that directory.

   ![The CC upload window with nested folders expanded and survey.hex selected](docs/screenshots/cc-file-upload.png)

3. **Open the desktop editor**. On Windows x64, click **Open Editor** below **Upload file** to edit the same workspace. The editor supports highlighting, completion, and split tabs. Press `Ctrl+S` to save. The editor offers to open Microsoft's download page if WebView2 Runtime is missing.

   ![The desktop editor showing example.hex and survey.hex side by side](docs/screenshots/desktop-editor.png)

## One-file offline install

Transfer [HCCInstaller.lua](HCCInstaller.lua) to the CC computer and run `HCCInstaller`. The installer contains every runtime file and does not use HTTP. It installs programs and configuration directly in the root directory `/` by default and the completion script at `/startup.lua`; `HCCInstaller <directory>` chooses another program destination. If the root already has a startup script, the installer uses `/startup/hcc.lua` without replacing that script. Programs such as `hex`, `hedit`, and `iotaTools` can then be run from any directory, with shell completion available immediately and after reboot. Edit `/hccConfig.lua` for the inventory side and slot. Existing `/hexMap` and `/hccConfig.lua` are preserved; updated program files are backed up with an `.hcc-backup` suffix. Developers can regenerate the bundle with `node tools/build-installer.js`.
Mapping keys and macro names use ASCII identifiers. Compiler errors are printed in Chinese and require a terminal with Chinese font support. For manual updates, include `hccCompiler.lua` and `hccText.lua`.

## Quick Start
[jump to turtorial](TUTORIAL.md)

`hex` writes to the configured Iota holder only after the entire input, its imports, and expanded functions compile successfully. Chinese diagnostics include the source file, line, import or call site, and server error code when available. Relative `@include` paths resolve from the containing source file. Function argument counts must match, and circular imports and recursive macro calls stop compilation.

## files

1. hexMap
   the compiler core map, complete the hexMap table to use it
2. hex.lua
   the compiler
   `Usage: hex <path>`
3. hedit.lua
   the text editor for in game edit hex code(hex code is code that use hexMap)
4. iotaTools.lua
   the helpful tool for complete hexMap and decompilation
    `Usage: iotaTools <cmd> [Param]`
    cmd can be :
    - `toStr`: save the configured slot's Iota as `_toStr_out`
    - `dec`: decompile a list containing patterns, raw values and nested lists from the configured slot to `_dec_out`
    - `append`: add patterns or raw Iotas read from the configured slot to `hexMap`
   
5. startup.lua
   installed at `/startup.lua` (or `/startup/hcc.lua` if one already exists) to add the program path and argument completion


## test
   provides my test hexmap mapping table and two test spells

Run `lua tools/test-compiler.lua` from the repository root with Lua 5.2 or newer to check that invalid input never writes, and verify arguments, imports, nested lists, and the existing spell examples.

## vscode syntax Support extension
[HexCast Compiler Support - Visual Studio Marketplace](https://marketplace.visualstudio.com/items?itemName=Lanzr.hexcast-compiler-support)
