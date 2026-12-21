"""Generates the flying roadster body (roadster_body.glb).

Run headless from the project root:
    blender -b -P tools/blender/make_roadster.py

Design language (ART_BIBLE.md §12): a futuristic electric hypercar that drives
up walls and flies on thrusters, asked for by the owner's son (2026-12-20,
matched to the owner's reference photos, kept locally in
`reference images/flying-roadster/`). White paint, flat panels with crisp
creases (the electric pickup's family) but low and sleek: a sharp wedge nose
(a blade at wheel-centre height, a thin full-width light bar on its steep
top just behind the edge, a slatted black intake below), the fenders rising steeply from it to peaks over the
front wheels with the bonnet dipped between them, a very raked windscreen
running to a peak over the seats, a long straight fastback over a dark rear
window to a high cut-off tail with a full-width red light bar along its top.
Vertical flat sides with one crease, a shoulder shelf along it, the glass
leaning in hard over it (a narrow cabin between wide haunches), black window
frames. A gloss black lower band along the sills that rises toward the back,
black intake and diffuser. Angular half-octagon arches hugging the tyres
(a 5 cm gap) with thin black lips. Four cold-gas thruster nozzles
(bare metal bells) under the sills, behind each wheel, that lift it, and a
row of four round ones in the black band across the tail (bare metal lips,
dark throats; the owner's photos of the back) that boost it: the plumes
come out of them (the scene's Thrusters, roadster_fx.gd). Small black camera
pods for mirrors, hidden door handles, no grille, no exhaust. An invented badge (a
diamond) on the nose and the tail; no real maker's name, badge or logo.

Conventions: front = Blender +Y, origin at wheel-centre height between the
axles, matching scenes/vehicles/roadster.tscn (wheels r 0.37 at x +-0.85,
axles +-1.375). Ground is z = -0.37. Its wheel is wheel_blade.glb
(make_wheels.py: six black blades over a light aero disc, sport tyre).

The body is a LoftBody with its own section (straight lines, a shoulder
shelf) but the standard 19 points, so inner_cabin, the garage's paint lines
and the kits work as on every other vehicle. The bumpers are the rows under
the black line at each end (FrontBumper / RearBumper, they fall off).
"""
import math
import os
import sys

import bmesh

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import body_kit as bk  # noqa: E402

WHEEL_R = 0.37
AXLE_Y = 1.375
W = 0.985                        # half width of the flat sides
FLOOR = -0.26                    # underbody: 11 cm ground clearance
Y_NOSE, Y_TAIL = 2.30, -2.12
BULGE = 0.014                    # the doors bow out a little
# Angular arches hugging the tyre (r 0.37) with a 5 cm gap: half an
# octagon, (distance from the axle, height) from the top to the foot.
ARCH = [(0.0, 0.42), (0.174, 0.42), (0.42, 0.174), (0.44, -0.174), (0.47, FLOOR)]
ARCH_FOOT_HALF = ARCH[-1][0]
arch_z = None  # (set below, once lin exists)
# The cabin: the windscreen from its base to the roof, the painted roof over
# the peak, the rear window down the fastback, then the deck.
WS_BASE = 0.86
Y_PEAK = -0.40
ROOF = (-0.05, -0.80)
REAR_GLASS = (-0.86, -1.50)
LEAN = 0.74                      # the glass leans in (m in per m up)
WINDOW_FRAME = 0.05
WINDOWS = [(0.74, -0.36), (-0.44, -1.10)]          # door glass, rear quarter
B_PILLAR = (-0.36, -0.44)
DOOR_LINES = [(0.894, 0.886), (-0.396, -0.404)]
TOP_LINES = [(WS_BASE + 0.024, WS_BASE + 0.016), (REAR_GLASS[1] - 0.06, REAR_GLASS[1] - 0.068)]
# Black below these heights at the ends (the bumpers), and along the sides
# below a line that rises toward the back.
FRONT_BUMPER = (2.08, -0.06)
REAR_BUMPER = (-1.92, 0.10)
# Thruster nozzles (x, y): behind the front wheels, behind the rear wheels.
NOZZLES = [(0.80, 0.74), (0.74, -1.98)]
# The boost nozzles across the tail (x, at height REAR_NOZZLE_Z), their
# mouths at y REAR_NOZZLE_Y (roadster_fx.gd REAR_NOZZLES).
REAR_NOZZLES_X = (0.16, 0.48)
REAR_NOZZLE_Z = 0.0
REAR_NOZZLE_Y = -2.17


