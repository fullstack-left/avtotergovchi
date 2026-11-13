"""
Recipes of the traffic vehicles (pipeline/vehicles/build_vehicle.py).

Per vehicle:
  src        source model (assets-src/vehicles/source/, licences in MANBALAR.md)
  rot        degrees about Blender's Z that turn the front to +Y
  scale      uniform scale before placing (source units -> metres), or
  wheelbase  the real wheelbase in metres (the scale follows from the wheels)
  rules      first match wins, per source face:
               obj / mat: regex on the source object / material name
               where: test on the face centre (final metres, +Y front, +Z up)
               role: "drop" | a semantic material ("paint", "trim_black", ...)
                     | "wheel:<material>" | "lamp:<Kind>:<material>"
                     | "keep:<name>" (the source's textured material, renamed)
             Lamp kinds: Head, Tail, Brake, Reverse, TurnF, TurnS, TurnR, or
             TurnAuto (front / side / rear by position); the turn lamps are
             split left / right.
  default    role of a face no rule names
  wheel_capture  body faces inside this share of a wheel's radius go with the
             wheel (hubs, brake discs), as "wheel:<wheel_capture_mat>"
  budget     triangles: body (all of it), lamps (all), wheel (each)
  min_piece  loose pieces smaller than this every way are dropped (m)
  plates     [(z, x) front, (z, x) rear]: plate centre height and offset (m);
             the build finds the surface there by a ray along the car
  weighted_normals  face-area weighted normals on the body (a remeshed body:
             its flat panels shade flat instead of in blotches)
  surface_lamps  [(role, end, x, z, w, h, "round" | "box")]: lamp lenses
             added on the surface (end +1 front, -1 rear), for a model whose
             lamps are only painted in its texture
  add_boxes  [(role, (x0, y0, z0), (x1, y1, z1))]: added boxes (a lamp role
             such as "lamp:Beacon:lamp_orange" makes it a Lamp_* node)
"""

