#!/usr/bin/env python3
"""Fetches CC0 (Public Domain) assets from Poly Haven API and KayKit's official GitHub repos:
  - 6 scanned 1K PBR terrain texture sets (albedo, normal, rough)
  - 2 character detail PBR sets (leather, fabric)
  - 2 1K HDRI skyboxes (altrieds_sky.hdr, quarry_sky.hdr)
  - 2 scanned Poly Haven 1K glTF boulders (boulder_01, namaqualand_boulder_02)
  - Cherry-picked KayKit Dungeon Remastered & Adventures Character GLBs + textures
"""
from __future__ import annotations

import json
import os
import urllib.request
from concurrent.futures import ThreadPoolExecutor

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
HEADERS = {"User-Agent": "ArtificerQuest/1.0"}


def fetch_json(url: str) -> dict:
    req = urllib.request.Request(url, headers=HEADERS)
    with urllib.request.urlopen(req, timeout=25) as r:
        return json.loads(r.read().decode("utf-8"))


def download_file(url: str, dest: str) -> tuple[str, int]:
    os.makedirs(os.path.dirname(dest), exist_ok=True)
    if os.path.exists(dest) and os.path.getsize(dest) > 512:
        return (dest, os.path.getsize(dest))
    req = urllib.request.Request(url, headers=HEADERS)
    try:
        with urllib.request.urlopen(req, timeout=45) as r:
            data = r.read()
    except Exception as ex:
        raise RuntimeError(f"Failed downloading {url}: {ex}") from ex
    if len(data) < 64:
        raise RuntimeError(f"Empty download from {url}")
    with open(dest, "wb") as f:
        f.write(data)
    return (dest, len(data))


def queue_polyhaven(tasks: list[tuple[str, str]]) -> None:
    tex_map = {
        "flagstone": "monastery_stone_floor",
        "slate_ground": "cobblestone_02",
        "cliff_rock": "cliff_side",
        "moss_terrace": "aerial_grass_rock",
        "timber_wood": "brown_planks_05",
        "basin_obsidian": "dark_rock",
    }
    terrain_dir = os.path.join(ROOT, "assets", "textures", "terrain")
    for local_name, ph_id in tex_map.items():
        info = fetch_json(f"https://api.polyhaven.com/files/{ph_id}")
        tasks.append((info["Diffuse"]["1k"]["jpg"]["url"], os.path.join(terrain_dir, f"{local_name}_albedo.jpg")))
        tasks.append((info["nor_gl"]["1k"]["jpg"]["url"], os.path.join(terrain_dir, f"{local_name}_normal.jpg")))
        tasks.append((info["Rough"]["1k"]["jpg"]["url"], os.path.join(terrain_dir, f"{local_name}_rough.jpg")))

    char_dir = os.path.join(ROOT, "assets", "textures", "character")
    leather = fetch_json("https://api.polyhaven.com/files/brown_leather")
    tasks.append((leather["Diffuse"]["1k"]["jpg"]["url"], os.path.join(char_dir, "leather_albedo.jpg")))
    tasks.append((leather["nor_gl"]["1k"]["jpg"]["url"], os.path.join(char_dir, "leather_normal.jpg")))
    tasks.append((leather["Rough"]["1k"]["jpg"]["url"], os.path.join(char_dir, "leather_rough.jpg")))

    fabric = fetch_json("https://api.polyhaven.com/files/crepe_satin")
    tasks.append((fabric["nor_gl"]["1k"]["jpg"]["url"], os.path.join(char_dir, "fabric_normal.jpg")))
    tasks.append((fabric["Rough"]["1k"]["jpg"]["url"], os.path.join(char_dir, "fabric_rough.jpg")))

    hdri_dir = os.path.join(ROOT, "assets", "textures", "hdri")
    for out_name, ph_id in [("altrieds_sky.hdr", "alps_field"), ("quarry_sky.hdr", "drackenstein_quarry_puresky")]:
        h = fetch_json(f"https://api.polyhaven.com/files/{ph_id}")
        tasks.append((h["hdri"]["1k"]["hdr"]["url"], os.path.join(hdri_dir, out_name)))

    ph_models_dir = os.path.join(ROOT, "assets", "models", "polyhaven")
    for mid in ["boulder_01", "namaqualand_boulder_02"]:
        m = fetch_json(f"https://api.polyhaven.com/files/{mid}")
        gltf_entry = m["gltf"]["1k"]["gltf"]
        mdir = os.path.join(ph_models_dir, mid)
        tasks.append((gltf_entry["url"], os.path.join(mdir, f"{mid}.gltf")))
        for rel_path, inc in gltf_entry.get("include", {}).items():
            tasks.append((inc["url"], os.path.join(mdir, rel_path)))


