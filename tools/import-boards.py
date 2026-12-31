#!/usr/bin/env python3
"""Build crates/omen-core/src/boards.json from OMEN Space's board database.

    tools/import-boards.py path/to/omen-space/src/omen-space-daemon/src/boards.json

OMEN Space (github.com/omenspace/omen-space, GPL-3.0) keeps the per-model
capability list; this keeps the fields OMEN Control uses, drops desktops, and
adds OMEN Control's own support level:

  tested     - confirmed working with OMEN Control (TESTED below)
  supported  - on OMEN Space's supported list ("verified_boards"), whose
               driver OMEN Control's is based on: expected to work
  listed     - in the database but not on that list
"""
import json
import re
import sys

# Boards confirmed working with OMEN Control: product id -> who/when.
TESTED = {
    "8A44": "OMEN 16-n0123ax, Dec 2026 (maintainer's laptop)",
}

src = json.load(open(sys.argv[1]))
verified = {b.upper() for b in src.get("verified_boards", [])}
out = []
for m in src["models"]:
    pid = m["product_id"].upper()
    if not re.fullmatch(r"[0-9A-F]{4}", pid) or m.get("family") == "Desktop":
        continue
    if m.get("has_per_key_rgb"):
        rgb = "per-key"
    elif m.get("has_four_zone_rgb"):
        rgb = "four-zone"
    elif m.get("has_keyboard_backlight"):
        rgb = "single"
    else:
        rgb = "none"
    status = "tested" if pid in TESTED else "supported" if pid in verified else "listed"
    out.append({
        "id": pid,
        "model": m["model_name"],
        "year": m.get("model_year"),
        "family": m.get("family", ""),
        "fans": m.get("fan_zone_count", 0),
        "independent_fans": bool(m.get("supports_independent_fan_curves")),
        "mux": bool(m.get("has_mux_switch")),
        "advanced_optimus": bool(m.get("supports_advanced_optimus")),
        "gpu_power_boost": bool(m.get("supports_gpu_power_boost")),
        "rgb": rgb,
        "lightbar": bool(m.get("has_light_bar")),
        "battery_care": bool(m.get("supports_battery_care")),
        "status": status,
        "tested_note": TESTED.get(pid),
    })
out.sort(key=lambda b: (b["family"], b["year"] or 0, b["id"]))
dest = "crates/omen-core/src/boards.json"
with open(dest, "w") as f:
    json.dump({"source": "OMEN Space boards.json (GPL-3.0), imported by tools/import-boards.py",
               "boards": out}, f, indent=1)
    f.write("\n")
print(f"{len(out)} boards -> {dest}: "
      + ", ".join(f"{s} {sum(b['status'] == s for b in out)}" for s in ("tested", "supported", "listed")))
