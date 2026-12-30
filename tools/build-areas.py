"""Generate Wanderlist/Data/Areas.lua: every zone in WoW Forever with its
subzones, and every dungeon and raid.

The game API can name an area but can't list which subzones a zone has, so we
build that list from the client's own tables, exported by wago.tools:

    UiMap            zone maps (Type 3) and their names
    UiMapAssignment  which AreaTable IDs belong to each zone map
    AreaTable        subzones (ParentAreaID points at the zone's area)
    WMOAreaTable     city districts inside buildings (e.g. Trade District)
    GroupFinderActivity  the dungeons and raids the game's group finder lists
    Map              each instance's ID, name and type (InstanceType)

Usage (from the repo root):

    python tools/build-areas.py                  # latest WoW Forever build
    python tools/build-areas.py --build 1.60.1.71542

Rerun after a game patch adds or renames areas.
"""
import argparse
import csv
import io
import json
import os
import re
import urllib.request

PRODUCT = "wowf"  # WoW Forever on wago.tools
BASE = "https://wago.tools"
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "Wanderlist", "Data", "Areas.lua")
ZONE_TYPE = "3"
# Leftover developer entries that never show in game ("Not Used Deadmines",
# "Delete ME"). TEST stays uppercase-only so real names containing "test" survive.
JUNK = re.compile(r"UNUSED|TEST|DEPRECATED|(?i:\bnot used\b|\bunused\b|\bdelete me\b)")

GROUP_FINDER_INSTANCES = {"2", "114"}  # GroupFinderCategoryID: dungeons, raids
# Season of Discovery instances, still in Forever's tables but not in Forever.
NOT_IN_FOREVER = {
    2784,  # Demon Fall Canyon
    2789,  # The Tainted Scar
    2791,  # Storm Cliffs
    2804,  # The Crystal Vale
    2832,  # Nightmare Grove
    2856,  # Scarlet Enclave
    2875,  # Karazhan Crypts
}


def fetch(path):
    request = urllib.request.Request(BASE + path, headers={"User-Agent": "Mozilla/5.0 (Wanderlist addon data build)"})
    with urllib.request.urlopen(request, timeout=120) as response:
        return response.read().decode("utf-8")


def table(name, build):
    return list(csv.DictReader(io.StringIO(fetch(f"/db2/{name}/csv?build={build}"))))


def latest_build():
    builds = json.loads(fetch("/api/builds"))
    return builds[PRODUCT][0]["version"]


def lua_string(text):
    return "'" + text.replace("\\", "\\\\").replace("'", "\\'") + "'"


def name_words(name):
    return set(re.sub(r"[^\w\s]", "", name.lower()).split()) - {"the", "of"}