def lin(points):
    """Piecewise-straight function through (t, value) points, flat beyond."""
    pts = sorted(points)

    def f(t):
        if t <= pts[0][0]:
            return pts[0][1]
        for (t0, v0), (t1, v1) in zip(pts, pts[1:]):
            if t <= t1:
                return v0 + (v1 - v0) * (t - t0) / (t1 - t0)
        return pts[-1][1]
    return f


arch_z = lin(ARCH)

# The side crease: up steeply from the blade to the fender peaks, along the
# doors, up a little over the rear haunches.
belt = lin([(Y_NOSE, 0.06), (2.06, 0.30), (1.72, 0.45), (1.40, 0.50), (0.95, 0.485), (0.0, 0.475),
            (-0.9, 0.50), (-1.375, 0.535), (-1.80, 0.54), (Y_TAIL, 0.525)])
# The top edge of the upper side in the cabin: windscreen, peak, fastback.
ridge = lin([(Y_NOSE, 0.07), (WS_BASE, 0.495), (Y_PEAK, 0.845), (Y_TAIL, 0.535)])
# Top centre above the edges: the bonnet dips between the fender peaks; the
# glass and the roof are gently domed.
crown = lin([(Y_NOSE, 0.0), (2.10, -0.03), (1.60, -0.07), (1.10, -0.055), (WS_BASE + 0.05, -0.012),
             (WS_BASE - 0.10, 0.02), (Y_PEAK, 0.035), (-1.5, 0.03), (Y_TAIL, 0.012)])
# How far the glass starts in from the crease (the shoulder shelf).
shelf = lin([(WS_BASE + 0.25, 0.03), (WS_BASE - 0.15, 0.10), (-0.6, 0.12), (-1.375, 0.19), (Y_TAIL + 0.15, 0.17),
             (Y_TAIL, 0.15)])
# The top of the black band between the arches (rising toward the back).
dark_line = lin([(0.80, -0.17), (-0.80, 0.0)])
# The underside rises at the ends: the black intake under the nose up to the
# blade; the diffuser under the tail.
FRONT_FACE = [(2.12, FLOOR), (2.24, -0.17), (2.285, -0.02), (Y_NOSE, 0.045)]
ends = lin(FRONT_FACE)
tail_rise = lin([(-1.85, FLOOR), (-2.02, -0.14), (Y_TAIL, -0.10)])


def _in_bumper(y):
    return y > FRONT_BUMPER[0] or y < REAR_BUMPER[0]


def _bumper_line(y):
    return FRONT_BUMPER[1] if y > 0.0 else REAR_BUMPER[1]


def _y_on_face(z):
    """Where the front face is at height z."""
    for (y0, z0), (y1, z1) in zip(FRONT_FACE, FRONT_FACE[1:]):
        if z0 <= z <= z1:
            return y0 + (y1 - y0) * (z - z0) / (z1 - z0)
    return FRONT_FACE[-1][0]


def edge_z(y):
    """Height of the top edge (bonnet edge ahead of the cabin)."""
    return max(ridge(y), belt(y) + 0.012)


def edge_w(y):
    """Half width of the top edge: the crease minus the shelf, minus the
    glass leaning in over it."""
    z_sh = belt(y)
    return W - 0.006 - shelf(y) - LEAN * max(edge_z(y) - z_sh - 0.02, 0.0)


def top_band(y):
    """Width of the painted strip along the top edge (A pillars, roof rails,
    the sail tops beside the rear glass)."""
    return 0.05


