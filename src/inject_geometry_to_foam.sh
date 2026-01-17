#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'USAGE'
Usage: inject_geometry_to_foam.sh <path/to/geo> <case_dir>

Defaults:
  GMSH_LC = 0.2 (cm units in the .geo)
  SCALE_CM = 1 (apply cm -> m scaling)
  CHECK_MESH = 0
  BLOCKMESH_PADDING = 2 (cm padding around surface bbox)
  BLOCKMESH_CELL_SIZE = 0.5 (cm target cell size)
  LOCATION_IN_MESH = (auto point along inlet->outlet)
  STITCH_TOL_CM = 0.01 (merge tolerance for watertight STL)
  GMSH_HOME_OVERRIDE = /tmp (set HOME for gmsh to avoid user .gmshrc)

This will:
  1) Copy the .geo into the case directory
  2) Export cap STLs into case_dir/from_geo
  3) Create wall/inlet/outlet STLs and copy to constant/triSurface
  4) Run blockMesh + snappyHexMesh
  5) Optionally scale the mesh from cm to m

Env passthrough:
  GMSH_LC, SCALE_CM, CHECK_MESH, BLOCKMESH_PADDING, BLOCKMESH_CELL_SIZE,
  LOCATION_IN_MESH, STITCH_TOL_CM, GMSH_HOME_OVERRIDE
USAGE
}

if [[ $# -ne 2 ]]; then
  usage
  exit 1
fi

geo_path="$1"
case_dir="$2"
mesh_cm="${GMSH_LC:-0.2}"
scale_cm="${SCALE_CM:-1}"
check_mesh="${CHECK_MESH:-0}"
block_padding="${BLOCKMESH_PADDING:-2}"
block_cell_size="${BLOCKMESH_CELL_SIZE:-0.5}"
location_override="${LOCATION_IN_MESH:-}"
stitch_tol_cm="${STITCH_TOL_CM:-0.01}"
gmsh_home="${GMSH_HOME_OVERRIDE:-/tmp}"

if [[ ! -f "$geo_path" ]]; then
  echo "Error: geo file not found: $geo_path" >&2
  exit 1
fi

if [[ ! -d "$case_dir/system" ]]; then
  echo "Error: case directory missing system/: $case_dir" >&2
  exit 1
fi

for bin in gmsh blockMesh snappyHexMesh surfaceAdd surfacePointMerge; do
  if ! command -v "$bin" >/dev/null 2>&1; then
    echo "Error: $bin not found in PATH." >&2
    exit 1
  fi
done

if [[ "$check_mesh" == "1" ]]; then
  if ! command -v checkMesh >/dev/null 2>&1; then
    echo "Error: checkMesh not found in PATH." >&2
    exit 1
  fi
fi

if [[ ! -d "$gmsh_home" ]]; then
  mkdir -p "$gmsh_home"
fi

geo_copy="$case_dir/$(basename "$geo_path")"
export_dir="$case_dir/from_geo"
tri_dir="$case_dir/constant/triSurface"

cp -f "$geo_path" "$geo_copy"

mkdir -p "$export_dir"
mkdir -p "$tri_dir"

move_export() {
  local filename="$1"
  if [[ -f "$case_dir/$filename" ]]; then
    mv -f "$case_dir/$filename" "$export_dir/$filename"
  fi
}

(cd "$export_dir" && HOME="$gmsh_home" gmsh -2 -setnumber lc "$mesh_cm" \
  -setnumber export_patch_stl 1 -setnumber export_patch_id 0 "$geo_copy")
move_export "cap_patches.stl"

for patch_id in 1 2 3 4 5 6; do
  (cd "$export_dir" && HOME="$gmsh_home" gmsh -2 -setnumber lc "$mesh_cm" \
    -setnumber export_patch_stl 0 -setnumber export_patch_id "$patch_id" "$geo_copy")
  case "$patch_id" in
    1) move_export "Wall.stl" ;;
    2) move_export "MainSplineCap0.stl" ;;
    3) move_export "MainSplineCap1.stl" ;;
    4) move_export "Branch1Cap1.stl" ;;
    5) move_export "Branch2Cap1.stl" ;;
    6) move_export "Branch3Cap1.stl" ;;
  esac
done

wall_src="$export_dir/Wall.stl"
inlet_src="$export_dir/MainSplineCap0.stl"

if [[ ! -f "$wall_src" ]]; then
  echo "Error: Wall.stl not found in $export_dir" >&2
  exit 1
fi

