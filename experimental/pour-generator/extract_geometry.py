"""Read-only DipTrace PCB geometry inventory; native coordinates and units."""
import argparse
import json
import xml.etree.ElementTree as ET
from pathlib import Path


def point(element):
    result = {"x": float(element.attrib["X"]), "y": float(element.attrib["Y"])}
    for key in ("Arc", "Lay", "Width"):
        if key in element.attrib:
            result[key.lower()] = element.attrib[key]
    return result


def extract(path):
    root = ET.parse(path).getroot()
    board = root.find("Board")
    if root.get("Type") != "DipTrace-PCB" or board is None:
        raise ValueError("Expected DipTrace PCB XML")
    nets = []
    for net in board.findall("Nets/Net"):
        nets.append({
            "id": net.attrib["Id"],
            "name": net.findtext("Name"),
            "pads": [dict(p.attrib) for p in net.findall("Pads/Item")],
            "traces": [{"id": t.attrib["Id"], "attributes": dict(t.attrib),
                        "points": [point(p) for p in t.findall("Points/Point")]}
                       for t in net.findall("Traces/Trace")],
        })
    return {
        "units": root.attrib["Units"],
        "version": root.get("Version"),
        "outline": [point(p) for p in board.findall("BoardOutline/Points/Point")],
        "nets": nets,
        "components": [{"placement": dict(c.attrib),
                        "pads": [dict(p.attrib) for p in c.findall("Pads/Pad")]}
                       for c in board.findall("Components/Component")],
        "keepouts": [{"attributes": dict(s.attrib),
                      "points": [point(p) for p in s.findall("Points/Point")]}
                     for s in board.findall("Shapes/Shape")
                     if "Keepout" in s.get("Layer", "")],
        "pours": [{"attributes": dict(p.attrib),
                   "points": [point(v) for v in p.findall("Points/Point")]}
                  for p in board.findall("CopperPours/CopperPour")],
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("input", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    if args.input.resolve() == args.output.resolve():
        parser.error("Input and output must differ")
    data = extract(args.input)
    with args.output.open("x", encoding="utf-8") as stream:
        json.dump(data, stream, indent=2)
    print("Nets:", len(data["nets"]), "Traces:",
          sum(len(n["traces"]) for n in data["nets"]),
          "Pours:", len(data["pours"]))


if __name__ == "__main__":
    main()
