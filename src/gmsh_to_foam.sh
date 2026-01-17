#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: gmsh_to_foam.sh <path/to/geo> [case_dir] [mesh_name]

Examples:
  ./gmsh_to_foam.sh tube_spline.geo
  ./gmsh_to_foam.sh tube_spline.geo .
  ./gmsh_to_foam.sh tube_spline.geo /path/to/case tube.msh

Notes:
  - Runs gmsh with MSH2 output for gmshToFoam compatibility.
  - Defaults to ./foam_case if no case_dir is provided.
  - Defaults to 3D meshing; set GMSH_DIM=2 for surface meshes.
  - Set GMSH_LC to pass -setnumber lc (mesh size in the .geo units).
  - Set EXPORT_CAPS=1 to write per-patch STLs and merge them for repatching.
  - Set PATCH_CAPS=1 to run surfaceToPatch after import (requires EXPORT_CAPS=1).
  - Set CHECK_MESH=1 to run checkMesh after import.
EOF
}

if [[ $# -lt 1 || $# -gt 3 ]]; then
  usage
  exit 1
fi

geo_path="$1"
case_dir="${2:-foam_case}"
mesh_name="${3:-$(basename "${geo_path%.*}").msh}"
case_abs="$(readlink -f "$case_dir")"
script_dir="$(dirname "$(readlink -f "$0")")"

if [[ ! -f "$geo_path" ]]; then
  echo "Error: geo file not found: $geo_path" >&2
  exit 1
fi

if [[ ! -d "$case_dir" ]]; then
  echo "Error: case directory not found: $case_dir" >&2
  exit 1
fi

if ! command -v gmsh >/dev/null 2>&1; then
  echo "Error: gmsh not found in PATH." >&2
  exit 1
fi

if ! command -v gmshToFoam >/dev/null 2>&1; then
  echo "Error: gmshToFoam not found in PATH (OpenFOAM not sourced?)." >&2
  exit 1
fi

mesh_path="$case_abs/$mesh_name"
caps_stl=""

if [[ "${EXPORT_CAPS:-0}" == "1" ]]; then
  caps_dir="$case_abs/constant/triSurface"
  mkdir -p "$caps_dir"
  caps_stl="$caps_dir/cap_patches.stl"
  geo_abs="$(readlink -f "$geo_path")"
  geo_dir="$(dirname "$geo_abs")"
  patch_ids=(2 3 4 5 6)
  patch_names=(MainSplineCap0 MainSplineCap1 Branch1Cap1 Branch2Cap1 Branch3Cap1)
  patch_files=()
  for idx in "${!patch_ids[@]}"; do
    patch_id="${patch_ids[$idx]}"
    patch_name="${patch_names[$idx]}"
    patch_file="$caps_dir/${patch_name}.stl"
    src_file="$geo_dir/${patch_name}.stl"
    rm -f "$patch_file"
    (
      cd "$caps_dir"
      gmsh -2 "$geo_abs" -setnumber export_patch_id "$patch_id"
    )
    if [[ -f "$src_file" ]]; then
      mv -f "$src_file" "$patch_file"
    fi
    if [[ -s "$patch_file" ]]; then
      patch_files+=("$patch_file")
    else
      rm -f "$patch_file"
    fi
  done
  if [[ "${#patch_files[@]}" -eq 0 ]]; then
    echo "Error: no patch STLs were generated in $caps_dir." >&2
    exit 1
  fi
  python3 "$script_dir/merge_stl_solids.py" --out "$caps_stl" "${patch_files[@]}"
fi

mesh_dim="${GMSH_DIM:-3}"
if [[ "$mesh_dim" != "2" && "$mesh_dim" != "3" ]]; then
  echo "Error: GMSH_DIM must be 2 or 3 (got $mesh_dim)." >&2
  exit 1
fi

gmsh_args=()
if [[ -n "${GMSH_LC:-}" ]]; then
  gmsh_args+=(-setnumber lc "$GMSH_LC")
fi

gmsh "-${mesh_dim}" "$geo_path" -format msh2 -o "$mesh_path" "${gmsh_args[@]}"

(
  cd "$case_abs"
  gmshToFoam "$mesh_name"
  if [[ "${PATCH_CAPS:-0}" == "1" ]]; then
    if [[ -z "$caps_stl" ]]; then
      echo "Error: PATCH_CAPS=1 requires EXPORT_CAPS=1." >&2
      exit 1
    fi
    if ! command -v surfaceToPatch >/dev/null 2>&1; then
      echo "Error: surfaceToPatch not found in PATH (OpenFOAM not sourced?)." >&2
      exit 1
    fi
    surfaceToPatch "$caps_stl"
    if [[ -d "$case_abs/1/polyMesh" ]]; then
      rm -rf "$case_abs/constant/polyMesh"
      mv "$case_abs/1/polyMesh" "$case_abs/constant/polyMesh"
      rmdir "$case_abs/1" 2>/dev/null || true
    fi
  fi
  boundary_file="$case_abs/constant/polyMesh/boundary"
  if [[ -f "$boundary_file" ]]; then
    python3 - "$boundary_file" <<'PY'
import sys

path = sys.argv[1]
with open(path, "r", encoding="utf-8") as f:
    lines = f.read().splitlines()

out = []
in_wall = False
brace_depth = 0
for line in lines:
    stripped = line.strip()
    if stripped.startswith("location") and "\"1/polyMesh\"" in stripped:
        line = line.replace("\"1/polyMesh\"", "\"constant/polyMesh\"")
        stripped = line.strip()
    if stripped == "Wall":
        in_wall = True
    if in_wall and "{" in stripped:
        brace_depth += stripped.count("{")
    if in_wall and stripped.startswith("type"):
        indent = line.split("type")[0]
        line = f"{indent}type            wall;"
    if in_wall and stripped.startswith("physicalType"):
        indent = line.split("physicalType")[0]
        line = f"{indent}physicalType    wall;"
    if in_wall and "}" in stripped:
        brace_depth -= stripped.count("}")
        if brace_depth <= 0:
            in_wall = False
            brace_depth = 0
    out.append(line)

with open(path, "w", encoding="utf-8") as f:
    f.write("\n".join(out) + "\n")
PY
  fi
  if [[ "${CHECK_MESH:-0}" == "1" ]]; then
    checkMesh
  fi
)
