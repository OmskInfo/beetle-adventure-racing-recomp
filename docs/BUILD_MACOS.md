# Building on macOS (Intel, Big Sur 11.7)

> **Experimental and not yet built on a Mac.** The macOS changes on the `macos-port` branch carry
> over the fixes that made the Tetrisphere recomp run on an Intel Mac under Big Sur
> (OmskInfo/Blocksphere, branch `macos-port`). Expect build errors on the first attempt and
> iterate. Report the **first** error a step prints, not only the last lines.

You need your own **USA** ROM (SHA-1 `e5ab4d226c08d22f68a2edcc48870203e67454b8`). Everything derived
from it (the ROM, the decomp's ELF, `RecompiledFuncs/`, the finished app) stays on your Mac. Never
commit or share those files.

On macOS, RT64 renders with **Metal**. You do not need Vulkan or MoltenVK.

## What is different on macOS

All of these are switched on only for macOS; Windows and Linux builds are unchanged.

| Change | Where | Why | Turn it off |
|---|---|---|---|
| Standard headers are pre-included in every C++ file | `include/macos/macos_libcxx_prelude.h`, `CMakeLists.txt` | Xcode 13's libc++ (the newest on Big Sur) does not include them indirectly, and the vendored libraries rely on that | — |
| The game-start wait uses a mutex and condition variable instead of `std::atomic::wait` | `lib/N64ModernRuntime/librecomp/src/recomp.cpp` | Xcode 13's libc++ marks `std::atomic::wait`/`notify_all` unavailable | — |
| `get_default_game_input_descriptions` is no longer `constexpr` | `lib/RecompFrontend/recompinput/src/input_types.cpp` | Xcode 13's libc++ has no constexpr `std::string`; the function only initialises a static at startup | — |
| `<cuchar>` is included only where it exists | `lib/N64ModernRuntime/librecomp/src/recomp.cpp` | Xcode 13's libc++ has no `<cuchar>`; the file uses nothing from it | — |
| Five `string_view` lines and three `parse_file` calls changed in each vendored N64Recomp | `lib/N64Recomp`, `lib/N64ModernRuntime/N64Recomp` | Xcode 13's libc++ lacks the C++20 iterator-pair `string_view` constructor and `char8_t` support | — |
| 30 fixes to plume's Metal backend, compiled from a build-tree copy | `cmake/macos-rt64-patches.cmake` | macOS 11 lacks APIs plume uses; state bugs lost depth testing; Intel drivers skip clear-only passes; seven Metal objects were released once too often, which crashed this game at quit; descriptor updates after a window resize went into the wrong set | `PLUME_NO_EMPTY_CLEAR_WORKAROUND=1` for the clear fix |
| 3D draws always blend through the shader's second output | same file (`rt64_raster_shader.cpp` copy) | Intel Mac drivers otherwise store no depth for RT64's 3D draws, so hidden surfaces show through | `RT64_NO_DUAL_SOURCE_WORKAROUND=1` |
| RT64 "idle work" is off | `src/main/rt64_render_context.cpp`, `lib/RecompFrontend/.../rt64_render_context.cpp` | the Intel driver crashed in that background dispatch | `BAR_RT64_IDLE_WORK=1` |
| The window is not high-DPI | `src/main/main.cpp` | RT64 sizes its Metal output in points; a high-DPI window shrank the fullscreen picture into a corner | `BAR_MAC_HIGHDPI=1` |
| SDL loads the community controller database (SDL_GameControllerDB), copied beside the executable | `assets/controllers/gamecontrollerdb.txt`, `src/main/main.cpp`, `CMakeLists.txt` | without it a generic USB pad is a joystick SDL has no layout for, and the game ignores it | point `SDL_GAMECONTROLLERCONFIG_FILE` at another file |
| Fullscreen is switched through SDL on the main thread, not RT64's `setFullScreen` | `src/main/main.cpp`, both `rt64_render_context.cpp` | RT64's macOS path only toggles and loses track of the window's state; later launches came up distorted | — |
| The process ends with `_Exit` after the runtime has shut down | `src/main/main.cpp` | a static destructor crashed inside `free()` at exit; all threads, saving included, are already joined | — |
| SDL's HIDAPI controller drivers are off | `src/main/main.cpp` | with a generic USB pad, macOS wrote past an SDL buffer and crashed at random | `SDL_JOYSTICK_HIDAPI=1` |
| Settings and saves live in `~/Library/Application Support/beetle-adventure-racing-recomp` | `src/game/config.cpp` | the macOS convention; RecompFrontend uses the same folder | put a `portable.txt` beside the executable |
| A crash prints a backtrace | `src/main/bar_crash.cpp` | same handler as Linux | — |

Every one of these was **found on Tetrisphere**, which uses the same RT64 renderer. None has yet
been measured on Beetle Adventure Racing.

Not carried over from Tetrisphere: its startup-deadlock fix. RT64's Metal setup waits on the main
thread, and Tetrisphere blocked the main thread during setup. This port does not: librecomp runs
renderer setup on its game thread while the main thread keeps pumping SDL events
(`lib/N64ModernRuntime/librecomp/src/recomp.cpp`, `recomp::start`). If the game hangs at a black
window on first launch, this is the first thing to check.

## 1. Install the tools (one time)

1. **Xcode 13.2.1** (the newest that runs on Big Sur). Install the full Xcode, not only the Command
   Line Tools, open it once to accept the licence, then select it:

   ```bash
   sudo xcode-select -s /Applications/Xcode.app
   ```

   The Metal shader compiler must be available. This should print a version, not an error:

   ```bash
   xcrun -sdk macosx metal --version
   ```

2. **CMake 3.20 or newer** (the macOS `.dmg` from cmake.org), with its tools on your PATH:

   ```bash
   echo 'export PATH="/Applications/CMake.app/Contents/bin:$PATH"' >> ~/.zshrc
   ```

3. **Ninja** (`ninja-mac.zip` from the Ninja releases page on GitHub), moved into a folder on your
   PATH:

   ```bash
   mkdir -p ~/bin && mv ~/Downloads/ninja ~/bin/ && chmod +x ~/bin/ninja
   ```

   ```bash
   echo 'export PATH="$HOME/bin:$PATH"' >> ~/.zshrc
   ```

   If macOS blocks it as from an "unidentified developer":

   ```bash
   xattr -d com.apple.quarantine ~/bin/ninja
   ```

4. **Python 3.11 or newer** from python.org (the "macOS 64-bit universal2 installer"). Big Sur's own
   `python3` is too old.

Open a new Terminal window and check the versions:

```bash
cmake --version; ninja --version; python3 --version
```

## 2. Get the source and SDL2

```bash
git clone -b macos-port https://github.com/OmskInfo/beetle-adventure-racing-recomp.git
```

```bash
cd beetle-adventure-racing-recomp
```

Download `SDL2-2.30.11.dmg` from the SDL releases page on GitHub
(github.com/libsdl-org/SDL/releases/tag/release-2.30.11), open it, and copy `SDL2.framework` into
the project:

```bash
mkdir -p .local/macos && cp -R /Volumes/SDL2/SDL2.framework .local/macos/
```

## 3. Build the recompiler

```bash
scripts/setup.sh
```

This builds `N64Recomp` and `RSPRecomp` and copies them to the repository root.

## 4. Build the decomp's ELF

The recompiler reads a symbol-rich ELF that the decomp (`lib/bar-decomp`) builds from your ROM with
`make recomp`. The decomp builds **only on Ubuntu 22.04 or newer**: its Makefile uses GNU `sed -i`
and `sha1sum`, a Linux MIPS binutils, and Linux builds of its own tools. So on a Mac this step runs
in an Ubuntu 24.04 **Docker** container, with this folder shared into it. The ROM, the decomp's build
output and the ELF all stay in this folder on your Mac.

1. Install **Docker Desktop** for Intel Macs. Current releases need a newer macOS, so on Big Sur you
   need an older release from Docker's release notes page; pick the newest one that lists macOS 11.
   Start it and wait until it says it is running.

2. Run, with the path to your ROM:

   ```bash
   scripts/macos-build-elf.sh /path/to/your/rom.z64
   ```

   It checks the ROM's SHA-1, copies it to `lib/bar-decomp/baserom.us.z64`, then in the container
   installs the decomp's dependencies, builds its tools, splits the ROM and builds the ELF into
   `elf/recomp.elf`. The first run downloads Ubuntu and packages and takes a while.

The vendored decomp is missing a few of the IDO compiler's files (its own `.gitignore` excludes
`bin/` folders, and this repo's excludes `*.o`). `scripts/decomp-elf-in-ubuntu.sh` fetches just those
from the `decompals/ido-static-recomp` commit the decomp pins, without overwriting anything.

## 5. Recompile the game to C

```bash
./N64Recomp beetle-adventure-racing-recomp.toml
```

```bash
scripts/fix-recompiled.sh
```

`fix-recompiled.sh` is mandatory after every `N64Recomp` run. The audio microcode
(`rsp/aspMain.cpp`) is already in the repository, so there is no RSPRecomp step.

## 6. Configure and build

```bash
cmake -S . -B build-macos -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_C_COMPILER=clang -DCMAKE_CXX_COMPILER=clang++ -DCMAKE_OSX_ARCHITECTURES=x86_64 -DCMAKE_OSX_DEPLOYMENT_TARGET=11.0 -DSDL2_DIR="$PWD/.local/macos/SDL2.framework/Resources/CMake"
```

```bash
cmake --build build-macos -j
```

The first build compiles RT64 and its Metal shaders and takes a while.

## 7. Run

```bash
build-macos/beetle-adventure-racing-recomp
```

The launcher asks for your ROM the first time.

**Known issue: do not resize with MSAA on.** With MS Anti-Aliasing at 2x or 4x, any change of window
size during a session (switching Window Mode, dragging the window corner, the green fullscreen button)
fills the picture and menus with garbage until the app is restarted. Starting fullscreen and staying
there renders correctly with MSAA and the other enhancements. MSAA None resizes cleanly. Details in
`docs/KNOWN_ISSUES.md`.

**Controllers.** The log lists every pad SDL sees, for example
`#0 "Generic USB Joystick" game_controller=1 guid=...`. `game_controller=0` means SDL has no button
layout for that pad, and the game ignores it. The GUID is what a layout is matched on; report it if
your pad shows `0`. If the first launch ran without a recognised pad, it saved the keyboard as
player 1. Assign the pad in the launcher's controls menu, or delete `input.json` from the settings
folder so the next launch picks the pad up as player 1.

## 8. Make an app (optional)

To start the game from Launchpad, the Dock or the Applications folder instead of Terminal:

```bash
scripts/macos-make-app.sh --install
```

This creates `.local/Beetle Adventure Racing.app` from `build-macos` and copies it to
`/Applications`. Run it again after each rebuild. Without `--install` it only creates the app in
`.local`. `--build DIR` and `--output DIR` choose other folders.

* Settings, saves and the cached ROM stay in `~/Library/Application Support/beetle-adventure-racing-recomp`,
  the same folder the Terminal build uses, so replacing the app keeps them.
* The game's output goes to `~/Library/Logs/beetle-adventure-racing-recomp/game.log` instead of a
  Terminal window. That file is what to report if the app misbehaves.
* Inside the app, the launcher's fonts and stylesheets are in `Contents/Resources/assets` and the
  controller database in `Contents/Resources`, because recompui and SDL both look for their files in
  the bundle's Resources folder when they run from an app.
* The app is signed ad hoc for this Mac only. The first time, macOS may refuse to open it; then
  Control-click it in Applications, choose **Open**, and confirm.

The app contains game code recompiled from your ROM. Keep it for yourself; do not share or publish
it. `.gitignore` excludes `.local/` and `*.app/` so it cannot be committed by accident.

## Reporting problems

If the game crashes, it prints a backtrace. For more detail, run it in the debugger:

```bash
lldb -o run -- build-macos/beetle-adventure-racing-recomp
```

When it stops, type `bt`, press Return, and report the output. Type `quit` to exit.

Remove your user name and private paths from anything you share, and never attach the ROM, the ELF,
generated code or saves.