VEHICLES = {
    # Chevrolet Damas microvan (own.guest, CC-BY-4.0). Front at -X, about
    # 2.5x size; the real one: wheelbase 1840 mm, 3.23 x 1.40 x 1.92 m.
    "damas": {
        "src": "assets-src/vehicles/source/chevrolet_damas.glb",
        "rot": -90.0,
        "wheelbase": 1.84,
        "rules": [
            # Cabin (seats, frames, panels, dashboard), a floor sheet, empties
            # and the invisible (alpha 0) lens.
            {"obj": r"^Object_(14|15|16|18|20|4|5|6|8|9)$", "role": "drop"},
            # Object_27 also holds the steering wheel (a ring like a tyre).
            {"obj": r"^Object_27$", "where": lambda c: c.z > 0.62, "role": "drop"},
            {"obj": r"^Object_(11|27)$", "role": "wheel:rubber"},
            {"obj": r"^Object_25$", "role": "wheel:metal"},
            {"obj": r"^Object_(12|13)$", "role": "paint"},
            # Glass: the windows; the headlamp covers low at the front (not the
            # clear cover over one bumper indicator: it read pale).
            {"obj": r"^Object_17$", "where": lambda c: c.z < 0.7, "role": "drop"},
            {"obj": r"^Object_17$", "where": lambda c: c.z < 1.0, "role": "lamp_glass"},
            {"obj": r"^Object_17$", "role": "window"},
            {"obj": r"^Object_2$", "role": "mirror"},
            {"obj": r"^Object_21$", "role": "metal"},
            # Lamp reflectors: the headlamps at the front, plain at the back.
            # (The white backs of the bumper indicators would cover their lenses.)
            # (Up to 0.7 m: the right one's back reaches above 0.5 m, went into
            # Lamp_Head and covered that indicator in white.)
            {"obj": r"^Object_23$", "where": lambda c: c.y > 0 and c.z < 0.7, "role": "drop"},
            {"obj": r"^Object_23$", "where": lambda c: c.y > 0, "role": "lamp:Head:lamp_white"},
            # (At the back, behind the red lenses: red.)
            {"obj": r"^Object_23$", "role": "lamp_red"},
            # Rear clusters: tail / stop on top, the indicator in the middle,
            # the low section and the bumper reflectors unlit.
            {"obj": r"^Object_(3|10)$", "where": lambda c: c.z > 0.885, "role": "lamp:Tail:lamp_red"},
            {"obj": r"^Object_3$", "where": lambda c: c.z > 0.73, "role": "lamp:TurnAuto:lamp_orange"},
            {"obj": r"^Object_3$", "role": "lamp_red"},
            {"obj": r"^Object_7$", "role": "lamp:TurnAuto:lamp_orange"},
        ],
        "default": "trim_black",
        "wheel_capture": 0.92,
        "wheel_capture_mat": "metal",
        "tyre": {"inner": 0.62},
        # Decimated as it is, the doors and the front panel open up in holes.
        "dissolve_deg": 0.0,
        "remesh": {"paint": 0.01, "trim_black": 0.008, "metal": 0.008, "window": 0.008, "lamp_glass": 0.006},
        "weighted_normals": True,
        "budget": {"body": 8500, "lamps": 1200, "wheel": 450},
        "plates": [(0.53, 0.0), (0.62, 0.0)],
    },
    # Chevrolet Spark / Beat hatchback (Q.SARDOR, Sketchfab Standard). Front
    # at -Y, already in metres (3.65 m long as the real one); 852k triangles.
    "spark": {
        "src": "assets-src/vehicles/source/chevrolet_spark.glb",
        "rot": 180.0,
        "scale": 1.0,
        "rules": [
            # Cabin, the maker's badges and name plates, specks, brakes.
            {"obj": r"(interior|^logo_|^name_|^Sphere\d+|^lock|^bolt|^brake|^antenna)", "role": "drop"},
            {"obj": r"^tire", "role": "wheel:rubber"},
            {"obj": r"^rim_", "role": "wheel:rim"},
            {"mat": r"carpaint$", "role": "paint"},
            {"mat": r"greenglass$", "role": "window"},
            # The clear covers: over the headlamps; at the back they would
            # hide the tail lamps (thickened by the remesh).
            {"mat": r"clearglass$", "where": lambda c: c.y < 0, "role": "drop"},
            {"mat": r"clearglass$", "role": "lamp_glass"},
            {"mat": r"_mirror$", "role": "mirror"},
            {"obj": r"^head_light_", "role": "lamp:Head:lamp_white"},
            # The middle of the grille's top bar carried the maker's emblem.
            {"obj": r"^grill_frame", "where": lambda c: abs(c.x) < 0.13 and c.z > 0.6, "role": "paint"},
            {"obj": r"^reflector_", "where": lambda c: c.y > 0, "role": "lamp:Head:lamp_white"},
            # The rear clusters' reflectors: red (left unremeshed, under the lenses).
            {"obj": r"^reflector_", "role": "lamp_red"},
            {"obj": r"^back_lights_glass", "role": "lamp:Tail:lamp_red"},
            {"mat": r"orangeglass$", "role": "lamp:TurnAuto:lamp_orange"},
            {"mat": r"redglass$", "role": "lamp_red"},
            {"mat": r"chrome$", "role": "chrome"},
            {"mat": r"glossymetal$", "role": "metal"},
        ],
        "default": "trim_black",
        "wheel_capture": 0.9,
        "wheel_capture_mat": "rim",
        "tyre": {"inner": 0.6},
        "dissolve_deg": 0.0,
        # Its dense panels tear apart when decimated: rebuilt first.
        "remesh": {"paint": 0.011, "trim_black": 0.009, "chrome": 0.008, "metal": 0.008, "window": 0.01,
                   "lamp_glass": 0.008, "wheel:rim": 0.006},
        "weighted_normals": True,
        "budget": {"body": 8500, "lamps": 1500, "wheel": 650},
        "plates": [(0.33, 0.0), (0.74, 0.0)],
    },
    # City bus (mamont nikita, CC-BY-4.0): 10.25 x 2.5 x 3.14 m in metres,
    # front at -Y; no textures, no maker's marks.
    "bus": {
        "src": "assets-src/vehicles/source/bus.glb",
        "rot": 180.0,
        "scale": 1.0,
        "rules": [
            # Cabin, the route board's text, the model's own plates.
            {"obj": r"^Object_(21|31|25)$", "role": "drop"},
            {"mat": r"^tyre$", "role": "wheel:rubber"},
            {"mat": r"^wheel$", "role": "wheel:rim"},
            {"mat": r"^body$", "role": "paint"},
            {"mat": r"^(glass|glassblk)$", "role": "window"},
            {"mat": r"^headlght$", "where": lambda c: c.y > 0, "role": "lamp:Head:lamp_white"},
            {"mat": r"^headlght$", "role": "lamp_glass"},
            {"mat": r"^mirror$", "role": "mirror"},
            {"mat": r"^chrome$", "role": "chrome"},
            {"mat": r"^rearlght$", "role": "lamp:Tail:lamp_red"},
            {"mat": r"^backlght$", "role": "lamp:Reverse:lamp_white"},
            {"mat": r"^turnlght$", "role": "lamp:TurnAuto:lamp_orange"},
        ],
        "default": "trim_black",
        "wheel_capture": 0.9,
        "wheel_capture_mat": "rim",
        "tyre": {"inner": 0.6},
        "budget": {"body": 9000, "lamps": 800, "wheel": 450},
        "plates": [(0.53, 0.0), (0.53, 0.0)],
        "npc": {"voxel": 0.05, "tris": 2600, "no_remesh": True},
    },
    # Box lorry "LCT 3000 '95" (Daniel Zhabotinsky, CC-BY-4.0): a fictional
    # make already; 6.0 x 2.2 x 2.85 m in metres, front at +X. The cab and the
    # box take the traffic colour; the chassis keeps its texture.
    "truck": {
        "src": "assets-src/vehicles/source/lct_3000.glb",
        "rot": 90.0,
        "scale": 1.0,
        "rules": [
            # Cabin, the badges and the model's own plates.
            {"obj": r"(Interior|Steering_Wheel|Badges|Numberplate)", "role": "drop"},
            {"obj": r"WheelStock", "role": "wheel:keep:truck_wheel"},
            {"mat": r"Bodymat$", "role": "paint"},
            {"obj": r"(Glass_Driver|Glass_Passenger|Windshield)", "role": "window"},
            {"obj": r"(Headlights_Glass|Taillights_Glass)", "role": "lamp_glass"},
            {"obj": r"_Headlights_UCB", "role": "lamp:Head:lamp_white"},
            {"obj": r"Brakelights", "role": "lamp:Tail:lamp_red"},
            {"obj": r"Reverse", "role": "lamp:Reverse:lamp_white"},
            {"obj": r"Blinkers", "role": "lamp:TurnAuto:lamp_orange"},
            {"mat": r"UCB_BOTTOM$", "role": "keep:truck_chassis"},
        ],
        "default": "trim_black",
        "dissolve_deg": 0.0,
        "budget": {"body": 9000, "lamps": 600, "wheel": 1100},
        "plates": [(0.52, 0.0), (0.59, 0.0)],
        "npc": {"voxel": 0.045, "tris": 2600},
    },
    # Tractor (zairiq-zairiq-123-pixar-cars-bfdi, CC-BY-4.0): a game model
    # with three LODs in one file (the first is used), one 1024 px atlas,
    # front at -Y. Scaled to 0.82 (a mid-size farm tractor, rear wheels 1.65 m
    # instead of the big original's 2 m). The atlas is cleaned of the maker's
    # marks and recoloured (tractor_texture below).
    "tractor": {
        "src": "assets-src/vehicles/source/tractor_8530.glb",
        "rot": 180.0,
        "scale": 0.82,
        "rules": [
            {"obj": r"(LOD1|LOD2|Emergency_Mask)", "role": "drop"},
            {"obj": r"_Wheel_LOD0", "role": "wheel:keep:tractor"},
            {"obj": r"Car_Body_LOD0", "role": "keep:tractor"},
        ],
        "default": "drop",
        "dissolve_deg": 0.0,
        "texture_fix": {"Mat_Tractor": "tractor_texture"},
        # Its lamps are only painted in the atlas: lenses on top of them (the
        # grille's six headlamps, amber indicators on the cab's front corners,
        # tail lamps and indicators on the rear mudguards), measured on the
        # review renders (review/tractor/front.png, rear.png).
        "surface_lamps": [
            ("lamp:Head:lamp_white", 1, -0.36, 1.29, 0.13, 0.13, "round"),
            ("lamp:Head:lamp_white", 1, -0.17, 1.29, 0.13, 0.13, "round"),
            ("lamp:Head:lamp_white", 1, 0.17, 1.29, 0.13, 0.13, "round"),
            ("lamp:Head:lamp_white", 1, 0.36, 1.29, 0.13, 0.13, "round"),
            ("lamp:Head:lamp_white", 1, -0.2, 1.04, 0.18, 0.11, "box"),
            ("lamp:Head:lamp_white", 1, 0.2, 1.04, 0.18, 0.11, "box"),
            ("lamp:TurnFL:lamp_orange", 1, -0.75, 1.77, 0.08, 0.08, "round"),
            ("lamp:TurnFR:lamp_orange", 1, 0.75, 1.77, 0.08, 0.08, "round"),
            ("lamp:Tail:lamp_red", -1, -0.7, 1.42, 0.16, 0.07, "box"),
            ("lamp:Tail:lamp_red", -1, 0.7, 1.42, 0.16, 0.07, "box"),
            ("lamp:TurnRL:lamp_orange", -1, -0.88, 1.42, 0.1, 0.07, "box"),
            ("lamp:TurnRR:lamp_orange", -1, 0.88, 1.42, 0.1, 0.07, "box"),
        ],
        "budget": {"body": 6000, "lamps": 400, "wheel": 900},
        "plates": [None, (1.0, 0.0)],
        "npc": {"voxel": 0.04, "tris": 2400, "wheels_in_body": True},
    },
}