class Roadster(bk.LoftBody):
    """A LoftBody with straight-lined sections, a shoulder shelf, angular
    arches and a wedge nose with chamfered corners (plan view)."""

    def wrap(self, y):
        s = self.s
        if y > s.nose0:
            t = (y - s.nose0) / (s.y_nose - s.nose0)
            return 0.0 if t > 0.999 else 1.0 - 0.20 * t ** 1.4
        if y < s.tail0:
            t = (s.tail0 - y) / (s.tail0 - s.y_tail)
            return 0.0 if t > 0.999 else 1.0 - 0.06 * t
        return 1.0

    def arch(self, y):
        z = max(ends(y), tail_rise(y))
        a = 0.0
        for ay, _r in self.s.axles:
            dy = abs(y - ay)
            if dy < ARCH_FOOT_HALF:
                za = arch_z(dy)
                if za > z:
                    z, a = za, 1.0
        return z, a

    def section(self, _i, y):
        k = self.wrap(y)
        zb, a = self.arch(y)
        z_sh = belt(y)
        z_re = edge_z(y)
        w_re = edge_w(y)
        z6 = z_sh - 0.02
        room = max(z6 - zb, 0.0)
        z2 = zb + min(0.012, room * 0.2)
        z3 = zb + min(bk.lerp(0.05, 0.03, a), room * 0.35)
        # Row 4: the top of the black (the bumpers' line at the ends, the
        # rising line between the arches), where it fits.
        if _in_bumper(y):
            line = _bumper_line(y)
            if y > self.s.nose0:
                z2 = zb + min(0.004, room * 0.1)
                z3 = zb + min(0.008, room * 0.2)
                z4 = line if zb + 0.012 < line < z6 - 0.01 else zb + min(0.012, room * 0.3)
            else:
                z4 = line if z3 + 0.005 < line < z6 - 0.01 else bk.lerp(z3, z6, 0.3)
        elif a == 0.0 and z3 + 0.01 < dark_line(y) < z6 - 0.05:
            z4 = dark_line(y)
        else:
            z4 = z3 + min(0.02, room * 0.1)              # a thin black lip round the arches
        p = [(0.0, zb), (W - 0.10, zb), (W - 0.04, z2), (W - 0.012, z3),
             (W, z4), (W + BULGE, bk.lerp(z4, z6, 0.5)), (W, z6), (W - 0.006, z_sh)]
        # The shoulder shelf, then the glass leaning in to the top edge with
        # a frit at its foot and a frame at its top.
        p8 = (W - 0.006 - shelf(y), z_sh + 0.018)
        p.append(p8)
        p12 = (w_re, z_re)
        lx, lz = p12[0] - p8[0], p12[1] - p8[1]
        ln = max(math.hypot(lx, lz), 1e-4)
        for f in (min(0.025 / ln, 0.2), 0.55, 1.0 - min(WINDOW_FRAME / ln, 0.4)):
            p.append((p8[0] + lx * f, p8[1] + lz * f))
        p.append(p12)
        # The top: a painted strip along the edge, a 3.5 cm dark band (glass
        # frit), then across with the crown.
        ub = min(top_band(y) / max(w_re, 1e-3), 0.3)
        c = crown(y)
        for u in (ub, ub + min(0.035 / max(w_re, 1e-3), 0.1), 0.35, 0.58, 0.8, 1.0):
            p.append((w_re * (1.0 - u), z_re + c * (1.0 - (1.0 - u) ** 2)))
        return [(x * k, z) for (x, z) in p]

    def material_key(self, j, y):
        pts = self.section(0, y)
        zc = (pts[j][1] + pts[j + 1][1]) * 0.5
        if j <= 6:
            if _in_bumper(y) and zc < _bumper_line(y):
                return "Trim"                                   # intake / diffuser
            if j == 0 and y > FRONT_FACE[0][0] + 0.01:
                return "Paint"                                  # the nose's face above the intake
            if j <= 3:
                return "Trim"                                   # the black band, arch lips, underbody
            if any(bk.within(y, d) for d in DOOR_LINES):
                return "Trim"
            return "Paint"
        if j == 7:
            return "Paint"                                      # the shoulder shelf
        in_span = bk.within(y, (WINDOWS[0][0], WINDOWS[-1][1]))
        if j <= 10:
            if any(bk.within(y, w) for w in WINDOWS):
                return "Trim" if j == 8 else "Glass"
            if bk.within(y, B_PILLAR):
                return "GlassDark"                              # black B pillar
            if any(bk.within(y, d) for d in DOOR_LINES):
                return "Trim"
            return "Trim" if (in_span and j == 8) else "Paint"
        if j == 11:
            return "Trim" if in_span else "Paint"               # black window frames
        if j == 12:
            return "Paint"                                      # A pillar / roof rail / sail top
        if any(bk.within(y, d) for d in TOP_LINES):
            return "Trim"
        if bk.within(y, (WS_BASE, ROOF[0])) or bk.within(y, REAR_GLASS):
            return "Trim" if j == 13 else "Glass"
        return "Paint"

    def inner_cabin(self, shell, m, ys, y_front, y_back, every=2):
        """As LoftBody's, plus the inside of the leaning upper sides (round
        the windows), seen through the glass."""
        super().inner_cabin(shell, m, ys, y_front, y_back, every)
        inner = [y for y in ys if y_front > y > y_back][::every]

        def inner_section(i, y):
            pts = self.section(i, y)
            out = []
            for j, (x, z) in enumerate(pts):
                a = pts[max(j - 1, 0)]
                b = pts[min(j + 1, len(pts) - 1)]
                tx, tz = b[0] - a[0], b[1] - a[1]
                ln = max(math.hypot(tx, tz), 1e-5)
                out.append((max(x - tz / ln * 0.018, 0.0), z + tx / ln * 0.018))
            return out

        def inner_mat(_i, j, y0, y1):
            y = (y0 + y1) * 0.5
            if 7 <= j <= 10 and not any(bk.within(y, w) for w in WINDOWS):
                return m["Interior"]
            return None
        tmp = bk.Part("inner_upper", list(shell.mats))
        bk.loft(tmp, inner, inner_section, inner_mat)
        bmesh.ops.reverse_faces(tmp.bm, faces=tmp.bm.faces[:])
        bk.merge(shell, tmp)


