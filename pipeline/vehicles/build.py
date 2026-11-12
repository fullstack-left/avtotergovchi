"""Builds the traffic vehicles end to end (Blender, headless).

    py pipeline/vehicles/build.py [id ...]          # default: every vehicle in vehicle_specs.py

Per vehicle:
  1. build_vehicle.py -> game/assets/cars/<id>/<id>.glb (the full traffic model)
     + assets-src/vehicles/work/<id>.json (numbers for Car.MODELS)
     + assets-src/vehicles/review/<id>/sheet.png (previews: plates in blue)
  2. build_npc.py --npc -> game/assets/cars/lod/<id>_npc.glb (far model)
  3. build_lod.py -> game/assets/cars/lod/<id>_lod.glb (shadow caster)
Then in game/: `godot --headless --path . --import`.
"""
import importlib.util
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
BLENDER = os.environ.get("BLENDER", r"C:/Program Files/Blender Foundation/Blender 5.1/blender.exe")

spec = importlib.util.spec_from_file_location("vehicle_specs", os.path.join(HERE, "vehicle_specs.py"))
specs = importlib.util.module_from_spec(spec)
spec.loader.exec_module(specs)


def blender(script, *args):
    cmd = [BLENDER, "-b", "--python-exit-code", "1", "--python", os.path.join(HERE, script), "--", *args]
    r = subprocess.run(cmd, cwd=ROOT, capture_output=True, text=True, encoding="utf-8", errors="replace")
    if r.returncode != 0:
        # Blender now and then dies on a big remesh: once more before giving up.
        r = subprocess.run(cmd, cwd=ROOT, capture_output=True, text=True, encoding="utf-8", errors="replace")
    keep = ("SOURCE", "SCALE", "BODY", "LAMPS", "WHEEL", "TOTAL", "SPEC", "PLATE", "STRAY", "REMESH", "TEXTURE", "PARKED", "NPC", "LOD",
            "Traceback", "Error", "  File")
    for line in r.stdout.splitlines() + r.stderr.splitlines():
        if line.startswith(keep):
            print("   ", line[:400])
    if r.returncode != 0:
        sys.exit(f"{script} failed for {args}")


ids = sys.argv[1:] or list(specs.VEHICLES)
for vid in ids:
    cfg = specs.VEHICLES[vid]
    print(f"== {vid}")
    blender("build_vehicle.py", vid)
    full = os.path.join(ROOT, "game", "assets", "cars", vid, vid + ".glb")
    lod_dir = os.path.join(ROOT, "game", "assets", "cars", "lod")
    npc = cfg.get("npc", {})
    args = [full, os.path.join(lod_dir, vid + "_npc.glb"), str(npc.get("tris", 2400)), str(npc.get("voxel", 0.035)),
            "--npc"]
    if npc.get("wheels_in_body"):
        args.append("--wheels-in-body")
    if npc.get("no_remesh"):
        args.append("--no-remesh")
    blender("build_npc.py", *args)
    blender("build_lod.py", full, os.path.join(lod_dir, vid + "_lod.glb"), str(cfg.get("lod_tris", 1500)))
    subprocess.run([sys.executable, "-I", os.path.join(HERE, "review_sheet.py"), vid], check=True)
