#!/usr/bin/env bash
set -euo pipefail

# Build GNU binutils 2.46 + GCC 9.2.0 for AmigaOS WarpOS (ppc-warpos)
# and package as Debian .deb files (ppc-warpos-gcc + ppc-warpos-sdk).

ROOT="$(cd "$(dirname "$0")" && pwd)"
WORK="${WORK:-$ROOT/work}"
OUT="${OUT:-$ROOT/out}"
PREFIX="${PREFIX:-/opt/ppc-warpos}"
JOBS="${JOBS:-$(nproc)}"
ARCH="$(dpkg --print-architecture 2>/dev/null || uname -m)"
PKG_VER="9.2.0-1"
SDK_VER="1.0-1"

AMINET_LHA_URL="https://aminet.net/dev/gcc/ppc-warpos-gcc.lha"
MORPHOS_SDK_SRC_URL="https://www.morphos-team.net/files/src/sdk/sdk-source-20191111.tar.xz"
BEBBO_BINUTILS_URL="https://franke.ms/git/bebbo/binutils-gdb.git"
BEBBO_BINUTILS_COMMIT="a50544a9"

STAGE="$WORK/stage"
STAGE_PREFIX="$STAGE$PREFIX"

mkdir -p "$WORK" "$OUT"

download() {
  local url="$1" dst="$2"
  if [[ -f "$dst" ]]; then
    echo "==> Using cached $(basename "$dst")"
    return
  fi
  echo "==> Downloading $url"
  if command -v curl >/dev/null 2>&1; then
    curl -fL --progress-bar "$url" -o "$dst.tmp"
  elif command -v wget >/dev/null 2>&1; then
    wget -O "$dst.tmp" "$url"
  else
    python3 -c "import urllib.request; urllib.request.urlretrieve('$url', '$dst.tmp')"
  fi
  mv "$dst.tmp" "$dst"
}