SPEC = bk.BodySpec(
    y_nose=Y_NOSE, y_tail=Y_TAIL, nose0=1.85, tail0=-1.90,
    floor=FLOOR,
    axles=[(AXLE_Y, ARCH_FOOT_HALF), (-AXLE_Y, ARCH_FOOT_HALF)],
    width=lambda y: W,
    shoulder=belt,
    roof_edge=ridge,
    # Regions (inner_cabin puts the headliner under "roof").
    ws_base=WS_BASE, roof_front=ROOF[0], roof_rear=ROOF[1], rw_base=REAR_GLASS[1],
    glass_top=0.845,
    windows=WINDOWS,
    door_lines=DOOR_LINES,
    top_lines=TOP_LINES,
    bumper_split=(FRONT_BUMPER[0], REAR_BUMPER[0]),
    keep=[Y_PEAK, 2.06, 1.72, 1.40, 2.12, 2.24, 2.285, _y_on_face(FRONT_BUMPER[1]), -1.85, -2.02,
          REAR_GLASS[0], 0.80, -0.80] + [ay + sg * d for ay in (AXLE_Y, -AXLE_Y) for sg in (-1, 1) for (d, _z) in ARCH[1:]],
    nose_samples=(0.25, 0.5, 0.7, 0.85, 0.94, 0.98, 1.0),
    tail_samples=(0.5, 0.9, 1.0),
    station_step=0.15,
    arch_step=0.09,
)
BODY = Roadster(SPEC)


# --------------------------------------------------------------- build ---

def build():
    bk.reset_scene()
    m = bk.vehicle_materials((0.93, 0.93, 0.92))
    shell, front, rear, ys = BODY.build(m, "RoadsterBody")
    surf = bk.Surface([shell, front, rear])
    _details(surf, shell, front, rear, m)
    BODY.inner_cabin(shell, m, ys, 0.84, -1.48)
    bk.box(shell, m["Trim"], (0, 1.98, -0.12), (1.40, 0.18, 0.14))          # crash beams behind the bumpers
    bk.box(shell, m["Trim"], (0, -1.86, -0.04), (1.40, 0.16, 0.14))
    _nozzles(shell, m)
    _interior(shell, m)
    _mirrors(shell, m)
    objs = [p.to_object(math.radians(22)) for p in (shell, front, rear)]
    bk.export(objs, "roadster_body.glb")


def _diamond(w, h):
    """Outline helper: a diamond (the invented badge)."""
    def f(u, v):
        return (u - 0.5) * w * (1.0 - abs(2.0 * v - 1.0)), (v - 0.5) * h
    return f


def _patch(surf, part, mat, outline, center, *args, **kw):
    """bk.patch, saying so when a patch misses the shell (it's skipped)."""
    if not bk.patch(surf, part, mat, outline, center, *args, **kw):
        print("make_roadster: patch at %s missed the shell" % (center,))


