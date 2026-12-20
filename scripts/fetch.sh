#!/usr/bin/env bash
set -euo pipefail
mkdir -p .deps
revision=25b1d9b6dc2d69f1d9805ce8d6708e592ea6fb4e
archive=.deps/librapidarchive.tar.gz
curl -fsSL --retry 2 "https://codeload.github.com/mxmlnkn/librapidarchive/tar.gz/$revision" -o "$archive"
echo "9c61665481929a65773f0ef178b6551adec91c1c031dbf1c7ccd4cf6c2f2515a  $archive" | shasum -a 256 -c -
tar xzf "$archive" -C .deps
