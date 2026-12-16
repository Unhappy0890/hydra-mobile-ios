/// READMEs of real recompilation projects, typed from memory (trimmed, not fetched): the shapes
/// Hydra's README card meets in the wild.
enum ReadmeFixtures {
    /// Zelda64Recomp: a sponsor `<div>` with blank lines inside, bold-in-heading, a nested table
    /// of contents, anchor links, entity-free prose.
    static let zelda64 = #"""
    # Zelda 64: Recompiled
    Zelda 64: Recompiled is a project that uses [N64: Recompiled](https://github.com/Mr-Wiseguy/N64Recomp) to **statically recompile** Majora's Mask (and soon Ocarina of Time) into a native port with many new features and enhancements. This project uses [RT64](https://github.com/rt64/rt64) as the rendering engine to provide some of these enhancements.

    ### [Check out the latest release here](https://github.com/Zelda64Recomp/Zelda64Recomp/releases/latest).

    ### **This repository and its releases do not contain game assets. The original game is required to build or run this project.**

    <div align="left" valign="middle">
    <a href="https://runblaze.dev">
     <picture>
       <source media="(prefers-color-scheme: dark)" srcset="https://www.runblaze.dev/logo_dark.png">
       <img align="right" height="40" src="https://www.runblaze.dev/logo_light.png">
     </picture>
    </a>

    Thank you [Blaze](https://runblaze.dev) for supporting this project by providing Linux ARM64 and Apple Silicon macOS Github Action Runners!

    </div>

    ## Table of Contents
    * [System Requirements](#system-requirements)
    * [Features](#features)
      * [Plug and Play](#plug-and-play)
      * [Fully Intact N64 Effects](#fully-intact-n64-effects)
    * [FAQ](#faq)

    ## System Requirements
    A GPU supporting Direct3D 12.0 (Shader Model 6) or Vulkan 1.2 is required to run this project. The oldest GPUs that should be supported for each vendor are:
    * GeForce GT 630
    * Radeon HD 7750 (the one from 2012, not to be confused with the RX 7000 series) and newer
    * Intel HD 510 (Skylake)

    A CPU supporting the AVX instruction set is also required (Intel Core 2000 series or AMD Bulldozer and newer).

    #### Plug and Play
    Simply provide your copy of the North American version of the game in the main menu and start playing!
    Other versions of the game may be supported in the future.

    ## Building
    Building is not required to play this project, as prebuilt binaries can be found in the [Releases](https://github.com/Zelda64Recomp/Zelda64Recomp/releases) section. Instructions are in the [BUILDING.md](BUILDING.md) file.
    """#

    /// sm64-port: numbered steps with inline code, a bullet list under "2." indented too little to
    /// nest (so "3." restarts the numbering), a code fence holding a box-drawn tree.
    static let sm64 = #"""
    # Super Mario 64 Port

    - This repo contains a full decompilation of Super Mario 64 (J), (U), (E), and (SH).
    - Naming and documentation of the source code and data structures are in progress.

    ## Building native executables

    ### Windows

    1. Install and update MSYS2, following all the directions listed on https://www.msys2.org/.
    2. From the start menu, launch MSYS2 MinGW and install required packages depending on your machine (do **NOT** launch "MSYS2 MSYS"):
      * 64-bit: Launch "MSYS2 MinGW 64-bit" and install: `pacman -S git make python3 mingw-w64-x86_64-gcc`
      * 32-bit (will also work on 64-bit machines): Launch "MSYS2 MinGW 32-bit" and install: `pacman -S git make python3 mingw-w64-i686-gcc`
      * Do **NOT** by mistake install the package called simply `gcc`.
    3. Open the MSYS2 MinGW terminal and clone the repo: `git clone https://github.com/sm64-port/sm64-port.git`.
    4. Place a *Super Mario 64* ROM called `baserom.<VERSION>.z64` into the repository's root directory.

    ## Project Structure

    ```
    sm64
    ├── actors: object behaviors, geo layout, and display lists
    ├── asm: handwritten assembly code, rom header
    │   └── non_matchings: asm for non-matching sections
    └── tools: build tools
    ```

    ## Contributing

    Pull requests are welcome. For major changes, please open an issue first to discuss what you would like to change.
    """#

    /// Ship of Harkinian: light/dark title images, a `<details>` block with markdown inside,
    /// a badge table, a bash fence, a trailing linked image in HTML.
    static let soh = #"""
    ![Ship of Harkinian](docs/shiptitle.darkmode.png#gh-dark-mode-only)
    ![Ship of Harkinian](docs/shiptitle.lightmode.png#gh-light-mode-only)

    ## Discord

    Official Discord: https://discord.com/invite/shipofharkinian

    If you're having any trouble after reading through this `README`, feel free ask for help in the Support text channels. Please keep in mind that we do not condone piracy.

    # Quick Start

    The Ship does not include any copyrighted assets.  You are required to provide a supported copy of the game.

    ### 1. Verify your ROM dump
    The supported ROMs are listed [here](docs/supportedHashes.json).

    ### 3. Launch the Game!
    #### Linux
    ```bash
    # imgui.ini, saves, and logs are all stored in ~/.local/share/soh
    chmod +x soh.appimage
    ./soh.appimage
    ```

    <details>
    <summary>Build instructions</summary>

    Read the [building guide](docs/BUILDING.md).

    </details>

    ## Nightly Builds
    | Platform | Status |
    |----------|--------|
    | Windows  | [![Windows](https://img.shields.io/badge/windows-passing-green)](https://github.com/HarbourMasters/Shipwright/actions) |
    | macOS    | Testing &amp; signing |

    <!-- badges below -->
    Built with love by the HarbourMasters.

    <a href="https://github.com/Kenix3/libultraship/"><img src="./docs/poweredbylus.darkmode.png" alt="Powered by libultraship" /></a>
    """#

    /// UnleashedRecomp: a centred logo, a GitHub alert quote, nested requirement lists, `1)`
    /// steps, a lone `<img>` straight after a heading, and an HTML block that interrupts a
    /// paragraph.
    static let unleashed = #"""
    <p align="center">
        <img src="https://raw.githubusercontent.com/hedge-dev/UnleashedRecompResources/main/images/logo/Logo.png" width="512"/>
    </p>

    ---

    > [!CAUTION]
    > This recompilation is still under active development and is NOT meant for public use.

    **This project does not include any game assets. You must provide the files from your own legally acquired copy of the game to install or build Unleashed Recompiled.**

    ## Minimum System Requirements

    - CPU with support for the AVX instruction set:
      - Intel: Sandy Bridge (Intel Core 2nd Generation)
      - AMD: Bulldozer (AMD FX series)
    - Game & Platform Version:
      - Sonic Unleashed for Xbox 360
        - US or EU version

    ## How to Install

    1) You must have the following prerequisites:
       - Xbox 360 game files
    2) Download the [latest release](https://github.com/hedge-dev/UnleashedRecomp/releases/latest) of Unleashed Recompiled.

    #### High Resolutions
    <img src="https://raw.githubusercontent.com/hedge-dev/UnleashedRecompResources/main/images/README/HighResolutionSupport.jpg"/>

    Supports any resolution your hardware can handle.
    <div align="center">
    <h3>Gallery</h3>
    </div>

    Thanks to everyone who tested it.
    """#
}
