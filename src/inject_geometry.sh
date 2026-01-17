#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: inject_geometry.sh <path/to/geo> [case_dir]

Defaults:
  case_dir = ./cfd
  GMSH_LC = 0.2 (cm units in the .geo)
  SCALE_CM = 1 (apply cm -> m scaling)

This will:
  1) Copy the .geo into the case directory
  2) Run gmsh_to_foam.sh with the same options (3D by default)
  3) Optionally scale the mesh from cm to m

Env passthrough:
  GMSH_DIM, GMSH_LC, EXPORT_CAPS, PATCH_CAPS, CHECK_MESH
EOF
}

if [[ $# -lt 1 || $# -gt 2 ]]; then
  usage
  exit 1
fi

geo_path="$1"
case_dir="${2:-cfd}"
mesh_cm="${GMSH_LC:-0.2}"
scale_cm="${SCALE_CM:-1}"
script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if [[ ! -f "$geo_path" ]]; then
  echo "Error: geo file not found: $geo_path" >&2
  exit 1
fi

if [[ ! -d "$case_dir/system" ]]; then
  echo "Error: case directory missing system/: $case_dir" >&2
  exit 1
fi

if [[ ! -x "$script_dir/gmsh_to_foam.sh" ]]; then
  echo "Error: gmsh_to_foam.sh not found or not executable at $script_dir/gmsh_to_foam.sh" >&2
  exit 1
fi

geo_copy="$case_dir/$(basename "$geo_path")"

cp -f "$geo_path" "$geo_copy"

GMSH_LC="$mesh_cm" "$script_dir/gmsh_to_foam.sh" "$geo_copy" "$case_dir"

if [[ "$scale_cm" == "1" ]]; then
  if ! command -v transformPoints >/dev/null 2>&1; then
    echo "Error: transformPoints not found in PATH." >&2
    exit 1
  fi
  transformPoints -case "$case_dir" "scale=(0.01 0.01 0.01)"
fi
