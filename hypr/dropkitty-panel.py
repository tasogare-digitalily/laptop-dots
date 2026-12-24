# kitty watcher for the drop-down terminal, loaded by kitty/quick-access-terminal.conf.
#
# Slides it up behind the bar when it closes. Hyprland can't animate this itself: kitty
# drops its picture before it hides, which leaves nothing to animate. So move the panel
# up first, by its top margin, which Hyprland does animate, then hide it.
#
# Also hides kitty's own background, which would fill in the rounded corners of the
# image from dropkitty-bg.sh. The image has the opacity from dropkitty's settings.
import os

import kitty.boss
import kitty.fast_data_types as fdt
from kitty.types import LayerShellConfig

DURATION = 0.55  # seconds, how long Hyprland takes to move it (layersIn in hyprland.lua)
BAR = 48  # extra logical pixels, to clear the bar
IMAGE = os.path.expanduser("~/.cache/dropkitty/background.png")

_hide_or_show = fdt.toggle_os_window_visibility
_apply_options = kitty.boss.apply_options_update
_sliding = {}  # os window id -> (timer, its normal settings)
_hidden = set()


def _stop(wid):
    timer, normal = _sliding.pop(wid)
    fdt.remove_timer(timer)
    return normal


def _slide_up(wid):
    normal = fdt.layer_shell_config_for_os_window(wid)
    size = fdt.get_os_window_size(wid)
    if not normal or not size or normal["edge"] != fdt.GLFW_EDGE_TOP:
        return False
    distance = size["height"] + BAR
    top = normal["requested_top_margin"] - distance
    fdt.set_layer_shell_config(wid, LayerShellConfig(**{**normal, "requested_top_margin": top}))

    def hide(_timer=None):
        _stop(wid)
        _hide_or_show(wid, False)
        fdt.set_layer_shell_config(wid, LayerShellConfig(**normal))

    _sliding[wid] = (fdt.add_timer(hide, DURATION, False), normal)
    return True


def toggle(wid, visible=None, *args, **kwargs):
    if visible is None:
        visible = wid in _hidden
    if visible:
        _hidden.discard(wid)
        if wid in _sliding:  # reopened halfway up
            fdt.set_layer_shell_config(wid, LayerShellConfig(**_stop(wid)))
    elif wid not in _hidden:
        _hidden.add(wid)
        try:
            if _slide_up(wid):
                return True
        except Exception as e:
            print("dropkitty-panel:", e)
    else:
        return True
    return _hide_or_show(wid, visible, *args, **kwargs)


def clear_background():
    if os.path.exists(IMAGE):
        for wid in fdt.get_boss().os_window_map:
            fdt.change_background_opacity(wid, 0.0)


def apply_options():  # a config reload, such as a theme change, resets the opacity
    _apply_options()
    clear_background()


def on_resize(boss, window, data):  # also runs when a window opens
    clear_background()


if not hasattr(fdt, "dropkitty_panel"):
    fdt.dropkitty_panel = True
    kitty.boss.apply_options_update = apply_options
    if os.environ.get("HYPRLAND_INSTANCE_SIGNATURE"):
        fdt.toggle_os_window_visibility = toggle