check_deps() {
  local missing=()
  for cmd in gcc g++ make git bison flex makeinfo xz tar patch dpkg-deb; do
    command -v "$cmd" >/dev/null 2>&1 || missing+=("$cmd")
  done
  if ! command -v lha >/dev/null 2>&1 && [[ ! -x /opt/amiga16/bin/lha ]]; then
    missing+=("lha (lhasa)")
  fi
  if [[ ${#missing[@]} -gt 0 ]]; then
    echo "ERROR: Missing build tools: ${missing[*]}"
    echo "Install on Debian/Ubuntu:"
    echo "  sudo apt install build-essential git bison flex texinfo xz-utils lhasa libgmp-dev libmpfr-dev libmpc-dev zlib1g-dev"
    exit 1
  fi
}

check_deps
LHA_BIN="$(command -v lha 2>/dev/null || echo /opt/amiga16/bin/lha)"

# 1. Fetch upstream archives
download "$AMINET_LHA_URL" "$WORK/ppc-warpos-gcc.lha"
download "$MORPHOS_SDK_SRC_URL" "$WORK/sdk-source-20191111.tar.xz"

# 2. Extract target sysroot from ppc-warpos-gcc.lha
if [[ ! -d "$WORK/extracted/gg/ppc-warpos" ]]; then
  echo "==> Extracting WarpOS sysroot from ppc-warpos-gcc.lha"
  rm -rf "$WORK/extracted"
  mkdir -p "$WORK/extracted"
  (cd "$WORK/extracted" && "$LHA_BIN" x "$WORK/ppc-warpos-gcc.lha" >/dev/null && tar xf ppc-warpos-gcc.tar)
fi

# 3. Clone and patch Bebbo's binutils-gdb at commit a50544a9
if [[ ! -d "$WORK/binutils-gdb/.git" ]]; then
  echo "==> Cloning Bebbo binutils-gdb ($BEBBO_BINUTILS_COMMIT)"
  git clone "$BEBBO_BINUTILS_URL" "$WORK/binutils-gdb"
  (
    cd "$WORK/binutils-gdb"
    git checkout "$BEBBO_BINUTILS_COMMIT"
    git config user.name "ppc-warpos-builder"
    git config user.email "builder@localhost"
    git am "$ROOT"/patches/binutils/*.patch
  )
fi

# 4. Build and install binutils 2.46 (binutils + gas + ld)
echo "==> Building binutils 2.46 ($JOBS jobs)"
mkdir -p "$WORK/build-binutils" "$STAGE_PREFIX/bin" "$STAGE_PREFIX/ppc-warpos/bin"
(
  cd "$WORK/build-binutils"
  if [[ ! -f Makefile ]]; then
    "$WORK/binutils-gdb/configure" \
      --target=powerpc-amigaos \
      --prefix="$PREFIX" \
      --disable-werror --disable-nls --enable-plugins \
      --disable-gdb --disable-sim --disable-libdecnumber --disable-readline
  fi
  make -j"$JOBS" all-binutils all-gas all-ld
  make -C binutils DESTDIR="$STAGE" install-binPROGRAMS install-exec-local "program_transform_name=s,^,ppc-warpos-,"
  install -m 755 gas/as-new "$STAGE_PREFIX/bin/ppc-warpos-as"
  make -C ld DESTDIR="$STAGE" install-binPROGRAMS "transform=s/^ld-new/ld/;s,^,ppc-warpos-,"
)

rm -rf "$STAGE_PREFIX/powerpc-amigaos"
for f in "$STAGE_PREFIX"/bin/ppc-warpos-*; do
  base="$(basename "$f")"
  bare="${base#ppc-warpos-}"
  ln -sf "../../bin/$base" "$STAGE_PREFIX/ppc-warpos/bin/$bare"
done

# Copy target sysroot (newlib, libstdc++, libgccwos, SDL, headers)
cp -a "$WORK/extracted/gg/ppc-warpos/"* "$STAGE_PREFIX/ppc-warpos/"

# 5. Extract and patch GCC 9.2.0
if [[ ! -d "$WORK/gcc-9.2.0" ]]; then
  echo "==> Extracting gcc-9.2.0.tar.xz from sdk-source-20191111.tar.xz"
  tar -C "$WORK" --wildcards -xf "$WORK/sdk-source-20191111.tar.xz" '*gcc9/gcc-9.2.0.tar.xz'
  tar -C "$WORK" -xf "$WORK/sdk-source/gcc9/gcc-9.2.0.tar.xz"
  echo "==> Patching GCC 9.2.0"
  (
    cd "$WORK/gcc-9.2.0"
    patch -p1    < "$ROOT/patches/gcc/gcc-9-morphos.diff"
    patch -p1 -E < "$ROOT/patches/gcc/warpos-gthr.patch"
    patch -p1 -E < "$ROOT/patches/gcc/warpos-target.patch"
    patch -p1    < "$ROOT/patches/gcc/warpos-relocatable-prefix.patch"
  )
fi

# 6. Build and install GCC 9.2.0 (C, C++, LTO)
echo "==> Building GCC 9.2.0 ($JOBS jobs)"
export PATH="$STAGE_PREFIX/bin:$PATH"
mkdir -p "$WORK/build-gcc"
(
  cd "$WORK/build-gcc"
  if [[ ! -f Makefile ]]; then
    "$WORK/gcc-9.2.0/configure" \
      --target=ppc-warpos \
      --prefix="$PREFIX" \
      --with-sysroot="$PREFIX" \
      --libexecdir="$PREFIX/lib" \
      --oldincludedir="$PREFIX/include" \
      --program-prefix=ppc-warpos- \
      --enable-languages=c,c++,lto \
      --enable-threads=warpos \
      --disable-multilib \
      --disable-shared \
      --disable-bootstrap \
      --with-plugin-ld=no \
      --enable-version-specific-runtime-libs \
      --with-pkgversion=GCC/WarpOS
  fi
  make -j"$JOBS" all-gcc
  make DESTDIR="$STAGE" install-gcc
)

# Strip host binaries only (never touch target PPC objects/archives)
echo "==> Stripping host binaries"
find "$STAGE_PREFIX/bin" "$STAGE_PREFIX/lib/gcc-lib" "$STAGE_PREFIX/lib/gcc" -type f -executable 2>/dev/null | while read -r f; do
  if file "$f" | grep -q 'ELF 64-bit'; then
    strip --strip-unneeded "$f" 2>/dev/null || strip "$f" 2>/dev/null || true
  fi
done

# 7. Smoke tests (C and C++17 with exceptions)
echo "==> Running C and C++17 smoke tests"
"$STAGE_PREFIX/bin/ppc-warpos-gcc" -O2 -o "$OUT/hello_c" "$ROOT/tests/hello_c.c"
"$STAGE_PREFIX/bin/ppc-warpos-g++" -O2 -std=gnu++17 -o "$OUT/hello_cpp" "$ROOT/tests/hello_cpp.cc"
file "$OUT/hello_c" "$OUT/hello_cpp"

# 8. Build Debian .deb packages
echo "==> Building Debian packages"
PKG1="$WORK/deb/ppc-warpos-gcc_${PKG_VER}_${ARCH}"
PKG2="$WORK/deb/ppc-warpos-sdk_${SDK_VER}_all"
rm -rf "$WORK/deb"
mkdir -p "$PKG1/DEBIAN" "$PKG1$PREFIX" "$PKG1/usr/bin" "$PKG1/etc/profile.d"
cp -a "$STAGE_PREFIX/"* "$PKG1$PREFIX/"
rm -rf "$PKG1$PREFIX/ppc-warpos/os-includeppc"

for f in "$PKG1$PREFIX/bin"/ppc-warpos-*; do
  base="$(basename "$f")"
  ln -sf "$PREFIX/bin/$base" "$PKG1/usr/bin/$base"
done
printf 'export PATH="%s/bin:$PATH"\n' "$PREFIX" > "$PKG1/etc/profile.d/ppc-warpos.sh"
chmod 644 "$PKG1/etc/profile.d/ppc-warpos.sh"

SIZE1="$(du -sk "$PKG1$PREFIX" | cut -f1)"
cat > "$PKG1/DEBIAN/control" << EOF
Package: ppc-warpos-gcc
Version: ${PKG_VER}
Section: devel
Priority: optional
Architecture: ${ARCH}
Installed-Size: ${SIZE1}
Depends: libc6, libgmp10, libmpfr6, libmpc3, zlib1g
Recommends: ppc-warpos-sdk
Maintainer: Claude Schwarz <claude.schwarz@gmail.com>
Description: Cross-compiler toolchain for AmigaOS WarpOS (PowerPC)
 GNU GCC 9.2.0 (C, C++, LTO) and GNU binutils 2.46 patched for the
 ppc-warpos target. Compiles and links AmigaOS WarpOS hunk executables
 directly without Elf2Exe2/warpcollect. Includes newlib 3.2.0, libstdc++,
 libgccwos, pthreads, SDL 1.2, zlib, png, jpeg, webp, freetype, FLAC,
 vorbis, mad, mikmod, lua, and MiniGL.
 .
 Based on Dennis Boon's ppc-warpos-gcc 1.0, Bebbo's amiga binutils-gdb,
 and MorphOS GCC 9 patches (GPLv3+ / BSD / MIT / LGPL).
EOF

mkdir -p "$PKG2/DEBIAN" "$PKG2$PREFIX/ppc-warpos"
cp -a "$STAGE_PREFIX/ppc-warpos/os-includeppc" "$PKG2$PREFIX/ppc-warpos/"
SIZE2="$(du -sk "$PKG2$PREFIX" | cut -f1)"
cat > "$PKG2/DEBIAN/control" << EOF
Package: ppc-warpos-sdk
Version: ${SDK_VER}
Section: non-free/devel
Priority: optional
Architecture: all
Installed-Size: ${SIZE2}
Depends: ppc-warpos-gcc
Maintainer: Claude Schwarz <claude.schwarz@gmail.com>
Description: AmigaOS 3.x / WarpOS PowerPC SDK headers for ppc-warpos-gcc
 Provides ${PREFIX}/ppc-warpos/os-includeppc containing the
 AmigaOS, WarpOS (powerpc.library), Picasso96, CyberGraphX, AHI, and
 related system headers from Aminet dev/gcc/ppc-warpos-gcc.lha.
EOF

dpkg-deb --root-owner-group --build "$PKG1" "$OUT/ppc-warpos-gcc_${PKG_VER}_${ARCH}.deb"
dpkg-deb --root-owner-group --build "$PKG2" "$OUT/ppc-warpos-sdk_${SDK_VER}_all.deb"

echo ""
echo "=== DONE ==="
ls -lh "$OUT"/*.deb "$OUT/hello_c" "$OUT/hello_cpp"
