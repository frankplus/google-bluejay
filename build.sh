#!/bin/bash
# Build the bluejay (Pixel 6a) Halium 16 adaptation.
# usage: ./build.sh [build-tools args...]   e.g. ./build.sh -k   (kernel + boot.img only)
set -xe
BUILD_TOOLS_REPO="${BUILD_TOOLS_REPO:-https://gitlab.com/ubports/porting/community-ports/halium-generic-adaptation-build-tools.git}"
BUILD_TOOLS_BRANCH="${BUILD_TOOLS_BRANCH:-personal/notkit/build-kleaf-modules}"
[ -d build ] || git clone -b "$BUILD_TOOLS_BRANCH" "$BUILD_TOOLS_REPO" build
./build/build.sh "$@"
