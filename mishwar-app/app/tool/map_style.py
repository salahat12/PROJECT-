"""Builds assets/map/mishwar.json: the OpenFreeMap "liberty" style in Mishwar's colours with Arabic names.

Run it again when OpenFreeMap changes its style or when the colours change:  python3 tool/map_style.py
Source: https://tiles.openfreemap.org/styles/liberty (OpenMapTiles schema, OpenStreetMap data).
"""
import json
import re
import urllib.request
from pathlib import Path

SOURCE = "https://tiles.openfreemap.org/styles/liberty"
OUT = Path(__file__).parent.parent / "assets/map/mishwar.json"

# Arabic name first, then the local name. A name in Hebrew letters (they sort between these two characters) is
# written in Latin letters instead.
IS_HEBREW = ["all", [">=", ["coalesce", ["get", "name"], ""], "\u0590"],
             ["<", ["coalesce", ["get", "name"], ""], "\u0600"]]
NAME = ["coalesce", ["get", "name:ar"],
        ["case", IS_HEBREW, ["coalesce", ["get", "name:en"], ["get", "name:latin"], ""], ["get", "name"]],
        ["get", "name:latin"]]

# Not needed at street level in the service area, or noise on a ride map.
DROP = re.compile(r"natural_earth|building-3d|_hatching|shield_us|shield-us|landcover_ice|aeroway|road_area_pattern")
COLOURS = [  # first match wins: layer id, paint property, colour
    (r"^background", "background-color", "#EDEFE9"),
    (r"^landuse_residential", "fill-color", "#E8EBE3"),
    (r"^park$|landcover_grass|landcover_wood", "fill-color", "#CFE0CB"),
    (r"^park_outline", "line-color", "#BFD4BB"),
    (r"landuse_cemetery|landuse_pitch|landuse_track", "fill-color", "#DCE5D3"),
    (r"landuse_hospital", "fill-color", "#F3DEDA"),
    (r"landuse_school", "fill-color", "#E9E6CF"),
    (r"^water$", "fill-color", "#BFD8E2"),
    (r"^waterway_(tunnel|river|other)", "line-color", "#BFD8E2"),
    (r"^building$", "fill-color", "#DDE0D7"),
    (r"(motorway|trunk|primary)\w*_casing", "line-color", "#D8B33C"),
    (r"(secondary|tertiary|link)\w*_casing", "line-color", "#D9CFA6"),
    (r"_casing$", "line-color", "#CDD2C8"),
    (r"(motorway|trunk|primary)", "line-color", "#FBE08A"),
    (r"(secondary|tertiary|_link)", "line-color", "#FFF4CC"),
]


def main() -> None:
    request = urllib.request.Request(SOURCE, headers={"User-Agent": "MishwarStudentProject/1.0"})
    style = json.load(urllib.request.urlopen(request, timeout=30))
    style["name"] = "Mishwar"
    style["sources"].pop("ne2_shaded", None)
    style["layers"] = [layer for layer in style["layers"] if not DROP.search(layer["id"])]
    for layer in style["layers"]:
        paint, layout = layer.setdefault("paint", {}), layer.get("layout", {})
        for pattern, prop, colour in COLOURS:
            if prop.split("-")[0] in (layer["type"], layer["type"][:4]) and re.search(pattern, layer["id"]):
                paint[prop] = colour
                break
        if "text-field" in layout and "name" in json.dumps(layout["text-field"]):
            layout["text-field"] = NAME
            paint.update({"text-color": "#15241C" if layer["id"].startswith("label_") else "#46544B",
                          "text-halo-color": "#FFFFFF", "text-halo-width": 1.4})
            if "Italic" in json.dumps(layout.get("text-font", "")):
                layout["text-font"] = ["Noto Sans Regular"]  # Arabic has no italic
            layout.pop("text-letter-spacing", None)  # spacing breaks joined Arabic letters
            layout.pop("text-transform", None)
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(json.dumps(style, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    print(f"{OUT}: {len(style['layers'])} layers, {OUT.stat().st_size // 1024} KB")


if __name__ == "__main__":
    main()
