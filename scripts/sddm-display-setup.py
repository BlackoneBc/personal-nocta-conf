#!/usr/bin/env python3
import logging
import re
import subprocess
import sys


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


def main() -> int:
    try:
        result = subprocess.run(
            ["xrandr", "--query", "--props"],
            check=True,
            capture_output=True,
            text=True,
        )
    except (OSError, subprocess.CalledProcessError) as error:
        logging.error("Could not inspect X11 monitor outputs: %s", error)
        return 0

    outputs = connected_outputs(result.stdout)
    lg_outputs = [name for name, model in outputs if "LG" in model.upper()]
    if len(lg_outputs) != 1:
        logging.warning(
            "Expected exactly one LG display from EDID, found %d; leaving outputs unchanged.",
            len(lg_outputs),
        )
        return 0

    lg_output = lg_outputs[0]
    for name, _ in outputs:
        if name != lg_output:
            subprocess.run(["xrandr", "--output", name, "--off"], check=True)
    subprocess.run(
        ["xrandr", "--output", lg_output, "--auto", "--primary"],
        check=True,
    )
    logging.info("Enabled %s as the only SDDM display.", lg_output)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
