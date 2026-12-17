#!/bin/bash
# Folder icons in the Obsidian Bloom accent (spec: "folder icons in accent purple, a tint of the icon theme's places").
# Same mechanism as papirus-folders: Papirus ships every folder in several colours (folder-<colour>-*.svg) and the
# plain names (folder.svg, folder-documents.svg, user-home.svg, …) are symlinks to the blue set. We add an
# "obsidian" colour made from the violet set, recoloured to the accent, and point the plain names at it.
# Runs at image build time on /usr/share/icons (or a test copy: $1).
set -euo pipefail
ICONS=${1:-/usr/share/icons}
FRONT=a020f0   # accent (#A020F0): the folder's front
BACK=6a14a3    # darker accent: the back flap and the glyph
declare -A seen
made=0 relinked=0
for theme in Papirus Papirus-Dark Papirus-Light; do
    for places in "$ICONS/$theme"/*/places; do
        [ -d "$places" ] || continue
        real=$(readlink -f "$places")
        [ -n "${seen[$real]:-}" ] && continue   # Papirus-Dark/48x48 etc. are links to Papirus' own folders
        seen[$real]=1
        # 1. the obsidian colour set, from the violet one
        for f in "$real"/folder-violet*.svg "$real"/user-violet*.svg; do
            [ -f "$f" ] && [ ! -L "$f" ] || continue
            out="${f/-violet/-obsidian}"
            sed -e "s/#7e57c2/#$FRONT/gI" -e "s/#5d399b/#$BACK/gI" "$f" > "$out"
            made=$((made + 1))
        done
        # violet entries that are themselves links (aliases) get matching obsidian links
        for l in "$real"/folder-violet*.svg "$real"/user-violet*.svg; do
            [ -L "$l" ] || continue
            t=$(readlink "$l"); ln -sfn "${t/-violet/-obsidian}" "${l/-violet/-obsidian}"
        done
        # 2. the plain names: blue -> obsidian, only where the obsidian twin exists
        while IFS= read -r -d '' l; do
            t=$(readlink "$l"); nt="${t/-blue/-obsidian}"
            [ -e "$real/$nt" ] || continue
            ln -sfn "$nt" "$l"; relinked=$((relinked + 1))
        done < <(find "$real" -maxdepth 1 -type l -lname '*-blue*' -print0)
    done
done
echo "obsidian folders: $made icons made, $relinked default names relinked"
(( made > 0 && relinked > 0 ))
