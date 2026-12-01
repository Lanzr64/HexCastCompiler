# HexCastCompiler
English | [Chinese](README.md)

An in-game Hex Casting compiler for CC:Tweaked. This branch uses the server-side `cc_hex_plugin` global `hexIota` API to read and write an Iota item in a named inventory peripheral. It does not require Ducky Peripherals or a focal port.

## Install CC Hex Inventory Bridge

Download [cc_hex_plugin-1.0.4.jar](mods/cc_hex_plugin-1.0.4.jar) and put it in your Minecraft instance's `mods` directory. This build targets Minecraft 1.20.1 and requires CC:Tweaked and Hex Casting. It was tested with Forge 47.3.0, CC:Tweaked 1.114.0, and Hex Casting 0.11.1.

- **Multiplayer** requires the mod on the server for `hexIota`. Players can also install the same JAR locally to use the pattern editor, file uploads, and desktop editor. Clients still need the CC:Tweaked and Hex Casting versions required by the server.
- **Single-player** uses the same JAR in the local instance's `mods` folder for both `hexIota` and the client tools.

After installing the compiler, edit `hccConfig.lua` in its installation directory. Set `inventoryName` to an adjacent side (`top`, `bottom`, `front`, `back`, `left`, or `right`) and `slot` to a one-based slot number.

```lua
return { inventoryName = "top", slot = 1 }
```

The slot must contain a writable Iota item. `iotaBridge.lua` converts the compiler's Lua values to Hex Casting SNBT. The downloader preserves an existing `hccConfig.lua`.

## Use the client tools

1. **Edit `hexMap`**. Press `F9` in-game, choose a workspace, and add pattern mappings. The default is the instance's `hexcastcompiler` directory. Hold an ancient scroll in your offhand to record its Great Spell pattern for the current world.

   ![The F9 hexMap editor with the addition pattern preview and mapping key](docs/screenshots/pattern-editor.png)

2. **Upload scripts and mappings**. Open a CC computer or turtle terminal and press `F8` or click **Upload file**. Browse folders or search filenames and relative paths in the same workspace to select a `hexMap` or `.hex` file. CC writes it to the shell's current directory using its original filename. If the compiler was installed in `/hcc`, run `cd /hcc` before uploading `hexMap`.

   ![The CC upload window with nested folders expanded and survey.hex selected](docs/screenshots/cc-file-upload.png)

3. **Open the desktop editor**. On Windows x64, click **Open Editor** below **Upload file** to edit the same workspace. The editor supports highlighting, completion, and split tabs. Press `Ctrl+S` to save. The editor offers to open Microsoft's download page if WebView2 Runtime is missing.

   ![The desktop editor showing example.hex and survey.hex side by side](docs/screenshots/desktop-editor.png)

## One-file offline install

Transfer [HCCInstaller.lua](HCCInstaller.lua) to the CC computer and run `HCCInstaller` from its root directory. The installer contains every runtime file and does not use HTTP. Run `HCCInstaller <directory>` to choose another destination. Existing `hexMap`, `hccConfig.lua`, and `startup.lua` files are preserved; changed program files are backed up with an `.hcc-backup` suffix before replacement. Restart the computer after a fresh `startup.lua` installation to enable shell completion. Developers can regenerate the bundle with `node tools/build-installer.js`.
## Quick Start
[jump to turtorial](TUTORIAL.md)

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
   the initial script in cc computer lanuch,and provide param completion


## test
   provides my test hexmap mapping table and two test spells

## vscode syntax Support extension
[HexCast Compiler Support - Visual Studio Marketplace](https://marketplace.visualstudio.com/items?itemName=Lanzr.hexcast-compiler-support)
