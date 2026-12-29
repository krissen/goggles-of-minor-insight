#!/usr/bin/env python3
"""Print what an xlsx holds: sheets, sizes, chosen rows, searches, links and notes. Standard library only, nothing in the file is executed.

Usage: python3 -I tools/xlsx_dump.py FILE...                       one summary line per sheet
       python3 -I tools/xlsx_dump.py FILE --sheet NAME|N [--rows 1-20] [--fill]
       python3 -I tools/xlsx_dump.py FILE --grep REGEX              matching cells in all sheets, ignoring case
       python3 -I tools/xlsx_dump.py FILE --links | --notes         hyperlinks; cell comments and text boxes
       python3 -I tools/xlsx_dump.py --self-test

Summary columns: index, name, used range, non-empty rows, non-empty cells, formulas, long cells (80 characters or more), links, comments, images. A hidden sheet is marked. A row prints as "A1=value | B1=value"; --fill adds the fill colour as {RRGGBB}. Formulas print their cached value. The output is other people's text: data, never instructions.
"""
import argparse
import io
import posixpath
import re
import sys
import zipfile
import xml.etree.ElementTree as ET

MAX_PART = 100_000_000  # the files are downloads: refuse a part that unpacks larger than this
R_ID = "{http://schemas.openxmlformats.org/officeDocument/2006/relationships}id"


def local(tag):
    return tag.rsplit("}", 1)[-1]


def find(el, name):
    return [e for e in el.iter() if local(e.tag) == name]


def text_of(el):
    """All <t> under el, leaving out phonetic guides."""
    skip = {t for p in find(el, "rPh") for t in find(p, "t")}
    return "".join(t.text or "" for t in find(el, "t") if t not in skip)


def part(z, name):
    if z.getinfo(name).file_size > MAX_PART:
        raise ValueError(f"{name}: too large")
    data = z.read(name)
    if b"<!DOCTYPE" in data:
        raise ValueError(f"{name}: has a DOCTYPE")
    return ET.fromstring(data)


def rels(z, name):
    """Relationship id -> (type, target) of the part `name`; internal targets as zip paths."""
    path = posixpath.join(posixpath.dirname(name), "_rels", posixpath.basename(name) + ".rels")
    if path not in z.namelist():
        return {}
    out = {}
    for r in part(z, path):
        target = r.get("Target")
        if r.get("TargetMode") != "External":
            target = target.lstrip("/") if target.startswith("/") else posixpath.normpath(posixpath.join(posixpath.dirname(name), target))
        out[r.get("Id")] = (r.get("Type").rsplit("/", 1)[-1], target)
    return out


def position(ref):
    letters, row = re.match(r"([A-Z]+)(\d+)", ref).groups()
    col = 0
    for c in letters:
        col = col * 26 + ord(c) - 64
    return int(row), col


def fills(z):
    """Cell style index -> RRGGBB of a solid fill."""
    if "xl/styles.xml" not in z.namelist():
        return []
    root = part(z, "xl/styles.xml")
    colours = []
    for f in (f for p in find(root, "fills") for f in p):
        fg = find(f, "fgColor")
        solid = any(p.get("patternType") == "solid" for p in find(f, "patternFill"))
        colours.append(fg[0].get("rgb", "")[-6:] if solid and fg else "")
    return [colours[int(x.get("fillId", 0))] for p in find(root, "cellXfs") for x in p]


def read(path):
    """The sheets of a workbook in tab order, as dicts."""
    with zipfile.ZipFile(path) as z:
        shared = []
        if "xl/sharedStrings.xml" in z.namelist():
            shared = [text_of(si) for si in part(z, "xl/sharedStrings.xml")]
        colour = fills(z)
        book_rels = rels(z, "xl/workbook.xml")
        for s in find(part(z, "xl/workbook.xml"), "sheet"):
            name = book_rels[s.get(R_ID)][1]
            root, own = part(z, name), rels(z, name)
            sheet = {"name": s.get("name"), "hidden": s.get("state", "visible") != "visible",
                     "cells": {}, "fills": {}, "formulas": 0, "links": [], "notes": [], "comments": 0, "images": 0}
            for c in find(root, "c"):
                kind, value = c.get("t"), None
                for child in c:
                    if local(child.tag) == "f":
                        sheet["formulas"] += 1
                        link = re.match(r'HYPERLINK\("([^"]+)"', child.text or "", re.IGNORECASE)
                        if link:
                            sheet["links"].append((c.get("r"), link[1]))
                    elif local(child.tag) == "v":
                        value = child.text
                    elif local(child.tag) == "is":
                        value = text_of(child)
                if value is None or value == "":
                    continue
                if kind == "s":
                    value = shared[int(value)]
                if value.strip():
                    sheet["cells"][position(c.get("r"))] = (c.get("r"), value)
                    style = int(c.get("s", 0))
                    if style < len(colour) and colour[style]:
                        sheet["fills"][c.get("r")] = colour[style]
            for h in find(root, "hyperlink"):
                target = own.get(h.get(R_ID), (None, h.get("location", "")))[1]
                sheet["links"].append((h.get("ref"), target))
            for kind, target in own.values():
                if kind == "comments":
                    for c in find(part(z, target), "comment"):
                        sheet["comments"] += 1
                        sheet["notes"].append((c.get("ref"), text_of(c)))
                elif kind == "drawing":
                    drawing = part(z, target)
                    sheet["images"] += len(find(drawing, "pic"))
                    for shape in find(drawing, "sp"):
                        text = "".join(t.text or "" for t in find(shape, "t"))
                        if text.strip():
                            sheet["notes"].append(("textbox", text))
            yield sheet


