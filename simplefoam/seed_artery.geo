SetFactory("OpenCASCADE");
Geometry.OCCBooleanPreserveNumbering = 1;

DefineConstant[
  L = {15.0, Name "Parameters/Main/LengthCm"},
  r = {1.2, Name "Parameters/Main/RadiusCm"},
  lc = {0.15, Name "Parameters/Main/MeshSizeCm"},
  coarse = {1, Choices{0, 1}, Name "Parameters/Main/VeryCoarse"},
  branch1 = {1, Choices{0, 1}, Name "Parameters/Branch1/Enable"},
  branch1_frac = {0.25, Min 0, Max 1, Name "Parameters/Branch1/Fraction"},
  branch1_len = {6.0, Name "Parameters/Branch1/LengthCm"},
  branch1_r = {0.8, Name "Parameters/Branch1/RadiusCm"},
  branch2 = {1, Choices{0, 1}, Name "Parameters/Branch2/Enable"},
  branch2_frac = {0.70, Min 0, Max 1, Name "Parameters/Branch2/Fraction"},
  branch2_len = {6.0, Name "Parameters/Branch2/LengthCm"},
  branch2_r = {0.8, Name "Parameters/Branch2/RadiusCm"},
  branch3 = {1, Choices{0, 1}, Name "Parameters/Branch3/Enable"},
  branch3_frac = {0.85, Min 0, Max 1, Name "Parameters/Branch3/Fraction"},
  branch3_len = {6.0, Name "Parameters/Branch3/LengthCm"},
  branch3_r = {0.8, Name "Parameters/Branch3/RadiusCm"},
  export_patch_stl = {0, Choices{0, 1}, Name "Parameters/Export/ExportPatchSTL"},
  export_patch_id = {0, Min 0, Max 6, Name "Parameters/Export/ExportPatchId"}
];

// Branch spline control points in a local frame:
// - x = along branch direction (scaled by Branch*_LengthCm)
// - y = sideways (perpendicular to branch and main tangent)
// - z = along the main spline tangent
// Keep the first point at {0,0,0} so the branch starts on the main spline.
branch1_lx[] = {0.0, 0.35, 0.7, 1.0};
branch1_ly[] = {0.0, 0.10, -0.15, 0.0};
branch1_lz[] = {0.0, 0.00, 0.05, 0.0};

branch2_lx[] = {0.0, 0.30, 0.6, 1.0};
branch2_ly[] = {0.0, -0.10, 0.12, 0.0};
branch2_lz[] = {0.0, 0.00, -0.04, 0.0};

branch3_lx[] = {0.0, 0.25, 0.55, 1.0};
branch3_ly[] = {0.0, 0.12, -0.10, 0.0};
branch3_lz[] = {0.0, 0.02, 0.00, 0.0};

branch_end_x[] = {};
branch_end_y[] = {};
branch_end_z[] = {};
branch_cap1_id[] = {-1, -1, -1};
branch_cap_eps[] = {0.0, 0.0, 0.0};

Mesh.CharacteristicLengthMin = lc;
Mesh.CharacteristicLengthMax = lc;
all_vols[] = {};

If (coarse)
  x[] = {0.0, 0.0, 1.2, -1.0, 0.0};
  y[] = {0.0, 0.0, 0.8, -1.1, 0.0};
  z[] = {0.0, 0.25 * L, 0.55 * L, 0.85 * L, 1.0 * L};
Else
  x[] = {0.0, 0.0, 1.0, 0.8, -1.2, 0.7, 0.0};
  y[] = {0.0, 0.0, 0.6, -0.9, 0.2, 0.4, 0.0};
  z[] = {0.0, 0.20 * L, 0.35 * L, 0.50 * L, 0.65 * L, 0.80 * L, 1.0 * L};
EndIf

n = #x[];
For i In {0:n-1}
  p[i] = newp;
  Point(p[i]) = {x[i], y[i], z[i], lc};
EndFor

MainSpline = newl;
Spline(MainSpline) = {p[]};
MainSplineWire = newl;
Wire(MainSplineWire) = {MainSpline};

dx0 = x[1] - x[0];
dy0 = y[1] - y[0];
dz0 = z[1] - z[0];
len0 = Sqrt(dx0 * dx0 + dy0 * dy0 + dz0 * dz0);
tx0 = dx0 / len0; ty0 = dy0 / len0; tz0 = dz0 / len0;

