"""Inspect source GLB and PCM files without editor imports or dependencies."""
import json
import struct
import wave
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
MODELS = """
    cast_trim crew_berry crew_citrus crew_clerk disguise dressing_room
    mart_clerk mart_penguin mart_scanner mart_soda mart_staff mart_toast
    mishap_props mystery_cloud orbit_sneaker picker_hand trench_trio
    prop_alien_hand prop_basket prop_can prop_carton prop_crate prop_flatbox prop_register prop_tree
    snack_can snack_carton snack_flatbox
    grocery_bag grocery_bar grocery_bottle grocery_butter grocery_carton grocery_cereal
    grocery_cheese grocery_cup grocery_glass grocery_jar grocery_jug grocery_noodles
    grocery_pouch grocery_pudding grocery_soda grocery_tea grocery_tin grocery_tub
"""
SHADERS = """
    alien_finish cartoon_paint coat_peephole conveyor_belt ghost_glow grocery_contact grocery_print
    inspect_focus lobby mystery portrait_ink shelf_signal sonar_floor sonar_horizon
    sonar_shell stylized_outline sunbeam toon_cel
"""
TRACKS = "lounge tailor sneak till jury depot orbit pulse chase"
SUIT = {"Overcoat", "BootL", "BootR", "Captain", "CaptainEyes", "Fedora", "Carry", "Wave", "Shopping list"}
PARTS = {
    "mishap_props": {"Melon", "Cooler", "Duck"},
    "cast_trim": {"Trim" + part for part in
                  "Captain Picker Scout Hat Sleeve Heel Clerk Citrus Berry Scanner Soda Toast Penguin".split()},
    "trench_trio": SUIT | {"CaptainBody", "PickerBody", "Picker", "PickerEyes", "ScoutBody", "Scout", "ScoutEyes"},
    "disguise": SUIT,
    "picker_hand": {"Picker", "TrenchSleeve"},
    "orbit_sneaker": {"MintShin", "OrbitSneaker"},
    "dressing_room": {"DressingRoom"},
    "mart_scanner": {"Scanner"},
    "mart_penguin": {"Penguin.001"},
    "mart_soda": {"Soda.001"},
    "mart_toast": {"Toast.003"},
}
for crew in ("clerk", "berry", "citrus"):
    PARTS["crew_" + crew] = {
        crew + "_" + name for name in
        "ArmLeft ArmRight LegLeft LegRight Body Head Eyes Brows Smile Gasp".split()
    }


def sources(folder, suffix, required):
    files = sorted((ROOT / folder).rglob("*." + suffix))
    missing = set(required.split()) - {p.stem for p in files if p.stat().st_size}
    if missing:
        raise ValueError(f"{folder} missing or empty {sorted(missing)}")
    return files


def inspect_model(path):
    data = path.read_bytes()
    magic, version, size, length, chunk = struct.unpack_from("<4sIII4s", data)
    if (magic, version, size, chunk) != (b"glTF", 2, len(data), b"JSON"):
        raise ValueError(f"Invalid GLB header in {path}")
    doc = json.loads(data[20:20 + length])
    meshes = doc["meshes"]
    nodes = [node for node in doc["nodes"] if "mesh" in node]
    parts = {n["name"].removesuffix("_mesh") for n in nodes}
    missing = PARTS.get(path.stem, set()) - parts
    if missing or not meshes or {n["mesh"] for n in nodes} != set(range(len(meshes))):
        raise ValueError(f"{path.name} missing parts {sorted(missing)} or unbound mesh")
    if path.stem in {"disguise", "trench_trio"}:
        pivots = {n["name"] for n in doc["nodes"] if "mesh" not in n}
        if not {"Coat", "ScoutBody", "PickerBody", "CaptainBody", "CaptainEyes"} <= pivots:
            raise ValueError(f"{path.name} missing animation pivots")
    surfaces = vertices = triangles = 0
    for mesh in meshes:
        if not mesh["primitives"]:
            raise ValueError(f"{path.name} empty geometry")
        for primitive in mesh["primitives"]:
            if path.stem in {"cast_trim", "mishap_props"} and "COLOR_0" not in primitive["attributes"]:
                raise ValueError(f"{path.name} missing enamel paint")
            position = doc["accessors"][primitive["attributes"]["POSITION"]]
            indices = doc["accessors"][primitive["indices"]]
            if (position["type"] != "VEC3" or position["count"] < 3
                    or indices["type"] != "SCALAR" or indices["count"] < 3
                    or indices["count"] % 3 or primitive.get("mode", 4) != 4):
                raise ValueError(f"{path.name} invalid triangle geometry")
            surfaces += 1
            vertices += position["count"]
            triangles += indices["count"] // 3
    print(f"GLB {path.name} meshes={len(meshes)} surfaces={surfaces} vertices={vertices}"
          f" triangles={triangles} materials={len(doc.get('materials', []))} parts={','.join(sorted(parts))}")


def main():
    models = sources("assets/models", "glb", MODELS)
    for path in models:
        inspect_model(path)
    tracks = sources("assets/audio/score", "wav", TRACKS)
    for path in tracks:
        with wave.open(str(path), "rb") as audio:
            spec = (audio.getframerate(), audio.getnframes(), audio.getnchannels(), audio.getsampwidth())
            rate, frames, channels, width = spec
            if spec != (24000, 921600, 2, 2) or len(audio.readframes(frames)) != frames * channels * width:
                raise ValueError(f"{path.name} invalid or truncated score {spec}")
            print(f"WAV {path.name} rate={rate} frames={frames} channels={channels} seconds={frames/rate}")
    scenes = sources("scenes", "tscn", "Main MartLevel TrenchcoatRig")
    shaders = sources("shaders", "gdshader", SHADERS)
    print("SCENES", *(p.name for p in scenes))
    print("SHADERS", *(p.name for p in shaders))
    print(f"PASS inventory GLB={len(models)} WAV={len(tracks)} scenes={len(scenes)} shaders={len(shaders)}")


if __name__ == "__main__":
    main()