if [[ ! -f "$inlet_src" ]]; then
  echo "Error: MainSplineCap0.stl not found in $export_dir" >&2
  exit 1
fi

cp -f "$wall_src" "$export_dir/wall.stl"
cp -f "$inlet_src" "$export_dir/inlet.stl"

outlet_parts=()
for name in MainSplineCap1.stl Branch1Cap1.stl Branch2Cap1.stl Branch3Cap1.stl; do
  if [[ -f "$export_dir/$name" ]]; then
    outlet_parts+=("$export_dir/$name")
  fi
done

if [[ ${#outlet_parts[@]} -eq 0 ]]; then
  echo "Error: no outlet cap STLs found in $export_dir" >&2
  exit 1
fi

cat "${outlet_parts[@]}" > "$export_dir/outlet.stl"

cp -f "$export_dir/wall.stl" "$tri_dir/wall.stl"
cp -f "$export_dir/inlet.stl" "$tri_dir/inlet.stl"
cp -f "$export_dir/outlet.stl" "$tri_dir/outlet.stl"

tmp_merge1="$tri_dir/watertight_tmp1.stl"
tmp_merge2="$tri_dir/watertight_tmp2.stl"
watertight_stl="$tri_dir/watertight_artery.stl"

surfaceAdd -mergeRegions "$tri_dir/wall.stl" "$tri_dir/inlet.stl" "$tmp_merge1"
surfaceAdd -mergeRegions "$tmp_merge1" "$tri_dir/outlet.stl" "$tmp_merge2"
surfacePointMerge "$tmp_merge2" "$watertight_stl" "$stitch_tol_cm"
rm -f "$tmp_merge1" "$tmp_merge2"

bbox_line=$(python3 - "$export_dir/wall.stl" "$block_padding" "$block_cell_size" <<'PY'
import math
import sys

path = sys.argv[1]
pad = float(sys.argv[2])
cell = float(sys.argv[3])

mins = [None, None, None]
maxs = [None, None, None]

with open(path, "r") as fh:
    for line in fh:
        line = line.strip()
        if not line.startswith("vertex"):
            continue
        parts = line.split()
        if len(parts) != 4:
            continue
        coords = [float(parts[1]), float(parts[2]), float(parts[3])]
        for i, val in enumerate(coords):
            mins[i] = val if mins[i] is None else min(mins[i], val)
            maxs[i] = val if maxs[i] is None else max(maxs[i], val)

if mins[0] is None:
    raise SystemExit("No vertices found in wall STL")

minx, miny, minz = mins
maxx, maxy, maxz = maxs

pad = max(pad, 0.0)
minx -= pad
miny -= pad
minz -= pad
maxx += pad
maxy += pad
maxz += pad

spanx = maxx - minx
spany = maxy - miny
spanz = maxz - minz

if cell <= 0:
    cell = 1.0

nx = max(1, int(math.ceil(spanx / cell)))
ny = max(1, int(math.ceil(spany / cell)))
nz = max(1, int(math.ceil(spanz / cell)))

cenx = (minx + maxx) / 2.0
ceny = (miny + maxy) / 2.0
cenz = (minz + maxz) / 2.0

print(
    f"{minx} {miny} {minz} {maxx} {maxy} {maxz} {cenx} {ceny} {cenz} {nx} {ny} {nz}"
)
PY
)

read -r minx miny minz maxx maxy maxz cenx ceny cenz nx ny nz <<<"$bbox_line"

if [[ -z "$location_override" ]]; then
  location_line=$(python3 - "$export_dir/inlet.stl" "$export_dir/outlet.stl" <<'PY'
import sys

def centroid(path):
    total = [0.0, 0.0, 0.0]
    count = 0
    with open(path, "r") as fh:
        for line in fh:
            line = line.strip()
            if not line.startswith("vertex"):
                continue
            parts = line.split()
            if len(parts) != 4:
                continue
            total[0] += float(parts[1])
            total[1] += float(parts[2])
            total[2] += float(parts[3])
            count += 1
    if count == 0:
        raise SystemExit(f"No vertices found in {path}")
    return [v / count for v in total]

inlet = centroid(sys.argv[1])
outlet = centroid(sys.argv[2])
vec = [outlet[i] - inlet[i] for i in range(3)]
point = [inlet[i] + 0.1 * vec[i] for i in range(3)]
print(f"{point[0]} {point[1]} {point[2]}")
PY
  )
  location_in_mesh="$location_line"
else
  location_in_mesh="$location_override"
fi

cat > "$case_dir/system/blockMeshDict" <<BMD_EOF
FoamFile
{
    version     2.0;
    format      ascii;
    class       dictionary;
    object      blockMeshDict;
}
convertToMeters 1;

vertices
(
    ($minx $miny $minz)
    ($maxx $miny $minz)
    ($maxx $maxy $minz)
    ($minx $maxy $minz)
    ($minx $miny $maxz)
    ($maxx $miny $maxz)
    ($maxx $maxy $maxz)
    ($minx $maxy $maxz)
);

blocks
(
    hex (0 1 2 3 4 5 6 7) ($nx $ny $nz) simpleGrading (1 1 1)
);

edges
(
);

boundary
(
    xmin
    {
        type patch;
        faces
        (
            (0 4 7 3)
        );
    }
    xmax
    {
        type patch;
        faces
        (
            (1 2 6 5)
        );
    }
    ymin
    {
        type patch;
        faces
        (
            (0 1 5 4)
        );
    }
    ymax
    {
        type patch;
        faces
        (
            (3 7 6 2)
        );
    }
    zmin
    {
        type patch;
        faces
        (
            (0 3 2 1)
        );
    }
    zmax
    {
        type patch;
        faces
        (
            (4 5 6 7)
        );
    }
);

mergePatchPairs
(
);
BMD_EOF

cat > "$case_dir/system/snappyHexMeshDict" <<SHM_EOF
FoamFile
{
    version     2.0;
    format      ascii;
    class       dictionary;
    object      snappyHexMeshDict;
}

castellatedMesh true;
snap true;
addLayers false;
mergeTolerance 1e-6;

geometry
{
    wall.stl
    {
        type triSurfaceMesh;
        file "wall.stl";
        name wall;
    }
    watertight_artery.stl
    {
        type triSurfaceMesh;
        file "watertight_artery.stl";
        name watertight_artery;
    }
    inlet.stl
    {
        type triSurfaceMesh;
        file "inlet.stl";
        name inlet;
    }
    outlet.stl
    {
        type triSurfaceMesh;
        file "outlet.stl";
        name outlet;
    }
}

castellatedMeshControls
{
    maxLocalCells 1000000;
    maxGlobalCells 2000000;
    minRefinementCells 10;
    nCellsBetweenLevels 2;

    features
    (
    );

    refinementSurfaces
    {
        wall
        {
            level (2 3);
            patchInfo
            {
                type wall;
            }
        }
        inlet
        {
            level (2 3);
            patchInfo
            {
                type patch;
            }
        }
        outlet
        {
            level (2 3);
            patchInfo
            {
                type patch;
            }
        }
    }

    resolveFeatureAngle 30;

    refinementRegions
    {
    }

    locationInMesh ($location_in_mesh);
    allowFreeStandingZoneFaces true;
}

snapControls
{
    nSmoothPatch 3;
    tolerance 2.0;
    nSolveIter 30;
    nRelaxIter 5;
}

addLayersControls
{
    relativeSizes true;
    layers
    {
    }
    expansionRatio 1.2;
    finalLayerThickness 0.3;
    minThickness 0.1;
    nGrow 0;
    featureAngle 60;
    nRelaxIter 5;
    nSmoothSurfaceNormals 1;
    nSmoothNormals 3;
    nSmoothThickness 10;
    maxFaceThicknessRatio 0.5;
    maxThicknessToMedialRatio 0.3;
    minMedianAxisAngle 90;
    nBufferCellsNoExtrude 0;
    nLayerIter 50;
}

meshQualityControls
{
    maxNonOrtho 65;
    maxBoundarySkewness 20;
    maxInternalSkewness 4;
    maxConcave 80;
    minFlatness 0.5;
    minVol 1e-13;
    minTetQuality 1e-9;
    minArea -1;
    minTwist 0.02;
    minDeterminant 0.001;
    minFaceWeight 0.02;
    minVolRatio 0.01;
    minTriangleTwist -1;
    nSmoothScale 4;
    errorReduction 0.75;
}
SHM_EOF

blockMesh -case "$case_dir"
snappyHexMesh -overwrite -case "$case_dir"

if [[ "$scale_cm" == "1" ]]; then
  if ! command -v transformPoints >/dev/null 2>&1; then
    echo "Error: transformPoints not found in PATH." >&2
    exit 1
  fi
  transformPoints -case "$case_dir" "scale=(0.01 0.01 0.01)"
fi

if [[ "$check_mesh" == "1" ]]; then
  checkMesh -case "$case_dir"
fi
