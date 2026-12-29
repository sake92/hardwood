#!/bin/bash
# Files the Maven build makes with plugins: core's build-info.properties, and protoc for the CLI tests.
set -euo pipefail
cd "$(dirname "$0")/.."
out=.deder-generated
props=$out/core-resources/dev/hardwood/build-info.properties
mkdir -p "$(dirname "$props")"
dirty=false; [ -z "$(git status --porcelain)" ] || dirty=true
printf 'project.version=1.2.0-SNAPSHOT\nproject.revision=%s\nproject.revision.dirty=%s\n' \
  "$(git rev-parse HEAD | cut -c1-7)" "$dirty" > "$props.tmp"
mv "$props.tmp" "$props"

# deder-japicmp is not released yet: `deder exec -t publishLocal -m deder-japicmp` in the deder-plugins repository
japicmp=ba/sake/deder-japicmp_3
[ -d ~/.m2/repository/$japicmp ] || { echo "Publish deder-japicmp locally first, see DEDER.md" >&2; exit 1; }
rm -rf $out/plugins; mkdir -p $out/plugins/ba/sake
cp -R ~/.m2/repository/$japicmp $out/plugins/ba/sake/

if [ ! -x $out/protoc ]; then
  case "$(uname -s)-$(uname -m)" in
    Darwin-arm64) c=osx-aarch_64 ;;
    Darwin-*) c=osx-x86_64 ;;
    Linux-aarch64) c=linux-aarch_64 ;;
    *) c=linux-x86_64 ;;
  esac
  curl -fsSL -o $out/protoc.tmp "https://repo1.maven.org/maven2/com/google/protobuf/protoc/4.36.1/protoc-4.36.1-$c.exe"
  chmod +x $out/protoc.tmp; mv $out/protoc.tmp $out/protoc
fi

# `prepare.sh native`: the codecs' native libraries, for the native CLI
if [ "${1:-}" = native ]; then
  central=https://repo1.maven.org/maven2
  case "$(uname -s)-$(uname -m)" in
    Darwin-arm64) os=macos arch=aarch64 zstd=darwin/aarch64 snappy=Mac/aarch64 lz4=darwin/aarch64 brotli=osx-aarch64 ;;
    Darwin-*) os=macos arch=x86_64 zstd=darwin/x86_64 snappy=Mac/x86_64 lz4=darwin/x86_64 brotli=osx-x86_64 ;;
    Linux-aarch64) os=linux arch=aarch64 zstd=linux/aarch64 snappy=Linux/aarch64 lz4=linux/aarch64 brotli=linux-aarch64 ;;
    *) os=linux arch=x86_64 zstd=linux/amd64 snappy=Linux/x86_64 lz4=linux/amd64 brotli=linux-x86_64 ;;
  esac
  tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
  get() { curl -fsSL -o "$tmp/$1.jar" "$central/$2"; mkdir "$tmp/$1"; unzip -q "$tmp/$1.jar" -d "$tmp/$1"; }
  get zstd com/github/luben/zstd-jni/1.6.0-2/zstd-jni-1.6.0-2.jar
  get snappy org/xerial/snappy/snappy-java/1.1.10.12/snappy-java-1.1.10.12.jar
  get lz4 at/yawk/lz4/lz4-java/1.15.0/lz4-java-1.15.0.jar
  get brotli com/aayushatharva/brotli4j/native-$brotli/1.24.0/native-$brotli-1.24.0.jar
  libs=$tmp/res/native/$os-$arch; mkdir -p "$libs"
  copy() { # copy <directory> <file name without lib and extension> <new name>
    local f; f=$(find "$1" -maxdepth 1 -type f \( -name "lib$2*.so" -o -name "lib$2*.dylib" \) | head -1)
    [ -n "$f" ] || { echo "no $2 library in $1" >&2; exit 1; }
    cp "$f" "$libs/lib$3.${f##*.}"
  }
  copy "$tmp/zstd/$zstd" zstd-jni zstd-jni
  copy "$tmp/snappy/org/xerial/snappy/native/$snappy" snappyjava snappyjava
  copy "$tmp/lz4/net/jpountz/util/$lz4" lz4-java lz4-java
  copy "$tmp/brotli/lib/$brotli" brotli brotli
  cp -R "$tmp/zstd/com" "$tmp/res/com"
  rm -rf $out/native-resources; mv "$tmp/res" $out/native-resources
fi