def _details(surf, shell, front, rear, m):
    up = (0, 0, 1)
    back = (0, 1, 0)
    # The nose: a thin light bar the full width under the blade (running
    # light + headlamp), amber indicators at its ends, the badge on the
    # bonnet's tip.
    # (On the nose's steep top just behind the blade, facing forward and up,
    # so it shows from the chase camera too; the face under the blade is
    # undercut.)
    slope = (0, -0.70, -0.71)
    yl, zl = 2.215, 0.13
    _patch(surf, shell, m["Trim"], bk.rect(1.36, 0.05), (0, yl, zl), slope, (0, -0.71, 0.70), lift=0.003,
           grid=(12, 1))
    _patch(surf, shell, m["Headlight"], bk.rect(1.20, 0.016), (0, yl, zl), slope, (0, -0.71, 0.70), lift=0.006,
           grid=(10, 1), kind=bk.DRL)
    for sx in (-1, 1):
        _patch(surf, shell, m["Headlight"], bk.rect(0.22, 0.022), (sx * 0.40, yl - 0.01, zl - 0.01), slope,
               (0, -0.71, 0.70), lift=0.007, grid=(3, 1), kind=bk.LAMP)
        _patch(surf, shell, m["Headlight"], bk.rect(0.07, 0.018), (sx * 0.62, yl, zl), slope, (0, -0.71, 0.70),
               lift=0.008, grid=(2, 1), kind=bk.INDICATOR)
        # Side markers on the front fenders, behind the arches.
        _patch(surf, shell, m["Headlight"], bk.rect(0.10, 0.012), (sx * 2.0, 0.76, 0.34), (-sx, 0, 0), up,
                 lift=0.005, grid=(3, 1), kind=bk.INDICATOR)
        # The tail light bar's amber ends, reverse lamps and reflectors on
        # the diffuser.
        _patch(surf, shell, m["TailLight"], bk.rect(0.07, 0.026), (sx * 0.78, -3.0, 0.465), back, up, lift=0.007,
                 grid=(2, 1), kind=bk.INDICATOR)
        _patch(surf, rear, m["ReverseLight"], bk.rect(0.10, 0.025), (sx * 0.30, -3.0, 0.03), back, up, lift=0.005,
                 grid=(2, 1), kind=bk.LAMP)
        _patch(surf, rear, m["TailLight"], bk.rect(0.12, 0.02), (sx * 0.70, -3.0, -0.02), back, up, lift=0.004,
                 grid=(3, 1))
    # A wide black intake mouth across the front, slatted.
    _patch(surf, front, m["Trim"], bk.rect(1.20, 0.08, 0.2), (0, 3.0, -0.12), (0, -1, 0), up, lift=0.004,
             grid=(8, 2), kind=bk.GRILLE_SLATS)
    _patch(surf, shell, m["Chrome"], _diamond(0.09, 0.05), (0, 2.18, 3.0), (0, 0, -1), (0, 1, 0), lift=0.004,
             grid=(3, 3))
    # Tail: a black band along the top edge, the red light bar under it, the
    # badge, a plate recess.
    _patch(surf, shell, m["Trim"], bk.rect(1.70, 0.06), (0, -3.0, 0.475), back, up, lift=0.003, grid=(12, 1))
    _patch(surf, shell, m["TailLight"], bk.rect(1.50, 0.026), (0, -3.0, 0.465), back, up, lift=0.005,
             grid=(12, 1), kind=bk.LAMP)
    _patch(surf, shell, m["Chrome"], _diamond(0.10, 0.055), (0, -3.0, 0.36), back, up, lift=0.005, grid=(3, 3))
    _patch(surf, shell, m["Trim"], bk.rect(0.40, 0.12), (0, -3.0, 0.22), back, up, lift=0.003, grid=(3, 2))
    # Diffuser fins under the tail.
    for x in (-0.45, -0.15, 0.15, 0.45):
        bk.box(rear, m["Trim"], (x, -1.99, -0.17), (0.012, 0.20, 0.07))
    # A splitter lip under the nose.
    bk.box(front, m["Trim"], (0, 2.18, -0.235), (1.50, 0.16, 0.012))


