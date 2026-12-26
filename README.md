# ppc-warpos-toolchain

Reproducible Linux cross-compiler build & Debian packaging for **AmigaOS 3.x WarpOS PowerPC** (`ppc-warpos-gcc` 9.2.0 + `binutils` 2.46) — ideal for **Emu68 PowerPC JIT** (`powerpc.library`) and real WarpOS PowerPC hardware.

Compiles and links C and C++17 directly into **AmigaOS WarpOS Hunk executables** without `Elf2Exe2`, `elf2exe3`, `warpcollect`, or custom spec files.

## Quickstart (Debian / Ubuntu)

```bash
sudo apt install build-essential git bison flex texinfo xz-utils lhasa \
                 libgmp-dev libmpfr-dev libmpc-dev zlib1g-dev

git clone https://github.com/captain-amygdala/ppc-warpos-toolchain.git
cd ppc-warpos-toolchain
./build.sh
```

Build outputs in `out/`:
- `ppc-warpos-gcc_9.2.0-1_<arch>.deb` — GPLv3+/BSD toolchain + newlib + libstdc++ + SDL/zlib/png/jpeg/webp/freetype/FLAC/vorbis/mad/lua/MiniGL (installs to `/opt/ppc-warpos` + symlinks in `/usr/bin`)
- `ppc-warpos-sdk_1.0-1_all.deb` — AmigaOS/WarpOS/P96/CGX/AHI headers (`os-includeppc`)
- `hello_c` & `hello_cpp` — smoke-test AmigaOS WarpOS executables

### Install `.deb` packages

```bash
sudo dpkg -i out/ppc-warpos-gcc_*.deb out/ppc-warpos-sdk_*.deb
```

### Usage

```bash
ppc-warpos-gcc -O2 -o hello_c tests/hello_c.c
ppc-warpos-g++ -O2 -std=gnu++17 -o hello_cpp tests/hello_cpp.cc
```

> **Note:** For C++17, use `-std=gnu++17` (not `-std=c++17`), because strict `__STRICT_ANSI__` hides POSIX declarations like `fileno()` in newlib.

## Differences from upstream `ppc-warpos-gcc` 1.0

- Installs cleanly into `/opt/ppc-warpos` instead of `/gg`, with `%R` sysroot-relocatable specs (`patches/gcc/warpos-relocatable-prefix.patch`), so the toolchain works out of `/opt/ppc-warpos` or any relocated directory.
- Split into two `.deb` packages to keep the 100% open-source toolchain (`ppc-warpos-gcc`) cleanly separated from the AmigaOS/WarpOS NDK headers (`ppc-warpos-sdk`).

## Emu68 PowerPC JIT Compatibility

- Verified live on **PiStorm32-lite + Raspberry Pi CM5** running **Emu68 `v1.1-b.2` or newer** (C, C++17 `throw`/`catch` exceptions, SDL/MiniGL, `GPMark_WOS`, and `FFmpeg 6.1.2` H.264 1080p).
- Requires **Emu68 `v1.1-b.2+`** (includes the `powerpc.library` `PPC_DosLib` fix for `Newlib_WarpOS` binaries and the indexed-update load fix for GCC 9 C++ `.eh_frame` exception unwinding).

## Credits & Licenses

- **Dennis Boon** — `ppc-warpos-gcc` 1.0 ([Aminet](https://aminet.net/dev/gcc/ppc-warpos-gcc.readme)) & [Newlib_WarpOS](https://github.com/DvdBoon/Newlib_WarpOS)
- **Stefan "Bebbo" Franke** — Amiga hunk backend in [binutils-gdb](https://franke.ms/git/bebbo/binutils-gdb) (GPLv3+)
- **MorphOS Team** — `gcc-9-morphos.diff` from `sdk-source-20191111.tar.xz` (GPLv3+)
- **GNU GCC 9.2.0 & GNU binutils 2.46** (GPLv3+ with GCC Runtime Library Exception 3.1)
