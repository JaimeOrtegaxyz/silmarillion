#!/bin/zsh
set -euo pipefail
setopt extendedglob
cd "${0:A:h}/.."
sourceFile=Tests/Walkthrough/main.swift
if [[ "${1:-}" = --inlet ]]; then
    sourceFile=Tests/Inlet/main.swift
    mkdir -p build/Inlet
fi
mkdir -p build/swift-cache
clang -O3 -Wall -Wextra -c Sources/Engine.c -o build/walkthrough.o
swiftc -j 4 -module-cache-path build/swift-cache -O -import-objc-header Sources/Engine.h Sources/*.swift~Sources/main.swift "$sourceFile" build/walkthrough.o -o build/capture
if [[ "${1:-}" = --inlet ]]; then
    if [[ "${2:-}" = --audio-only ]]; then exec build/capture; fi
    build/capture --frames | ffmpeg -loglevel error -y \
        -f rawvideo -pixel_format rgba -video_size 2360x1448 -framerate 60 -i pipe:0 \
        -vf 'scale=out_color_matrix=bt709:out_range=tv,format=yuv420p' \
        -c:v libx264 -preset fast -crf 15 -x264-params 'colorprim=bt709:transfer=iec61966-2-1:colormatrix=bt709' \
        -an build/Inlet/Frames.mp4
    ffmpeg -loglevel error -y -i build/Inlet/Frames.mp4 -i build/Inlet/Performance.wav \
        -c:v copy -af volume=-0.65dB -c:a aac -b:a 384k -movflags +faststart build/Inlet.mp4
    exit 0
fi
build/capture "$@"
if [[ "${1:-}" = --sounds ]]; then
    if [[ "${2:-}" = --audio-only ]]; then exit 0; fi
    if cmp -s build/Soundcheck/0000.png build/Soundcheck/0248.png; then echo "Missing visual changes"; exit 1; fi
    ffmpeg -loglevel error -y -framerate 24 -i build/Soundcheck/%04d.png -i build/Soundcheck/Performance.wav -t 38 -af volume=-1.8dB -c:v libx264 -pix_fmt yuv420p -crf 15 -c:a aac -b:a 256k -movflags +faststart build/Soundcheck.mp4
    exit 0
fi
if cmp -s build/Walkthrough/0000.png build/Walkthrough/0248.png; then echo "Missing visual changes"; exit 1; fi
ffmpeg -loglevel error -y -framerate 24 -i build/Walkthrough/%04d.png -i build/Walkthrough/Performance.wav -c:v libx264 -pix_fmt yuv420p -crf 16 -c:a aac -b:a 224k -movflags +faststart build/Walkthrough.mp4
