#!/usr/bin/env bash
# Builds DefaultAudioDeviceSwitcher-x86_64.AppImage in this directory.
#
# The bundled native libraries are taken from the system this script runs on, so
# the AppImage only works on distros with the same or a newer glibc. The release
# is therefore built on Ubuntu 22.04 (see .github/workflows/flatpak-build.yml).
set -euo pipefail
cd "$(dirname "$0")"

APP_ID=com.github.irame.DefaultAudioDeviceSwitcher
OUTPUT=$PWD/DefaultAudioDeviceSwitcher-x86_64.AppImage
BUILD=$PWD/build-dir
APPDIR=$BUILD/AppDir
TOOLS=$BUILD/tools
LIBDIR=/usr/lib/x86_64-linux-gnu

rm -rf "$APPDIR" "$OUTPUT"
mkdir -p "$APPDIR/usr/bin" "$TOOLS"

# fetch <file name> <sha256> <url>
fetch() {
    if ! echo "$2  $TOOLS/$1" | sha256sum --check --status 2>/dev/null; then
        wget -nv -O "$TOOLS/$1" "$3"
        echo "$2  $TOOLS/$1" | sha256sum --check
    fi
    chmod +x "$TOOLS/$1"
}

fetch linuxdeploy c20cd71e3a4e3b80c3483cef793cda3f4e990aca14014d23c544ca3ce1270b4d \
    https://github.com/linuxdeploy/linuxdeploy/releases/download/1-alpha-20251107-1/linuxdeploy-x86_64.AppImage
fetch linuxdeploy-plugin-gtk.sh 2e5ca25dd35816e963f37f4e98479c928eea841dc75aed1314cb6cccee136207 \
    https://raw.githubusercontent.com/linuxdeploy/linuxdeploy-plugin-gtk/87d45fbe85bfcb31d885c4c66baba34b26443997/linuxdeploy-plugin-gtk.sh
fetch appimagetool ed4ce84f0d9caff66f50bcca6ff6f35aae54ce8135408b3fa33abfc3cb384eb0 \
    https://github.com/AppImage/appimagetool/releases/download/1.9.1/appimagetool-x86_64.AppImage
fetch runtime 2fca8b443c92510f1483a883f60061ad09b46b978b2631c807cd873a47ec260d \
    https://github.com/AppImage/type2-runtime/releases/download/20251108/runtime-x86_64

# Self-contained, so no .NET runtime is needed on the host. Invariant
# globalization because .NET would otherwise refuse to start without ICU.
dotnet publish ../DefaultAudioDeviceSwitcher.Linux/DefaultAudioDeviceSwitcher.Linux.csproj \
    -c Release -r linux-x64 --self-contained -p:InvariantGlobalization=true \
    -o "$APPDIR/usr/bin"

# Optional LTTng tracing support, depends on a library that is not bundled.
rm "$APPDIR/usr/bin/libcoreclrtraceptprovider.so"

# The Flatpak marker must not end up in the AppImage's desktop entry.
sed '/^X-Flatpak=/d' "../flatpak-assets/$APP_ID.desktop" > "$BUILD/$APP_ID.desktop"

# The tools are AppImages themselves, this lets them run without FUSE.
export APPIMAGE_EXTRACT_AND_RUN=1
# Stripping would break the .NET binaries.
export NO_STRIP=1
export DEPLOY_GTK_VERSION=3

# The libraries are loaded at runtime via P/Invoke, so linuxdeploy can't detect them.
"$TOOLS/linuxdeploy" --appdir "$APPDIR" \
    --executable "$APPDIR/usr/bin/DefaultAudioDeviceSwitcher.Linux" \
    --library "$LIBDIR/libgtk-3.so.0" \
    --library "$LIBDIR/libayatana-appindicator3.so.1" \
    --library "$LIBDIR/libnotify.so.4" \
    --desktop-file "$BUILD/$APP_ID.desktop" \
    --icon-file "../flatpak-assets/$APP_ID.png" \
    --plugin gtk

ARCH=x86_64 "$TOOLS/appimagetool" --runtime-file "$TOOLS/runtime" "$APPDIR" "$OUTPUT"
