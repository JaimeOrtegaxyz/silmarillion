#!/bin/zsh
set -eu
setopt extendedglob
cd "${0:A:h}/.."
mkdir -p build/swift-cache
clang -O3 -Wall -Wextra -c Sources/Engine.c -o build/walkthrough.o
swiftc -j 4 -module-cache-path build/swift-cache -O -import-objc-header Sources/Engine.h Sources/*.swift~Sources/main.swift Tests/Walkthrough/main.swift build/walkthrough.o -o build/capture
build/capture "$@"
if [[ "${1:-}" = --sounds ]]; then
    if [[ "${2:-}" = --audio-only ]]; then exit 0; fi
    if cmp -s build/Soundcheck/0000.png build/Soundcheck/0248.png; then echo "Missing visual changes"; exit 1; fi
    ffmpeg -loglevel error -y -framerate 24 -i build/Soundcheck/%04d.png -i build/Soundcheck/Performance.wav -t 38 -af volume=-1.8dB -c:v libx264 -pix_fmt yuv420p -crf 15 -c:a aac -b:a 256k -movflags +faststart build/Soundcheck.mp4
    exit 0
fi
if cmp -s build/Walkthrough/0000.png build/Walkthrough/0248.png; then echo "Missing visual changes"; exit 1; fi
ffmpeg -loglevel error -y -framerate 24 -i build/Walkthrough/%04d.png -i build/Walkthrough/Performance.wav -c:v libx264 -pix_fmt yuv420p -crf 16 -c:a aac -b:a 224k -movflags +faststart build/Walkthrough.mp4
