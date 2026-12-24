#!/usr/bin/env bash
set -Eeuo pipefail

: "${GODOT_VERSION:?GODOT_VERSION is required}"
: "${GODOT_RELEASE:?GODOT_RELEASE is required}"
: "${GITHUB_PATH:?GITHUB_PATH is required}"

install_dir="$HOME/.local/share/wordtrail-godot"
template_dir="$HOME/.local/share/godot/export_templates/$GODOT_VERSION.$GODOT_RELEASE"
editor="Godot_v${GODOT_VERSION}-${GODOT_RELEASE}_linux.x86_64"
templates="Godot_v${GODOT_VERSION}-${GODOT_RELEASE}_export_templates.tpz"

if [[ ! -x "$install_dir/godot" || ! -s "$install_dir/android_release.apk" ]]; then
    temp_dir="$(mktemp -d)"
    trap 'rm -rf -- "$temp_dir"' EXIT
    release_url="https://github.com/godotengine/godot-builds/releases/download/$GODOT_VERSION-$GODOT_RELEASE"
    for asset in "$editor.zip" "$templates" SHA512-SUMS.txt; do
        curl --fail --location --retry 3 --output "$temp_dir/$asset" "$release_url/$asset"
    done
    (
        cd "$temp_dir"
        # Check only the two downloaded assets, using the official release checksums.
        grep -E " ($editor\.zip|$templates)$" SHA512-SUMS.txt > selected-checksums.txt
        test "$(wc -l < selected-checksums.txt)" -eq 2
        sha512sum --check selected-checksums.txt
    )
    mkdir -p "$install_dir"
    unzip -p "$temp_dir/$editor.zip" "$editor" > "$install_dir/godot"
    chmod +x "$install_dir/godot"
    # The project uses prebuilt APK export, without Gradle or native compilation.
    unzip -p "$temp_dir/$templates" templates/android_release.apk > "$install_dir/android_release.apk"
    test -s "$install_dir/android_release.apk"
fi

mkdir -p "$template_dir"
cp "$install_dir/android_release.apk" "$template_dir/android_release.apk"
printf '%s\n' "$install_dir" >> "$GITHUB_PATH"
"$install_dir/godot" --version