def build_instances(activities, map_rows, areas):
    """Dungeons and raids: ID, name, kind, the area that names it, other names."""
    maps = {int(row["ID"]): row for row in map_rows}
    instances = {}
    for activity in activities:
        instance_id = int(activity["MapID"])
        listed = activity["GroupFinderCategoryID"] in GROUP_FINDER_INSTANCES
        if not listed or instance_id not in maps or instance_id in NOT_IN_FOREVER:
            continue
        finder_names = instances.setdefault(instance_id, [])
        finder_names.append(activity["FullName_lang"].strip())

    result = []
    for instance_id, finder_names in instances.items():
        row = maps[instance_id]
        map_name = row["MapName_lang"].strip()
        own = [a for a in areas.values() if int(a["ContinentID"]) == instance_id and a["ParentAreaID"] == "0"]
        same_name = [a for a in areas.values() if a["AreaName_lang"].strip() == map_name and a["ParentAreaID"] == "0"]
        candidates = own or same_name
        area = max(
            candidates,
            key=lambda a: (len(name_words(a["AreaName_lang"]) & name_words(map_name)), -int(a["ID"])),
            default=None,
        )
        if area and not name_words(area["AreaName_lang"]) & name_words(map_name):
            area = None
        name = area["AreaName_lang"].strip() if area else map_name
        kind = "raid" if row["InstanceType"] == "2" else "dungeon"
        aliases = [n for n in dict.fromkeys([map_name, *finder_names]) if n.lower() != name.lower()]
        result.append({
            "id": instance_id, "name": name, "kind": kind,
            "areaID": int(area["ID"]) if area else 0, "aliases": aliases,
        })
    return sorted(result, key=lambda i: (i["name"].lower(), i["id"]))


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--build", help="client build, e.g. 1.60.1.71542 (default: latest WoW Forever)")
    build = parser.parse_args().build or latest_build()
    print(f"WoW Forever build {build}")

    maps = table("UiMap", build)
    assignments = table("UiMapAssignment", build)
    areas = {int(row["ID"]): row for row in table("AreaTable", build)}
    wmo_areas = table("WMOAreaTable", build)
    instances = build_instances(table("GroupFinderActivity", build), table("Map", build), areas)

    children = {}
    for area in areas.values():
        children.setdefault(int(area["ParentAreaID"]), []).append(int(area["ID"]))

    def descendants(area_id):
        result, stack = [], list(children.get(area_id, []))
        while stack:
            child = stack.pop()
            result.append(child)
            stack.extend(children.get(child, []))
        return result

    wmo_by_area = {}
    for row in wmo_areas:
        name = row["AreaName_lang"].strip()
        if name:
            wmo_by_area.setdefault(int(row["AreaTableID"]), set()).add(name)

    zones = []
    for ui_map in maps:
        if ui_map["Type"] != ZONE_TYPE:
            continue
        map_id = int(ui_map["ID"])
        zone_name = ui_map["Name_lang"].strip()
        zone_areas = {int(a["AreaID"]) for a in assignments if int(a["UiMapID"]) == map_id and a["AreaID"] != "0"}
        if not zone_areas:
            continue
        subzones = {}  # lowercased name -> (areaID, name)

        def add(area_id, name):
            name = name.strip()
            if not name or JUNK.search(name) or name.lower() == zone_name.lower():
                return
            subzones.setdefault(name.lower(), (area_id, name))

        owned = set(zone_areas)
        for area_id in zone_areas:
            for child in descendants(area_id):
                owned.add(child)
                add(child, areas[child]["AreaName_lang"])
        # Districts and named halls inside city/building models. They have no
        # AreaTable ID of their own, so they keep 0 and match by name.
        for area_id in owned:
            for name in wmo_by_area.get(area_id, ()):
                add(0, name)

        zones.append({
            "mapID": map_id,
            "name": zone_name,
            "subzones": sorted(subzones.values(), key=lambda s: s[1].lower()),
        })

    zones.sort(key=lambda z: (z["name"].lower(), z["mapID"]))
    lines = [
        f"-- Generated by tools/build-areas.py from WoW Forever build {build} (wago.tools). Do not edit.",
        "-- zones[i] = { mapID, name, subzones = { { areaID, name }, ... } }",
        "-- areaID 0 = a district inside a building model (no AreaTable entry; English name only).",
        "-- instances[i] = { instanceID, name, kind, areaID, aliases }: areaID 0 = English name only;",
        "-- aliases = other names to find it by, in English.",
        "local _, ns = ...",
        "ns = ns or {}",
        "ns.AreaData = {",
        f"    build = {lua_string(build)},",
        "    zones = {",
    ]
    total = 0
    for zone in zones:
        lines.append(f"        {{ mapID = {zone['mapID']}, name = {lua_string(zone['name'])}, subzones = {{")
        for area_id, name in zone["subzones"]:
            lines.append(f"            {{ {area_id}, {lua_string(name)} }},")
        lines.append("        } },")
        total += len(zone["subzones"])
    lines += ["    },", "    instances = {"]
    for instance in instances:
        aliases = ", ".join(lua_string(alias) for alias in instance["aliases"])
        lines.append(
            f"        {{ instanceID = {instance['id']}, name = {lua_string(instance['name'])}, "
            f"kind = '{instance['kind']}', areaID = {instance['areaID']}, "
            f"aliases = {{{' ' + aliases + ' ' if aliases else ''}}} }},"
        )
    lines += ["    },", "}", "return ns.AreaData", ""]

    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, "w", encoding="utf-8", newline="\n") as handle:
        handle.write("\n".join(lines))
    print(f"Wrote {len(zones)} zones, {total} subzones, {len(instances)} dungeons and raids to {os.path.relpath(OUT, ROOT)}")


if __name__ == "__main__":
    main()