def queue_kaykit(tasks: list[tuple[str, str]]) -> None:
    d_root = "https://raw.githubusercontent.com/KayKit-Game-Assets/KayKit-Dungeon-Remastered-1.0/main/addons/kaykit_dungeon_remastered/Assets/"
    d_base = d_root + "gltf/"
    d_dir = os.path.join(ROOT, "assets", "models", "kaykit_dungeon")
    tasks.append((d_root + "texture/dungeon_texture.png", os.path.join(d_dir, "dungeon_texture.png")))
    d_files = [
        "pillar_decorated.gltf.glb",
        "pillar.gltf.glb",
        "column.gltf.glb",
        "chest_gold.glb",
        "chest.glb",
        "crates_stacked.gltf.glb",
        "barrel_large_decorated.gltf.glb",
        "barrel_small_stack.gltf.glb",
        "keg_decorated.gltf.glb",
        "torch_lit.gltf.glb",
        "rubble_large.gltf.glb",
        "rubble_half.gltf.glb",
        "barrier.gltf.glb",
        "barrier_column.gltf.glb",
        "wall_arched.gltf.glb",
        "wall_doorway.glb",
        "wall_broken.gltf.glb",
        "table_long_tablecloth_decorated_A.gltf.glb",
        "table_medium_decorated_A.gltf.glb",
        "shelf_large.gltf.glb",
        "banner_patternA_yellow.gltf.glb",
        "banner_patternA_red.gltf.glb",
        "banner_shield_blue.gltf.glb",
        "coin_stack_large.gltf.glb",
        "sword_shield_gold.gltf.glb",
    ]
    for fn in d_files:
        tasks.append((d_base + fn, os.path.join(d_dir, fn)))

    c_base = "https://raw.githubusercontent.com/KayKit-Game-Assets/KayKit-Character-Pack-Adventures-1.0/main/addons/kaykit_character_pack_adventures/Characters/gltf/"
    c_dir = os.path.join(ROOT, "assets", "models", "kaykit_chars")
    c_files = [
        "Rogue_Hooded.glb",
        "Rogue.glb",
        "Barbarian.glb",
        "Knight.glb",
        "Mage.glb",
        "rogue_texture.png",
        "barbarian_texture.png",
        "knight_texture.png",
        "mage_texture.png",
    ]
    for fn in c_files:
        tasks.append((c_base + fn, os.path.join(c_dir, fn)))


def main() -> None:
    tasks: list[tuple[str, str]] = []
    print("Querying Poly Haven & KayKit manifests...")
    queue_polyhaven(tasks)
    queue_kaykit(tasks)
    print(f"Downloading {len(tasks)} CC0 assets concurrently...")

    with ThreadPoolExecutor(max_workers=8) as pool:
        results = list(pool.map(lambda t: download_file(t[0], t[1]), tasks))

    total_kb = sum(sz for _, sz in results) / 1024.0
    print(f"Verified {len(results)} files ({total_kb:.1f} KB total)!")


if __name__ == "__main__":
    main()
