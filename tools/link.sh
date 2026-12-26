#!/bin/sh
# The game only loads addons that are folders of Interface/AddOns. The repository is the Ebonkit
# folder and keeps the modules inside it (Modules/Ebonkit_*), so a working copy that sits in
# Interface/AddOns needs each module linked next to it. Run after a clone: sh Ebonkit/tools/link.sh
# (Wine shows a linked folder as a folder. On Windows, copy the folders instead.)
set -e
here=$(cd "$(dirname "$0")/.." && pwd)
addons=$(dirname "$here")
for dir in "$here"/Modules/Ebonkit_*; do
    name=$(basename "$dir")
    target="$addons/$name"
    if [ -e "$target" ] && [ ! -L "$target" ]; then
        echo "$name: a real folder is in the way, left alone" >&2
        continue
    fi
    ln -sfn "$(basename "$here")/Modules/$name" "$target"
    echo "$name -> $(basename "$here")/Modules/$name"
done
