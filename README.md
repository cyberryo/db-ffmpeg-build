# DockBuddy Converter — FFmpeg LGPL Build Scripts

This repository contains the build scripts used to compile the FFmpeg binaries bundled with [DockBuddy Converter](https://github.com/cyberryo).

These scripts are published to comply with the [LGPL 2.1](https://www.gnu.org/licenses/old-licenses/lgpl-2.1.html) license under which FFmpeg is distributed.

## License Summary

- FFmpeg is built under **LGPL 2.1** (not GPL).
- No GPL-licensed components are enabled (`--disable-gpl --disable-nonfree`).
- FFmpeg is invoked as a **separate external process** and is not linked as a library into DockBuddy Converter. This constitutes "aggregation" under LGPL 2.1 Section 2.

## What's Built

| Component | License | Purpose |
|---|---|---|
| FFmpeg | LGPL 2.1 | Video/audio encoding & probing |
| libvpx | BSD 3-Clause | VP8/VP9 codec |
| libopus | BSD 3-Clause | Opus audio codec |
| libaom | BSD 2-Clause | AV1 codec |

Hardware-accelerated encoding is provided by Apple's **VideoToolbox** and **AudioToolbox** frameworks (macOS system frameworks).

## Build Configuration

The FFmpeg `./configure` flags explicitly disable unnecessary and problematic dependencies:

```
--disable-gpl
--disable-nonfree
--enable-static
--disable-shared
--enable-videotoolbox
--enable-audiotoolbox
--enable-libvpx
--enable-libopus
--enable-libaom
--disable-xlib
--disable-libxcb
--disable-libxcb-shm
--disable-libxcb-xfixes
--disable-libxcb-shape
--disable-opengl
--disable-sdl2
```

## Output

The build script produces a **Universal Binary** (arm64 + x86_64) for macOS 13.0+, suitable for App Store distribution.

## Prerequisites

- macOS with Xcode Command Line Tools
- git, cmake, nasm, autoconf, automake, libtool
- pkg-config

Install prerequisites via Homebrew:

```bash
brew install cmake nasm autoconf automake libtool pkg-config
```

## Usage

```bash
git clone https://github.com/cyberryo/db-ffmpeg-build.git
cd db-ffmpeg-build
chmod +x build-ffmpeg.sh
./build-ffmpeg.sh
```

The resulting binaries will be placed in `BUILD_OUTPUT/universal/`.

## Verification

After building, the script automatically verifies:

1. **No GPL contamination** — checks `ffmpeg -version` for `enable-gpl`
2. **No X11/XCB dependencies** — checks `otool -L` for `libx11`, `libxcb`, etc.
3. **Correct architecture** — confirms arm64 and/or x86_64

## License

The build scripts in this repository are released under the [MIT License](LICENSE).

FFmpeg and its dependencies retain their respective licenses as noted above.
