"""dmgbuild settings for MacMenu — the drag-and-drop install window.

dmgbuild writes the .DS_Store directly, so this works on a headless CI runner where
create-dmg / Finder AppleScript styling cannot. icon_locations uses a TOP-LEFT
origin and must line up with the arrow drawn into dmg-background.png.
"""

import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

files = [os.path.join(ROOT, "build", "MacMenu.app")]
symlinks = {"Applications": "/Applications"}

icon = os.path.join(ROOT, "Support", "AppIcon.icns")
background = os.path.join(ROOT, "Support", "dmg-background.png")

format = "UDZO"
default_view = "icon-view"
icon_size = 128
text_size = 13

window_rect = ((200, 140), (660, 420))
icon_locations = {
    "MacMenu.app": (165, 240),
    "Applications": (495, 240),
}

show_status_bar = False
show_tab_view = False
show_toolbar = False
show_pathbar = False
show_sidebar = False
arrange_by = None
grid_offset = (0, 0)
label_pos = "bottom"
