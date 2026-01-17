#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
solver="${SOLVER:-simplefoam}"
template_case="$repo_root/simplefoam"
run_data_dir="${RUN_DATA_DIR:-$repo_root/run_data}"
generated_dir="${GENERATED_DIR:-$repo_root/arteries/generated}"
inject_script="$repo_root/src/inject_geometry_to_foam.sh"

GEO_PATH="${GEO_PATH:-$repo_root/arteries/seed_artery.geo}"
GMSH_LC="${GMSH_LC:-0.2}"
SCALE_CM="${SCALE_CM:-1}"
CHECK_MESH="${CHECK_MESH:-0}"
BLOCKMESH_PADDING="${BLOCKMESH_PADDING:-2}"
BLOCKMESH_CELL_SIZE="${BLOCKMESH_CELL_SIZE:-0.5}"
LOCATION_IN_MESH="${LOCATION_IN_MESH:-0.00 0.00 0.01}"
BATCH_GENERATED="${BATCH_GENERATED:-0}"

log_cmd() {
  if command -v stdbuf >/dev/null 2>&1; then
    stdbuf -oL -eL "$@"
  else
    "$@"
  fi
}

usage() {
  cat <<EOF
Usage: run.sh [path/to/geo|path/to/dir]

Defaults (overridable by env vars):
  SOLVER=$solver
  RUN_DATA_DIR=$run_data_dir
  GENERATED_DIR=$generated_dir
  GEO_PATH=$GEO_PATH
  GMSH_LC=$GMSH_LC
  SCALE_CM=$SCALE_CM
  CHECK_MESH=$CHECK_MESH
  BLOCKMESH_PADDING=$BLOCKMESH_PADDING
  BLOCKMESH_CELL_SIZE=$BLOCKMESH_CELL_SIZE
  LOCATION_IN_MESH=$LOCATION_IN_MESH
  BATCH_GENERATED=$BATCH_GENERATED

Runs:
  1) inject_geometry_to_foam.sh to export surfaces + snappyHexMesh + scale
  2) simpleFoam
EOF
}

if [[ $# -gt 1 ]]; then
  usage
  exit 1
fi

input_path="$GEO_PATH"
if [[ $# -eq 1 ]]; then
  input_path="$1"
fi

if [[ "$solver" != "simplefoam" ]]; then
  echo "Error: unsupported solver: $solver" >&2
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

if [[ "$BATCH_GENERATED" == "1" ]]; then
  input_path="$generated_dir"
fi

if [[ -d "$input_path" ]]; then
  shopt -s nullglob
  geo_files=("$input_path"/*.geo)
  shopt -u nullglob
  if [[ ${#geo_files[@]} -eq 0 ]]; then
    echo "Error: no .geo files found in directory: $input_path" >&2
    exit 1
  fi
  mkdir -p "$run_data_dir"
  for geo_file in "${geo_files[@]}"; do
    case_name="$(basename "${geo_file%.geo}")"
    case_dir="$run_data_dir/$case_name"
    if [[ ! -d "$case_dir" ]]; then
      if ! command -v foamCloneCase >/dev/null 2>&1; then
        echo "Error: foamCloneCase not found in PATH." >&2
        exit 1
      fi
      foamCloneCase -startFrom 0 "$template_case" "$case_dir"
    fi
    case_run_script="$case_dir/run_sim.sh"
    if [[ ! -x "$case_run_script" ]]; then
      echo "Error: run_sim.sh not found or not executable at $case_run_script" >&2
      exit 1
    fi
    touch "$case_dir/$(basename "$case_dir").foam"
    log_path="$case_dir/run.log"
    echo "Running $case_name"
    if GMSH_LC="$GMSH_LC" \
      SCALE_CM="$SCALE_CM" \
      CHECK_MESH="$CHECK_MESH" \
      BLOCKMESH_PADDING="$BLOCKMESH_PADDING" \
      BLOCKMESH_CELL_SIZE="$BLOCKMESH_CELL_SIZE" \
      LOCATION_IN_MESH="$LOCATION_IN_MESH" \
      log_cmd "$case_run_script" "$geo_file" >"$log_path" 2>&1; then
      echo "Done $case_name"
    else
      echo "Failed $case_name (see $log_path)" >&2
      exit 1
    fi
  done
  exit 0
fi

if [[ ! -f "$input_path" ]]; then
  echo "Error: geo file not found: $input_path" >&2
  exit 1
fi

case_dir="$template_case"
touch "$case_dir/$(basename "$case_dir").foam"

case_label="$(basename "$case_dir")"
log_path="$case_dir/run.log"
echo "Running $case_label"
if GMSH_LC="$GMSH_LC" \
  SCALE_CM="$SCALE_CM" \
  CHECK_MESH="$CHECK_MESH" \
  BLOCKMESH_PADDING="$BLOCKMESH_PADDING" \
  BLOCKMESH_CELL_SIZE="$BLOCKMESH_CELL_SIZE" \
  LOCATION_IN_MESH="$LOCATION_IN_MESH" \
  log_cmd "$inject_script" "$input_path" "$case_dir" >"$log_path" 2>&1 && \
  log_cmd simpleFoam -case "$case_dir" >>"$log_path" 2>&1; then
  echo "Done $case_label"
else
  echo "Failed $case_label (see $log_path)" >&2
  exit 1
fi