def _nozzles(shell, m):
    """The four lift nozzles under the sills (a short bare-metal stem out of
    the floor, a flared bell, a dark throat) and the four boost nozzles
    across the tail."""
    for (x, y) in NOZZLES:
        for sx in (-1, 1):
            cx = sx * x
            bk.tube(shell, m["Chrome"], (cx, y, FLOOR + 0.02), (cx, y, FLOOR - 0.02), 0.026, 10)
            bk.tube(shell, m["Chrome"], (cx, y, FLOOR - 0.02), (cx, y, FLOOR - 0.042), 0.042, 12)
            bk.tube(shell, m["Trim"], (cx, y, FLOOR - 0.038), (cx, y, FLOOR - 0.044), 0.034, 12)
            # A small black mount where the stem meets the floor.
            bk.box(shell, m["Trim"], (cx, y, FLOOR + 0.005), (0.10, 0.10, 0.02))
    # The boost nozzles in the tail: a bare-metal lip standing out of the
    # black band, a dark throat inside it. (Their pipes run on into the
    # crash beam, so with the rear bumper knocked off they're still on.)
    y = REAR_NOZZLE_Y
    for x in REAR_NOZZLES_X:
        for sx in (-1, 1):
            cx = sx * x
            bk.tube(shell, m["Chrome"], (cx, -1.86, REAR_NOZZLE_Z), (cx, y + 0.005, REAR_NOZZLE_Z), 0.06, 14)
            bk.tube(shell, m["Trim"], (cx, y + 0.015, REAR_NOZZLE_Z), (cx, y, REAR_NOZZLE_Z), 0.046, 14)


def _interior(shell, m):
    """A dark low cockpit round the seated driver (the scene's seat numbers,
    ART_BIBLE.md §34): a deep dash under the long windscreen with a wide
    screen, two reclined bucket seats, a high console between them, and a
    bulkhead behind the seats."""
    im = m["Interior"]
    bk.box(shell, im, (0, 0.05, FLOOR + 0.02), (1.80, 2.10, 0.02))         # floor
    bk.box(shell, im, (0, 0.66, 0.30), (1.80, 0.56, 0.20))                  # dash
    bk.box(shell, im, (0, 0.30, -0.10), (0.26, 0.90, 0.22))                 # console
    bk.box(shell, im, (0, 0.40, 0.42), (0.44, 0.04, 0.16), rot=(math.radians(-30), 0, 0))
    bk.box(shell, m["GlassDark"], (0, 0.381, 0.428), (0.41, 0.006, 0.13), rot=(math.radians(-30), 0, 0))
    for sx in (-1, 1):
        x = sx * 0.40
        bk.box(shell, im, (x, -0.16, -0.19), (0.50, 0.50, 0.12), bevel=0.04, segments=1)                     # cushion
        bk.box(shell, im, (x, -0.50, 0.12), (0.50, 0.12, 0.64), bevel=0.05, rot=(math.radians(-26), 0, 0), segments=1)
        bk.box(shell, im, (x, -0.62, 0.46), (0.24, 0.09, 0.14), rot=(math.radians(-26), 0, 0))           # headrest
    bk.box(shell, im, (0, -0.92, 0.18), (1.70, 0.03, 0.70))                 # bulkhead behind the seats
    # Steering wheel where the seated driver's hands reach (the scene's
    # steering_wheel), on a column into the dash.
    c = (-0.40, -0.02, 0.28)
    bk.torus(shell, m["Trim"], c, 0.17, 0.018, 16, 5, tilt=math.radians(-30))
    bk.box(shell, m["Trim"], (c[0], c[1] - 0.005, c[2]), (0.1, 0.03, 0.08))
    bk.tube(shell, m["Trim"], (-0.40, 0.01, 0.27), (-0.40, 0.42, 0.24), 0.025, 8)


def _mirrors(shell, m):
    """Small black camera pods on short arms at the front corners of the
    doors."""
    for sx in (-1, 1):
        y, z = 0.78, belt(0.78) + 0.06
        x_side = W - 0.006 - shelf(y) * 0.5
        x = sx * (x_side + 0.08)
        rot = (0, 0, math.radians(-12 * sx))
        bk.box(shell, m["Trim"], (x, y, z), (0.12, 0.06, 0.05), bevel=0.01, rot=rot, segments=1)
        bk.box(shell, m["GlassDark"], (x, y - 0.031, z), (0.04, 0.004, 0.03), rot=rot)
        bk.box(shell, m["Trim"], (sx * (x_side + 0.01), y + 0.01, z - 0.015), (0.08, 0.03, 0.02))


if __name__ == "__main__":
    os.makedirs(os.path.abspath(bk.OUT_DIR), exist_ok=True)
    build()
