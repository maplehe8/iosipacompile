#!/usr/bin/env bash
# Stage one iOS runtime without modifying custom JREs or removing their notices.
set -euo pipefail

version=$1
source_dir=$2
cache=$3
output=$4
awt=$5
mkdir -p "$cache" "$output"
stage=$(mktemp -d "$output/.jre-$version.XXXXXX")
trap 'rm -rf "$stage"' EXIT
mkdir "$stage/runtime"

if [[ -f "$source_dir/release" ]]; then
    cp -R "$source_dir/." "$stage/runtime/"
else
    shopt -s nullglob
    archives=("$cache"/jre"$version"-*.tar.xz)
    if (( ${#archives[@]} == 1 )); then
        tar -xJf "${archives[0]}" -C "$stage/runtime"
    elif (( ${#archives[@]} > 1 )); then
        echo "Multiple cached archives match Java $version in $cache" >&2
        exit 1
    else
        archive="jre$version-ios-aarch64.zip"
        if [[ ! -f "$cache/$archive" ]]; then
            curl -fLSs --retry 3 "https://assets.angelauramc.dev/openjdk/ios-arm64/$archive" -o "$stage/download.zip"
            unzip -p "$stage/download.zip" "jre$version-*.tar.xz" | tar -xJf - -C "$stage/runtime"
            mv "$stage/download.zip" "$cache/$archive"
        else
            unzip -p "$cache/$archive" "jre$version-*.tar.xz" | tar -xJf - -C "$stage/runtime"
        fi
    fi
fi

runtime="$stage/runtime"
test -s "$runtime/release"
test -s "$runtime/lib/server/libjvm.dylib"
rm -rf "$runtime"/{bin,include,man} "$runtime"/lib/{ct.sym,jspawnhelper,libjsig.dylib,src.zip,tools.jar}
rm -f "$runtime/lib/libawt_xawt.dylib"
cp "$awt" "$runtime/lib/libawt_xawt.dylib"
rm -rf "$output/java-$version-openjdk"
mv "$runtime" "$output/java-$version-openjdk"
