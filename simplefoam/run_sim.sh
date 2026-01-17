#!/usr/bin/env bash
set -euo pipefail

case_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

find_repo_root() {
  local dir="$1"
  while [[ "$dir" != "/" ]]; do
    if [[ -x "$dir/src/inject_geometry_to_foam.sh" ]]; then
      echo "$dir"
      return 0
    fi
    dir="$(cd "$dir/.." && pwd)"
  done
  return 1
}

repo_root="$(find_repo_root "$case_dir")"
if [[ -z "$repo_root" ]]; then
  echo "Error: could not locate repo root from $case_dir" >&2
  exit 1
fi

inject_script="$repo_root/src/inject_geometry_to_foam.sh"

GEO_PATH="${GEO_PATH:-$repo_root/arteries/seed_artery.geo}"
GMSH_LC="${GMSH_LC:-0.2}"
SCALE_CM="${SCALE_CM:-1}"
CHECK_MESH="${CHECK_MESH:-0}"
BLOCKMESH_PADDING="${BLOCKMESH_PADDING:-2}"
BLOCKMESH_CELL_SIZE="${BLOCKMESH_CELL_SIZE:-0.5}"
LOCATION_IN_MESH="${LOCATION_IN_MESH:-0.001 0.0 0.0}"

usage() {
  cat <<EOF
Usage: run_sim.sh [path/to/geo]

Defaults (overridable by env vars):
  GEO_PATH=$GEO_PATH
  GMSH_LC=$GMSH_LC
  SCALE_CM=$SCALE_CM
  CHECK_MESH=$CHECK_MESH
  BLOCKMESH_PADDING=$BLOCKMESH_PADDING
  BLOCKMESH_CELL_SIZE=$BLOCKMESH_CELL_SIZE
  LOCATION_IN_MESH=$LOCATION_IN_MESH

Runs:
  1) inject_geometry_to_foam.sh to export surfaces + snappyHexMesh + scale
  2) simpleFoam
EOF
}

if [[ $# -gt 1 ]]; then
  usage
  exit 1
fi

if [[ $# -eq 1 ]]; then
  GEO_PATH="$1"
fi

if [[ ! -f "$GEO_PATH" ]]; then
  echo "Error: geo file not found: $GEO_PATH" >&2
  exit 1
fi

if [[ ! -x "$inject_script" ]]; then
  echo "Error: inject_geometry_to_foam.sh not found or not executable at $inject_script" >&2
  exit 1
fi

for bin in gmsh blockMesh snappyHexMesh simpleFoam; do
  if ! command -v "$bin" >/dev/null 2>&1; then
    echo "Error: $bin not found in PATH." >&2
    exit 1
  fi
done

if [[ "$SCALE_CM" == "1" ]]; then
  if ! command -v transformPoints >/dev/null 2>&1; then
    echo "Error: transformPoints not found in PATH." >&2
    exit 1
  fi
fi

GMSH_LC="$GMSH_LC" \
SCALE_CM="$SCALE_CM" \
CHECK_MESH="$CHECK_MESH" \
BLOCKMESH_PADDING="$BLOCKMESH_PADDING" \
BLOCKMESH_CELL_SIZE="$BLOCKMESH_CELL_SIZE" \
LOCATION_IN_MESH="$LOCATION_IN_MESH" \
"$inject_script" "$GEO_PATH" "$case_dir"

simpleFoam -case "$case_dir"
