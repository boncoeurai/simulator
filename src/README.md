# Pipeline Summary

This pipeline exports separate cap STLs, merges them into a multi-solid STL, imports the 3D mesh into OpenFOAM,
and repatches the mesh boundary so caps are distinct patches.

## Tools and Versions

- gmsh 4.12.1
- OpenFOAM 13: gmshToFoam, surfaceToPatch
- python3 (system interpreter; used for STL merge)

## Pipeline Commands

### 1) Export caps, mesh, import, and patch

```bash
./gmsh_to_foam.sh tube_spline.geo foam_case
```

What it does:
- Runs gmsh in 2D mode per-cap to write individual cap STLs (default on).
- Merges the cap STLs into a multi-solid `cap_patches.stl`.
- Runs gmsh in 3D mode to generate the volume mesh (`MSH2` for OpenFOAM compatibility).
- Imports the mesh with `gmshToFoam`.
- Repaches boundary faces with `surfaceToPatch` using `cap_patches.stl` (default on).
- Renames patches to honeybee-style names by default (`HONEYBEE_NAMES=0` to keep original names).

### 2) Make the patched mesh the active mesh

```bash
cp -r foam_case/1/polyMesh/* foam_case/constant/polyMesh/
```

What it does:
- `surfaceToPatch` writes updated patches to time `1/`.
- Copying into `constant/polyMesh` makes the patched boundary the default mesh.

## Optional Checks

```bash
CHECK_MESH=1 EXPORT_CAPS=1 PATCH_CAPS=1 ./gmsh_to_foam.sh tube_spline.geo foam_case
```

What it does:
- Runs `checkMesh` after import and repatching for mesh diagnostics.

## Outputs

- Cap STLs: `foam_case/constant/triSurface/*.stl`
- Merged cap STL: `foam_case/constant/triSurface/cap_patches.stl`
- OpenFOAM mesh: `foam_case/constant/polyMesh/*` (after the copy step)
