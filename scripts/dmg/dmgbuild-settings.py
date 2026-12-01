# dmgbuild settings for PokeNotch.dmg (used by scripts/make-dmg.sh).
# The window is 640 x 400 with scripts/dmg/background.tiff (1x + 2x): the app on
# the left pad, Applications on the right, and the "can't verify" note at the
# bottom. Run:  dmgbuild -s scripts/dmg/dmgbuild-settings.py -D app=<PokeNotch.app> \
#                 -D background=scripts/dmg/background.tiff PokeNotch out.dmg
import os.path

app = defines["app"]
appname = os.path.basename(app)

format = "UDZO"
filesystem = "HFS+"
size = None

files = [app]
symlinks = {"Applications": "/Applications"}

# The volume shows the app's icon in Finder's sidebar and on the desktop.
_icns = os.path.join(app, "Contents", "Resources", "PokeNotch-logo.icns")
if os.path.exists(_icns):
    icon = _icns

background = defines.get("background", "builtin-arrow")
window_rect = ((200, 140), (640, 400))
default_view = "icon-view"
show_status_bar = False
show_tab_view = False
show_toolbar = False
show_pathbar = False
show_sidebar = False
show_icon_preview = False
include_icon_view_settings = True
icon_size = 112
text_size = 13
arrange_by = None
icon_locations = {
    appname: (170, 186),
    "Applications": (470, 186),
}
