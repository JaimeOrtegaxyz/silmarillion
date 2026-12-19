#!/bin/zsh
set -eu
cd "${0:A:h}"
app="build/Silmarillion.app/Contents"
mkdir -p "$app/MacOS" "$app/Resources" build/swift-cache
export MACOSX_DEPLOYMENT_TARGET=14.0
clang -O3 -Wall -Wextra -c Sources/Engine.c -o build/Engine.o
swiftc -j 4 -module-cache-path build/swift-cache -O -import-objc-header Sources/Engine.h Sources/*.swift build/Engine.o -o "$app/MacOS/Silmarillion"
cp Info.plist "$app/"
cp Materials/Reels.pcm Examples/{Copper,Jetty}.json "$app/Resources/"
if [[ -f Icon.icns ]]; then cp Icon.icns "$app/Resources/"; fi
codesign --force --sign - build/Silmarillion.app