# Flatbed tow truck (evakuator): the LCT lorry above with its box taken off
# (the cab ends at y = 1.15 m) and a deck, a headboard and a roof beacon
# added. (The downloaded 1967 tow truck, tow_truck_508d.glb, is not used:
# see MANBALAR.md.)
VEHICLES["towtruck"] = dict(VEHICLES["truck"])
VEHICLES["towtruck"]["rules"] = [
    {"obj": r"(Interior|Steering_Wheel|Badges|Numberplate|Reardoor)", "role": "drop"},
    # The box: its walls and its frame behind the cab.
    {"mat": r"Bodymat$", "where": lambda c: c.y < 1.08 and c.z > 0.95, "role": "drop"},
    {"mat": r"UCB_BOTTOM$", "where": lambda c: c.y < 1.08 and c.z > 1.0, "role": "drop"},
] + VEHICLES["truck"]["rules"][1:]
VEHICLES["towtruck"]["add_boxes"] = [
    # Deck (steel), its side rails (paint), the headboard behind the cab, the
    # amber beacon on the roof (its own lamp: TrafficSystem turns it).
    ("metal", (-1.12, -3.35, 0.98), (1.12, 1.02, 1.1)),
    ("paint", (-1.15, -3.35, 0.9), (-1.08, 1.02, 1.16)),
    ("paint", (1.08, -3.35, 0.9), (1.15, 1.02, 1.16)),
    ("paint", (-1.15, -3.4, 0.86), (1.15, -3.33, 1.12)),
    ("trim_black", (-1.05, 0.96, 1.1), (1.05, 1.04, 1.95)),
    ("lamp:Beacon:lamp_orange", (-0.32, 1.7, 2.22), (0.32, 1.9, 2.36)),
]
VEHICLES["towtruck"]["budget"] = {"body": 8000, "lamps": 600, "wheel": 1100}


