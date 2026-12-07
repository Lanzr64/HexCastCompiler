# HexCastCompiler
English | [Chinese](README.md)

An in-game Hex Casting compiler for CC:Tweaked. This branch uses the server-side `cc_hex_plugin` global `hexIota` API to read and write an Iota item in a named inventory peripheral. It does not require Ducky Peripherals or a focal port.

Install CC:Tweaked, Hex Casting, and `cc_hex_plugin` 1.0.1 or newer on the server. Edit `hccConfig.lua` with a directly adjacent side (`top`, `bottom`, `front`, `back`, `left`, or `right`) and a one-based slot number. Wired network inventory names are not supported by the current bridge version:

```lua
return { inventoryName = "top", slot = 1 }
```

The slot must contain a writable Iota item. `iotaBridge.lua` converts the compiler's Lua values to Hex Casting SNBT. The downloader preserves an existing `hccConfig.lua`.

## One-file offline install

Transfer [HCCInstaller.lua](HCCInstaller.lua) to the CC computer and run `HCCInstaller`. The installer contains every runtime file and does not use HTTP. It installs programs and configuration under `/hcc` by default and the completion script at `/startup.lua`; `HCCInstaller <directory>` chooses another program destination. If the root already has a startup script, the installer uses `/startup/hcc.lua` without replacing that script. Programs such as `hex`, `hedit`, and `iotaTools` can then be run from any directory, with shell completion available immediately and after reboot. Edit `/hcc/hccConfig.lua` for the inventory side and slot. Existing `/hcc/hexMap` and `/hcc/hccConfig.lua` are preserved; updated program files are backed up with an `.hcc-backup` suffix. Developers can regenerate the bundle with `node tools/build-installer.js`.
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
   installed at `/startup.lua` (or `/startup/hcc.lua` if one already exists) to add the program path and argument completion


## test
   provides my test hexmap mapping table and two test spells

## vscode syntax Support extension
[HexCast Compiler Support - Visual Studio Marketplace](https://marketplace.visualstudio.com/items?itemName=Lanzr.hexcast-compiler-support)
