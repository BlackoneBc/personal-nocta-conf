#!/usr/bin/env python3
import logging
import os
from pathlib import Path
import re
import subprocess
import sys
import time


logging.basicConfig(
    level=logging.INFO,
    format="%(levelname)s: %(message)s",
    stream=sys.stderr,
)


def monitor_name(edid_hex: str) -> str:
    try:
        edid = bytes.fromhex(edid_hex)
    except ValueError:
        return ""

    manufacturer = ""
    if len(edid) >= 10:
        code = edid[8] << 8 | edid[9]
        manufacturer = "".join(
            chr(value + 64)
            for value in ((code >> 10) & 0x1F, (code >> 5) & 0x1F, code & 0x1F)
            if value
        )

    for offset in (54, 72, 90, 108):
        descriptor = edid[offset : offset + 18]
        if len(descriptor) == 18 and descriptor[:5] == b"\x00\x00\x00\xfc\x00":
            name = descriptor[5:18].decode("ascii", errors="ignore").strip(" \n\x00")
            return f"LG {name}" if manufacturer == "GSM" else name
    return "LG" if manufacturer == "GSM" else ""


def connected_outputs(output: str) -> list[tuple[str, str]]:
    outputs: list[tuple[str, str]] = []
    current_name = ""
    current_edid: list[str] = []
    reading_edid = False

    def save_current() -> None:
        if current_name:
            outputs.append((current_name, monitor_name("".join(current_edid))))

    for line in output.splitlines():
        match = re.match(r"^(\S+) connected(?:\s|$)", line)
        if match:
            save_current()
            current_name = match.group(1)
            current_edid = []
            reading_edid = False
            continue
        if re.match(r"^\S+ disconnected(?:\s|$)", line):
            save_current()
            current_name = ""
            current_edid = []
            reading_edid = False
            continue
        if not current_name:
            continue
        stripped = line.strip()
        if stripped == "EDID:":
            reading_edid = True
        elif reading_edid and re.fullmatch(r"[0-9a-fA-F]{32}", stripped):
            current_edid.append(stripped)
        elif reading_edid:
            reading_edid = False

    save_current()
    return outputs


def sysfs_outputs() -> list[tuple[str, str]]:
    outputs: list[tuple[str, str]] = []
    for status_path in Path("/sys/class/drm").glob("card*-*/status"):
        try:
            if status_path.read_text().strip() != "connected":
                continue
            connector = status_path.parent.name.split("-", 1)[1]
            edid_path = status_path.parent / "edid"
            edid_hex = edid_path.read_bytes().hex() if edid_path.exists() else ""
            model = monitor_name(edid_hex)
            outputs.append((connector, model))
        except (OSError, ValueError):
            continue
    return outputs


def apply_layout(lg_output: str, all_outputs: list[str]) -> int:
    for name in all_outputs:
        if name != lg_output:
            subprocess.run(["xrandr", "--output", name, "--off"], check=True)

    for args in (
        ["--mode", "2560x1440", "--rate", "179.90"],
        ["--mode", "2560x1440"],
        ["--auto"],
    ):
        try:
            subprocess.run(
                ["xrandr", "--output", lg_output, "--primary", *args],
                check=True,
            )
            break
        except subprocess.CalledProcessError:
            continue
    else:
        logging.error("Could not activate %s at any supported mode.", lg_output)
        return 0

    logging.info("Enabled %s as the only SDDM display.", lg_output)
    return 0


def main() -> int:
    try:
        handler = logging.FileHandler("/var/log/sddm-display-setup.log")
        handler.setFormatter(logging.Formatter("%(asctime)s %(levelname)s: %(message)s"))
        logging.getLogger().addHandler(handler)
    except OSError:
        pass

    for _ in range(10):
        sysfs = sysfs_outputs()
        if sysfs:
            break
        time.sleep(0.25)
    else:
        logging.warning("No DRM monitor outputs appeared; leaving the display layout unchanged.")
        return 0

    lg_outputs = [name for name, model in sysfs if "LG" in model.upper()]
    if len(lg_outputs) == 1:
        logging.info("Identified LG monitor on %s.", lg_outputs[0])
        return apply_layout(lg_outputs[0], [name for name, _ in sysfs])

    try:
        for _ in range(10):
            result = subprocess.run(
                ["xrandr", "--query", "--props"],
                check=True,
                capture_output=True,
                text=True,
            )
            outputs = connected_outputs(result.stdout)
            lg_outputs = [name for name, model in outputs if "LG" in model.upper()]
            if len(lg_outputs) == 1:
                break
            time.sleep(0.25)
    except (OSError, subprocess.CalledProcessError) as error:
        logging.error("Could not inspect X11 monitor outputs: %s", error)
        return 0

    if len(lg_outputs) != 1:
        logging.warning(
            "Expected exactly one LG display from EDID, found %d; leaving outputs unchanged.",
            len(lg_outputs),
        )
        return 0

    return apply_layout(lg_outputs[0], [name for name, _ in outputs])


if __name__ == "__main__":
    raise SystemExit(main())
