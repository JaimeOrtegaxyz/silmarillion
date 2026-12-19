#!/bin/zsh
set -eu
cd "${0:A:h}/.."
mkdir -p build/swift-cache
clang -O3 -Wall -Wextra -c Sources/Engine.c -o build/dsp.o
swiftc -module-cache-path build/swift-cache -O -import-objc-header Sources/Engine.h Sources/{Score,Design,Bank,Phrases,Pieces,Sound,Machine,Studies,Clip,Gestures,Files,Performance,Pattern,Bounce}.swift Tests/Render/main.swift build/dsp.o -o build/render
build/render --all
