SetFactory("OpenCASCADE");

DefineConstant[
  L = {15.0, Name "Parameters/Main/LengthCm"},
  r = {1.2, Name "Parameters/Main/RadiusCm"},
  lc = {0.3, Name "Parameters/Main/MeshSizeCm"},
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
  branch3_r = {0.8, Name "Parameters/Branch3/RadiusCm"}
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

Mesh.CharacteristicLengthMin = lc;
Mesh.CharacteristicLengthMax = lc;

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
Physical Curve("MainSpline") = {MainSpline};

Disk(1) = {x[0], y[0], z[0], r, r};
main_tube[] = Extrude { Surface{1}; } Using Wire {MainSplineWire};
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
    For j In {0:bcount-1}
      lx = branch_len[bi] * blx[j];
      ly = branch_len[bi] * bly[j];
      lz = branch_len[bi] * blz[j];
      wx = bx + lx * dirx + ly * sx + lz * tx;
      wy = by + lx * diry + ly * sy + lz * ty;
      wz = bz + lx * dirz + ly * sz + lz * tz;
      bp[j] = newp;
      Point(bp[j]) = {wx, wy, wz, lc};
    EndFor

    branch_curve[bi] = newl; Spline(branch_curve[bi]) = {bp[]};
    branch_wire[bi] = newl; Wire(branch_wire[bi]) = {branch_curve[bi]};

    If (bi == 0)
      Physical Curve("Branch1") = {branch_curve[bi]};
    EndIf
    If (bi == 1)
      Physical Curve("Branch2") = {branch_curve[bi]};
    EndIf
    If (bi == 2)
      Physical Curve("Branch3") = {branch_curve[bi]};
    EndIf

    branch_disk[bi] = news;
    Disk(branch_disk[bi]) = {bx, by, bz, branch_r[bi], branch_r[bi]};
    If (bcount > 1)
      ltx = blx[1] - blx[0];
      lty = bly[1] - bly[0];
      ltz = blz[1] - blz[0];
      btx = ltx * dirx + lty * sx + ltz * tx;
      bty = ltx * diry + lty * sy + ltz * ty;
      btz = ltx * dirz + lty * sz + ltz * tz;
      bmag = Sqrt(btx * btx + bty * bty + btz * btz);
      If (bmag > 1e-8)
        btx = btx / bmag; bty = bty / bmag; btz = btz / bmag;
      EndIf
    Else
      btx = dirx; bty = diry; btz = dirz;
    EndIf
    ax = -bty; ay = btx; az = 0.0;
    amag = Sqrt(ax * ax + ay * ay + az * az);
    If (amag > 1e-8)
      ax = ax / amag; ay = ay / amag; az = az / amag;
      dot = btz;
      If (dot > 1.0) dot = 1.0; EndIf
      If (dot < -1.0) dot = -1.0; EndIf
      ang = Acos(dot);
      Rotate {{ax, ay, az}, {bx, by, bz}, ang} { Surface{branch_disk[bi]}; }
    EndIf

    branch_tube[] = Extrude { Surface{branch_disk[bi]}; } Using Wire {branch_wire[bi]};
    Hide { Curve{branch_curve[bi]}; }
  EndIf
EndFor

Mesh 3;
