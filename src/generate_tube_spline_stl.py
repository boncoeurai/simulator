#!/usr/bin/env python3
import argparse
import math
import os

import gmsh


DEFAULT_LENGTH_CM = 15.0
DEFAULT_RADIUS_CM = 2.5
DEFAULT_MESH_CM = 0.5
DEFAULT_COARSE_MESH_CM = 1.5
CONTROL_POINTS = 9
LENGTH_SAMPLES = 50


def curve_point(t):
    # Smooth 3D curve in arbitrary units; scaled later to target length.
    return (
        0.4 * math.cos(2.0 * math.pi * t),
        0.3 * math.sin(2.0 * math.pi * t),
        1.0 * t + 0.15 * math.sin(4.0 * math.pi * t),
    )


def v_sub(a, b):
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def v_len(v):
    return math.sqrt(v[0] ** 2 + v[1] ** 2 + v[2] ** 2)


def v_unit(v):
    mag = v_len(v)
    if mag == 0.0:
        return (0.0, 0.0, 0.0)
    return (v[0] / mag, v[1] / mag, v[2] / mag)


def v_dot(a, b):
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


def v_cross(a, b):
    return (
        a[1] * b[2] - a[2] * b[1],
        a[2] * b[0] - a[0] * b[2],
        a[0] * b[1] - a[1] * b[0],
    )


def curve_length(samples):
    length = 0.0
    prev = curve_point(0.0)
    for i in range(1, samples + 1):
        t = i / samples
        p = curve_point(t)
        length += v_len(v_sub(p, prev))
        prev = p
    return length


def main():
    parser = argparse.ArgumentParser(
        description="Generate an STL tube swept along a curved spline."
    )
    parser.add_argument(
        "--length-cm",
        type=float,
        default=DEFAULT_LENGTH_CM,
        help="Target centerline length in cm.",
    )
    parser.add_argument(
        "--radius-cm",
        type=float,
        default=DEFAULT_RADIUS_CM,
        help="Tube radius in cm.",
    )
    parser.add_argument(
        "--mesh-cm",
        type=float,
        default=DEFAULT_MESH_CM,
        help="Target mesh size in cm.",
    )
    parser.add_argument(
        "--coarse",
        action="store_true",
        help=f"Use a coarse mesh (~{DEFAULT_COARSE_MESH_CM} cm).",
    )
    parser.add_argument(
        "-o",
        "--output",
        default="tube_spline.stl",
        help="Output STL file path.",
    )
    args = parser.parse_args()

    mesh_cm = DEFAULT_COARSE_MESH_CM if args.coarse else args.mesh_cm

    base_len = curve_length(LENGTH_SAMPLES)
    if base_len <= 0.0:
        raise RuntimeError("Base curve length is zero.")
    scale = args.length_cm / base_len

    control_pts = []
    for i in range(CONTROL_POINTS):
        t = i / (CONTROL_POINTS - 1)
        p = curve_point(t)
        control_pts.append((p[0] * scale, p[1] * scale, p[2] * scale))

    p0 = control_pts[0]
    eps = 1.0 / LENGTH_SAMPLES
    p1 = curve_point(eps)
    p1 = (p1[0] * scale, p1[1] * scale, p1[2] * scale)
    tangent = v_unit(v_sub(p1, p0))

    gmsh.initialize()
    gmsh.model.add("tube_spline")

    pt_tags = []
    for p in control_pts:
        pt_tags.append(gmsh.model.occ.addPoint(p[0], p[1], p[2], mesh_cm))

    spline = gmsh.model.occ.addSpline(pt_tags)
    wire = gmsh.model.occ.addWire([spline])

    disk = gmsh.model.occ.addDisk(0.0, 0.0, 0.0, args.radius_cm, args.radius_cm)

    z_axis = (0.0, 0.0, 1.0)
    dot_zt = max(-1.0, min(1.0, v_dot(z_axis, tangent)))
    if dot_zt < -0.999999:
        gmsh.model.occ.rotate([(2, disk)], 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, math.pi)
    elif dot_zt < 0.999999:
        axis = v_cross(z_axis, tangent)
        axis_u = v_unit(axis)
        angle = math.acos(dot_zt)
        gmsh.model.occ.rotate(
            [(2, disk)], 0.0, 0.0, 0.0, axis_u[0], axis_u[1], axis_u[2], angle
        )

    gmsh.model.occ.translate([(2, disk)], p0[0], p0[1], p0[2])
    gmsh.model.occ.addPipe([(2, disk)], wire)
    gmsh.model.occ.synchronize()

    gmsh.model.mesh.generate(3)
    output_path = os.path.abspath(args.output)
    gmsh.write(output_path)
    gmsh.finalize()

    print(f"Wrote STL: {output_path}")


if __name__ == "__main__":
    main()
