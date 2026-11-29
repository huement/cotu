#!/usr/bin/env bash

# Check if a folder argument was provided
if [ -z "$1" ]; then
  echo "Usage: $0 <path_to_folder>"
  exit 1
fi

TARGET_DIR="$1"

# Verify the directory exists
if [ ! -d "$TARGET_DIR" ]; then
  echo "Error: Directory '$TARGET_DIR' does not exist."
  exit 1
fi

# Enable nullglob and nocaseglob so *.fbx matches .fbx and .FBX,
# and safely handles folders with zero matching files
shopt -s nullglob nocaseglob

files=("$TARGET_DIR"/*.fbx)

if [ ${#files[@]} -eq 0 ]; then
  echo "No .fbx files found in '$TARGET_DIR'."
  exit 0
fi

for f in "${files[@]}"; do
  # Strip the extension and append .glb
  base="${f%.*}"
  out="${base}.glb"

  echo "Converting: $(basename "$f") -> $(basename "$out")"
  assimp export "$f" "$out" -f glb2
done

echo "Done! Processed ${#files[@]} file(s)."