main_cap0 = news;
Disk(main_cap0) = {x[0], y[0], z[0], r, r};
ax = -ty0; ay = tx0; az = 0.0;
amag = Sqrt(ax * ax + ay * ay + az * az);
If (amag > 1e-8)
  ax = ax / amag; ay = ay / amag; az = az / amag;
  dot = tz0;
  If (dot > 1.0) dot = 1.0; EndIf
  If (dot < -1.0) dot = -1.0; EndIf
  ang = Acos(dot);
  Rotate {{ax, ay, az}, {x[0], y[0], z[0]}, ang} { Surface{main_cap0}; }
ElseIf (tz0 < 0.0)
  Rotate {{1, 0, 0}, {x[0], y[0], z[0]}, Pi} { Surface{main_cap0}; }
EndIf

main_before[] = Surface{:};
main_vol_before[] = Volume{:};
main_tube[] = Extrude { Surface{main_cap0}; } Using Wire {MainSplineWire};
main_side[] = {};
For si In {2:#main_tube[]-1}
  main_side[] += {main_tube[si]};
EndFor
wall_surf[] = {main_side[]};
main_after[] = Surface{:};
main_vol_after[] = Volume{:};
main_new[] = {};
For si In {0:#main_after[]-1}
  sid = main_after[si];
  exists = 0;
  For sj In {0:#main_before[]-1}
    If (main_before[sj] == sid)
      exists = 1;
    EndIf
  EndFor
  If (!exists)
    main_new[] += {sid};
  EndIf
EndFor

main_vol_new[] = {};
For vi In {0:#main_vol_after[]-1}
  vid = main_vol_after[vi];
  exists = 0;
  For vj In {0:#main_vol_before[]-1}
    If (main_vol_before[vj] == vid)
      exists = 1;
    EndIf
  EndFor
  If (!exists)
    main_vol_new[] += {vid};
  EndIf
EndFor
If (#main_vol_new[] > 0)
  all_vols[] += {main_vol_new[]};
EndIf

main_cap1 = -1;
If (#main_vol_new[] > 0)
  main_bnd[] = Boundary{Volume{main_vol_new[]};};
  For si In {0:#main_bnd[]-1}
    sid = main_bnd[si];
    is_side = 0;
    For sj In {0:#main_side[]-1}
      If (main_side[sj] == sid)
        is_side = 1;
      EndIf
    EndFor
    If (!is_side && sid != main_cap0)
      main_cap1 = sid;
    EndIf
  EndFor
EndIf

cap_eps = 1.1 * r;

Hide { Curve{MainSpline}; }

total = 0.0;
For i In {0:n-2}
  dx = x[i + 1] - x[i];
  dy = y[i + 1] - y[i];
  dz = z[i + 1] - z[i];
  seg = Sqrt(dx * dx + dy * dy + dz * dz);
  total += seg;
EndFor

branch_enable[] = {branch1, branch2, branch3};
branch_frac[] = {branch1_frac, branch2_frac, branch3_frac};
branch_len[] = {branch1_len, branch2_len, branch3_len};
branch_r[] = {branch1_r, branch2_r, branch3_r};

For bi In {0:#branch_enable[]-1}
  If (branch_enable[bi])
    target = branch_frac[bi] * total;
    cum = 0.0;
    found = 0;
    For i In {0:n-2}
      dx = x[i + 1] - x[i];
      dy = y[i + 1] - y[i];
      dz = z[i + 1] - z[i];
      seg = Sqrt(dx * dx + dy * dy + dz * dz);
      If (!found && (cum + seg) >= target)
        t = (target - cum) / seg;
        bx = x[i] + t * dx;
        by = y[i] + t * dy;
        bz = z[i] + t * dz;
        tx = dx / seg;
        ty = dy / seg;
        tz = dz / seg;
        found = 1;
      EndIf
      cum += seg;
    EndFor

    If (!found)
      bx = x[n - 1];
      by = y[n - 1];
      bz = z[n - 1];
      dx = x[n - 1] - x[n - 2];
      dy = y[n - 1] - y[n - 2];
      dz = z[n - 1] - z[n - 2];
      seg = Sqrt(dx * dx + dy * dy + dz * dz);
      tx = dx / seg;
      ty = dy / seg;
      tz = dz / seg;
    EndIf

    refx = 0.0; refy = 0.0; refz = 1.0;
    If (Abs(tz) > 0.9)
      refx = 1.0; refy = 0.0; refz = 0.0;
    EndIf
    dirx = ty * refz - tz * refy;
    diry = tz * refx - tx * refz;
    dirz = tx * refy - ty * refx;
    dmag = Sqrt(dirx * dirx + diry * diry + dirz * dirz);
    If (dmag > 1e-8)
      dirx = dirx / dmag; diry = diry / dmag; dirz = dirz / dmag;
    Else
      dirx = 1.0; diry = 0.0; dirz = 0.0;
    EndIf

    sx = diry * tz - dirz * ty;
    sy = dirz * tx - dirx * tz;
    sz = dirx * ty - diry * tx;
    smag = Sqrt(sx * sx + sy * sy + sz * sz);
    If (smag > 1e-8)
      sx = sx / smag; sy = sy / smag; sz = sz / smag;
    Else
      sx = 0.0; sy = 1.0; sz = 0.0;
    EndIf

    If (bi == 0)
      blx[] = branch1_lx[];
      bly[] = branch1_ly[];
      blz[] = branch1_lz[];
    EndIf
    If (bi == 1)
      blx[] = branch2_lx[];
      bly[] = branch2_ly[];
      blz[] = branch2_lz[];
    EndIf
    If (bi == 2)
      blx[] = branch3_lx[];
      bly[] = branch3_ly[];
      blz[] = branch3_lz[];
    EndIf

    bcount = #blx[];
    prevx = bx; prevy = by; prevz = bz;
    For j In {0:bcount-1}
      lx = branch_len[bi] * blx[j];
      ly = branch_len[bi] * bly[j];
      lz = branch_len[bi] * blz[j];
      wx = bx + lx * dirx + ly * sx + lz * tx;
      wy = by + lx * diry + ly * sy + lz * ty;
      wz = bz + lx * dirz + ly * sz + lz * tz;
      bp[j] = newp;
      Point(bp[j]) = {wx, wy, wz, lc};
      If (j == bcount - 2)
        prevx = wx; prevy = wy; prevz = wz;
      EndIf
    EndFor
    endx = wx; endy = wy; endz = wz;
    branch_end_x[bi] = endx;
    branch_end_y[bi] = endy;
    branch_end_z[bi] = endz;


    branch_curve[bi] = newl; Spline(branch_curve[bi]) = {bp[]};
    branch_wire[bi] = newl; Wire(branch_wire[bi]) = {branch_curve[bi]};

    If (bcount > 1)
      ltx0 = blx[1] - blx[0];
      lty0 = bly[1] - bly[0];
      ltz0 = blz[1] - blz[0];
    Else
      ltx0 = 1.0; lty0 = 0.0; ltz0 = 0.0;
    EndIf

    btx0 = ltx0 * dirx + lty0 * sx + ltz0 * tx;
    bty0 = ltx0 * diry + lty0 * sy + ltz0 * ty;
    btz0 = ltx0 * dirz + lty0 * sz + ltz0 * tz;
    bmag0 = Sqrt(btx0 * btx0 + bty0 * bty0 + btz0 * btz0);
    If (bmag0 > 1e-8)
      btx0 = btx0 / bmag0; bty0 = bty0 / bmag0; btz0 = btz0 / bmag0;
    Else
      btx0 = dirx; bty0 = diry; btz0 = dirz;
    EndIf

    branch_cap0 = news;
    Disk(branch_cap0) = {bx, by, bz, branch_r[bi], branch_r[bi]};
    ax = -bty0; ay = btx0; az = 0.0;
    amag = Sqrt(ax * ax + ay * ay + az * az);
    If (amag > 1e-8)
      ax = ax / amag; ay = ay / amag; az = az / amag;
      dot = btz0;
      If (dot > 1.0) dot = 1.0; EndIf
      If (dot < -1.0) dot = -1.0; EndIf
      ang = Acos(dot);
      Rotate {{ax, ay, az}, {bx, by, bz}, ang} { Surface{branch_cap0}; }
    ElseIf (btz0 < 0.0)
      Rotate {{1, 0, 0}, {bx, by, bz}, Pi} { Surface{branch_cap0}; }
    EndIf

    branch_before[] = Surface{:};
    branch_vol_before[] = Volume{:};
    branch_tube[] = Extrude { Surface{branch_cap0}; } Using Wire {branch_wire[bi]};
    branch_side[] = {};
    For si In {2:#branch_tube[]-1}
      branch_side[] += {branch_tube[si]};
    EndFor
    branch_after[] = Surface{:};
    branch_vol_after[] = Volume{:};
    branch_new[] = {};
    For si In {0:#branch_after[]-1}
      sid = branch_after[si];
      exists = 0;
      For sj In {0:#branch_before[]-1}
        If (branch_before[sj] == sid)
          exists = 1;
        EndIf
      EndFor
      If (!exists)
        branch_new[] += {sid};
      EndIf
    EndFor

    branch_vol_new[] = {};
    For vi In {0:#branch_vol_after[]-1}
      vid = branch_vol_after[vi];
      exists = 0;
      For vj In {0:#branch_vol_before[]-1}
        If (branch_vol_before[vj] == vid)
          exists = 1;
        EndIf
      EndFor
      If (!exists)
        branch_vol_new[] += {vid};
      EndIf
    EndFor
    If (#branch_vol_new[] > 0)
      all_vols[] += {branch_vol_new[]};
    EndIf

    cap_eps_b = 1.1 * branch_r[bi];
    branch_cap_eps[bi] = cap_eps_b;

    branch_cap1_id[bi] = -1;
    If (#branch_vol_new[] > 0)
      branch_bnd[] = Boundary{Volume{branch_vol_new[]};};
      For si In {0:#branch_bnd[]-1}
        sid = branch_bnd[si];
        is_side = 0;
        For sj In {0:#branch_side[]-1}
          If (branch_side[sj] == sid)
            is_side = 1;
          EndIf
        EndFor
        If (!is_side && sid != branch_cap0)
          branch_cap1_id[bi] = sid;
        EndIf
      EndFor
    EndIf

    wall_surf[] += {branch_side[]};

    Hide { Curve{branch_curve[bi]}; }
  EndIf
EndFor

If (export_patch_stl)
  Mesh.SaveAll = 0;
  Mesh.SaveGroupsOfElements = 1;
  Mesh.Binary = 0;

  Physical Surface("Wall") = {wall_surf[]};
  Physical Surface("MainSplineCap0") = {main_cap0};
  If (main_cap1 >= 0)
    Physical Surface("MainSplineCap1") = {main_cap1};
  EndIf
  If (branch_enable[0] && branch_cap1_id[0] >= 0)
    Physical Surface("Branch1Cap1") = {branch_cap1_id[0]};
  EndIf
  If (branch_enable[1] && branch_cap1_id[1] >= 0)
    Physical Surface("Branch2Cap1") = {branch_cap1_id[1]};
  EndIf
  If (branch_enable[2] && branch_cap1_id[2] >= 0)
    Physical Surface("Branch3Cap1") = {branch_cap1_id[2]};
  EndIf

  Mesh 2;
  Save "cap_patches.stl";
  Exit;
EndIf

If (export_patch_id > 0)
  Mesh.SaveAll = 0;
  Mesh.Binary = 0;
  Mesh.SaveGroupsOfElements = 0;

  If (export_patch_id == 1)
    Physical Surface("Wall") = {wall_surf[]};
    Mesh 2;
    Save "Wall.stl";
    Exit;
  EndIf
  If (export_patch_id == 2)
    Physical Surface("MainSplineCap0") = {main_cap0};
    Mesh 2;
    Save "MainSplineCap0.stl";
    Exit;
  EndIf
  If (export_patch_id == 3)
    Physical Surface("MainSplineCap1") = {main_cap1};
    Mesh 2;
    Save "MainSplineCap1.stl";
    Exit;
  EndIf
  If (export_patch_id == 4)
    If (branch_enable[0])
      Physical Surface("Branch1Cap1") = {branch_cap1_id[0]};
      Mesh 2;
      Save "Branch1Cap1.stl";
    EndIf
    Exit;
  EndIf
  If (export_patch_id == 5)
    If (branch_enable[1])
      Physical Surface("Branch2Cap1") = {branch_cap1_id[1]};
      Mesh 2;
      Save "Branch2Cap1.stl";
    EndIf
    Exit;
  EndIf
  If (export_patch_id == 6)
    If (branch_enable[2])
      Physical Surface("Branch3Cap1") = {branch_cap1_id[2]};
      Mesh 2;
      Save "Branch3Cap1.stl";
    EndIf
    Exit;
  EndIf
EndIf

If (#all_vols[] > 0)
  frags[] = {all_vols[0]};
  If (#all_vols[] > 1)
    For vi In {1:#all_vols[]-1}
      frags[] = BooleanFragments{ Volume{frags[]}; Delete; }{ Volume{all_vols[vi]}; Delete; };
    EndFor
  EndIf
  Physical Volume("Fluid") = {frags[]};

  bnd_all[] = Boundary{ Volume{frags[]}; };
  caps[] = {};

  cap0_raw[] = Surface In BoundingBox {x[0] - cap_eps, y[0] - cap_eps, z[0] - cap_eps,
                                       x[0] + cap_eps, y[0] + cap_eps, z[0] + cap_eps};
  cap0_surfs[] = {};
  For si In {0:#cap0_raw[]-1}
    sid = cap0_raw[si];
    on_bnd = 0;
    For bj In {0:#bnd_all[]-1}
      If (bnd_all[bj] == sid)
        on_bnd = 1;
      EndIf
    EndFor
    If (on_bnd)
      cap0_surfs[] += {sid};
    EndIf
  EndFor
  If (#cap0_surfs[] > 0)
    Physical Surface("MainSplineCap0") = {cap0_surfs[]};
    caps[] += {cap0_surfs[]};
  EndIf

  cap1_raw[] = Surface In BoundingBox {x[n - 1] - cap_eps, y[n - 1] - cap_eps, z[n - 1] - cap_eps,
                                       x[n - 1] + cap_eps, y[n - 1] + cap_eps, z[n - 1] + cap_eps};
  cap1_surfs[] = {};
  For si In {0:#cap1_raw[]-1}
    sid = cap1_raw[si];
    on_bnd = 0;
    For bj In {0:#bnd_all[]-1}
      If (bnd_all[bj] == sid)
        on_bnd = 1;
      EndIf
    EndFor
    If (on_bnd)
      cap1_surfs[] += {sid};
    EndIf
  EndFor
  If (#cap1_surfs[] > 0)
    Physical Surface("MainSplineCap1") = {cap1_surfs[]};
    caps[] += {cap1_surfs[]};
  EndIf

  For bi In {0:#branch_enable[]-1}
    If (branch_enable[bi])
      beps = branch_cap_eps[bi];
      cap_raw[] = Surface In BoundingBox {branch_end_x[bi] - beps, branch_end_y[bi] - beps, branch_end_z[bi] - beps,
                                          branch_end_x[bi] + beps, branch_end_y[bi] + beps, branch_end_z[bi] + beps};
      cap_surfs[] = {};
      For si In {0:#cap_raw[]-1}
        sid = cap_raw[si];
        on_bnd = 0;
        For bj In {0:#bnd_all[]-1}
          If (bnd_all[bj] == sid)
            on_bnd = 1;
          EndIf
        EndFor
        If (on_bnd)
          cap_surfs[] += {sid};
        EndIf
      EndFor
      If (#cap_surfs[] > 0)
        If (bi == 0)
          Physical Surface("Branch1Cap1") = {cap_surfs[]};
        EndIf
        If (bi == 1)
          Physical Surface("Branch2Cap1") = {cap_surfs[]};
        EndIf
        If (bi == 2)
          Physical Surface("Branch3Cap1") = {cap_surfs[]};
        EndIf
        caps[] += {cap_surfs[]};
      EndIf
    EndIf
  EndFor

  wall[] = {};
  For si In {0:#bnd_all[]-1}
    sid = bnd_all[si];
    is_cap = 0;
    For cj In {0:#caps[]-1}
      If (caps[cj] == sid)
        is_cap = 1;
      EndIf
    EndFor
    If (!is_cap)
      wall[] += {sid};
    EndIf
  EndFor
  If (#wall[] > 0)
    Physical Surface("Wall") = {wall[]};
  EndIf
EndIf

Mesh 3;
