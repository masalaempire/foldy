"""Settings run by dmgbuild with the project root as the current directory."""
from pathlib import Path

app = Path("dist/Foldy.app").resolve()
format = "UDZO"
filesystem = "HFS+"
files = [str(app)]
symlinks = {"Applications": "/Applications"}
icon = str(app / "Contents/Resources/Foldy.icns")
background = str(Path(".build/dmg/paper.png").resolve())
window_rect = ((180, 130), (700, 424))
icon_locations = {"Foldy.app": (166, 217), "Applications": (534, 217)}
icon_size = 124
text_size = 14
default_view = "icon-view"
# Keep the signed bundle pristine. FinderInfo changes would invalidate its signature.
hide_extensions = []
