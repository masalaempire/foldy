"""Mount without opening Finder, verify the installer and always detach it."""
import os
from pathlib import Path
import subprocess
import sys
import tempfile

from ds_store import DSStore
from mac_alias import Alias
import layout


def run(*args):
    subprocess.run(args, check=True)


def check(condition, message):
    if not condition:
        raise ValueError(message)


image = Path(sys.argv[1]).resolve()
run("hdiutil", "verify", image)
with tempfile.TemporaryDirectory(prefix="FoldyVerification-") as temp:
    mount = Path(temp) / "mounted"
    mount.mkdir()
    run("hdiutil", "attach", "-nobrowse", "-noautoopen", "-readonly",
        "-mountpoint", mount, image)
    try:
        bundle = mount / "Foldy.app"
        check({p.name for p in mount.iterdir() if not p.name.startswith(".")}
              == set(layout.icon_locations), "Unexpected visible files")
        check(os.readlink(mount / "Applications") == "/Applications", "Incorrect destination")
        check(os.access(bundle / "Contents/MacOS/Foldy", os.X_OK), "Missing execute permission")
        check((mount / ".VolumeIcon.icns").read_bytes() == Path(layout.icon).read_bytes(),
              "Volume icon mismatch")
        run("diff", "-qr", layout.app, bundle)
        run("codesign", "--verify", "--deep", "--strict", "--all-architectures",
            "--verbose=2", bundle)
        run("lipo", "-archs", bundle / "Contents/MacOS/Foldy")
        with DSStore.open(str(mount / ".DS_Store"), "r") as store:
            for item, position in layout.icon_locations.items():
                check(store[item]["Iloc"] == position, f"Unexpected position for {item}")
            root = store["."]
            check(root["icvl"][1] == b"icnv", "Not in icon view")
            check(root["bwsp"]["WindowBounds"] == "{{180, 130}, {700, 424}}",
                  "Incorrect window bounds")
            options = root["icvp"]
            check(options["backgroundType"] == 2 and options["iconSize"] == layout.icon_size,
                  "Incorrect background or icon size")
            alias = Alias.from_bytes(options["backgroundImageAlias"])
            check(alias.target.filename == ".background.tiff", "Broken background alias")
            check((mount / alias.target.filename).is_file(), "Missing background")
            run("tiffutil", "-info", mount / alias.target.filename)
            print("Verified Finder layout, icons, background, and application.")
    finally:
        run("hdiutil", "detach", mount)
