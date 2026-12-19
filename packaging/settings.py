"""Finder layout, in points, for the Lira disk image."""
import os

app = defines["app"]
format = "UDZO"
filesystem = "HFS+"
files = [app]
symlinks = {"Applications": "/Applications"}
icon = os.path.join(app, "Contents", "Resources", "Lira.icns")
background = defines["background"]
window_rect = ((145, 145), (640, 368))
icon_locations = {"Lira.app": (153, 166), "Applications": (487, 166)}
icon_size = 100
text_size = 14
default_view = "icon-view"