def _fill(img, x0, y0, x1, y1, colour=None):
    """Paints a rectangle (pixels, top-down) with the median of its border."""
    import numpy as np
    if colour is None:
        ring = np.concatenate([img[y0 - 2, x0:x1], img[y1 + 1, x0:x1], img[y0:y1, x0 - 2], img[y0:y1, x1 + 1]])
        colour = np.median(ring, axis=0)
    img[y0:y1, x0:x1] = colour


def tractor_texture(img):
    """The tractor's atlas (H x W x 4 floats, top-down, sRGB): the model
    number on the bonnet, the maker's lettering on the stripes, the badge in
    the grille and the plate on the cab painted over; the maker's green and
    yellow turned into a red body with grey stripes and wheels."""
    import numpy as np
    _fill(img, 122, 100, 143, 142)          # model number, left side
    _fill(img, 277, 100, 298, 142)          # and right
    _fill(img, 145, 232, 158, 270)          # lettering on the stripes
    _fill(img, 260, 232, 275, 270)
    _fill(img, 268, 398, 283, 472, (0.12, 0.12, 0.12, 1.0))   # plate on the cab
    _fill(img, 448, 538, 480, 568, (0.16, 0.16, 0.16, 1.0))   # grille badge
    r, g, b = img[..., 0].copy(), img[..., 1].copy(), img[..., 2].copy()
    green = (g > r * 1.12) & (g > b * 1.12)
    yellow = (r > 0.45) & (g > 0.45) & (b < 0.6 * np.minimum(r, g))
    out = img.copy()
    # Green -> red, the shading kept (the green channel carries it).
    out[..., 0] = np.where(green, np.clip(g * 1.25, 0, 1), r)
    out[..., 1] = np.where(green, g * 0.22, out[..., 1])
    out[..., 2] = np.where(green, g * 0.2, out[..., 2])
    lum = 0.3 * r + 0.59 * g + 0.11 * b
    for c in range(3):
        out[..., c] = np.where(yellow, np.clip(lum * 0.95, 0, 1), out[..., c])
    img[...] = out