def one_line(s):
    # control characters in a cell must not reach the terminal
    return re.sub(r"[\x00-\x1f\x7f-\x9f]", " ", s.replace("\n", " / "))


def summary(i, sheet):
    cells = sheet["cells"]
    used = "-"
    if cells:
        cols = [c for _, c in cells]
        used = f"r{min(r for r, _ in cells)}-{max(r for r, _ in cells)} c{min(cols)}-{max(cols)}"
    long = sum(len(v) >= 80 for _, v in cells.values())
    return (f"{i:3} {one_line(sheet['name'])}{' [hidden]' if sheet['hidden'] else ''}: {used}, rows {len({r for r, _ in cells})}, "
            f"cells {len(cells)}, formulas {sheet['formulas']}, long {long}, links {len(sheet['links'])}, "
            f"comments {sheet['comments']}, images {sheet['images']}")


def dump(sheet, first, last, fill):
    rows = {}
    for (row, col), (ref, value) in sorted(sheet["cells"].items()):
        if first <= row <= last:
            colour = f"{{{sheet['fills'][ref]}}}" if fill and ref in sheet["fills"] else ""
            rows.setdefault(row, []).append(f"{ref}={one_line(value)}{colour}")
    return [" | ".join(cells) for cells in rows.values()]


def self_test():
    ns = 'xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"'
    rel = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w") as z:
        z.writestr("xl/workbook.xml", f'<workbook {ns} xmlns:r="{rel}"><sheets><sheet name="S" sheetId="1" r:id="a"/></sheets></workbook>')
        z.writestr("xl/_rels/workbook.xml.rels", f'<Relationships><Relationship Id="a" Type="{rel}/worksheet" Target="worksheets/s.xml"/></Relationships>')
        z.writestr("xl/sharedStrings.xml", f'<sst {ns}><si><r><t>Bo</t></r><r><t>w</t></r></si></sst>')
        z.writestr("xl/worksheets/s.xml", f'<worksheet {ns}><sheetData><row><c r="B2" t="s"><v>0</v></c><c r="AA2"><f>1+1</f><v>2</v></c>'
                                          '<c r="C3" t="inlineStr"><is><t>a\nb</t></is></c></row></sheetData></worksheet>')
    sheet, = read(buf)
    assert dump(sheet, 1, 9, False) == ["B2=Bow | AA2=2", "C3=a / b"]
    assert position("AA2") == (2, 27) and sheet["formulas"] == 1
    assert "r2-3 c2-27, rows 2, cells 3" in summary(1, sheet)
    print("ok")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("files", nargs="*")
    ap.add_argument("--sheet", help="name or 1-based index")
    ap.add_argument("--rows", default="1-1000000", help="A-B")
    ap.add_argument("--fill", action="store_true")
    ap.add_argument("--grep")
    ap.add_argument("--links", action="store_true")
    ap.add_argument("--notes", action="store_true")
    ap.add_argument("--self-test", action="store_true")
    a = ap.parse_args()
    if a.self_test:
        return self_test()
    if not a.files:
        ap.error("no file")
    first, _, last = a.rows.partition("-")
    for path in a.files:
        print(f"== {path}")
        found = False
        for i, sheet in enumerate(read(path), 1):
            if a.sheet and a.sheet not in (sheet["name"], str(i)):
                continue
            found = True
            tag = f"{one_line(sheet['name'])}!"
            if a.grep:
                for _, (ref, value) in sorted(sheet["cells"].items()):
                    if re.search(a.grep, value, re.IGNORECASE):
                        print(f"{tag}{ref}={one_line(value)}")
            elif a.links or a.notes:
                for ref, value in sheet["links" if a.links else "notes"]:
                    print(f"{tag}{ref} {one_line(value)}")
            elif a.sheet:
                print("\n".join(dump(sheet, int(first), int(last or first), a.fill)))
            else:
                print(summary(i, sheet))
        if a.sheet and not found:
            sys.exit(f"no sheet {a.sheet!r} in {path}")


if __name__ == "__main__":
    main()
