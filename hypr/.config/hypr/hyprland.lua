local bindings = {
    ["space"]     = hl.dsp.exec_cmd("fuzzel"),
    ["b"]         = hl.dsp.exec_cmd("zen"),
    ["m"]         = hl.dsp.exec_cmd("spotify --enable-features=UseOzonePlatform --ozone-platform=wayland"),
    ["n"]         = hl.dsp.exec_cmd("obsidian"),
    ["p"]         = hl.dsp.exec_cmd("hyprshot -m region"),
    ["t"]         = hl.dsp.exec_cmd("ghostty"),

    ["u"]         = hl.dsp.exec_cmd("makoctl dismiss --all"),
    ["SHIFT + u"] = hl.dsp.exec_cmd("sh -c 'for _ in $(seq 1 20); do makoctl restore; done'"),

    ["SHIFT + w"] = hl.dsp.exec_cmd("~/.local/bin/waypaper change"),
    ["CTRL + f"] = hl.dsp.exec_cmd("~/.local/bin/fit-float"),

    ["e"]         = hl.dsp.window.fullscreen(),
    ["f"]         = hl.dsp.window.float(),
    ["q"]         = hl.dsp.window.close(),
    ["r"]         = hl.dsp.submap("resize"),

    ["SHIFT + x"] = hl.dsp.exec_cmd("hyprshutdown"),
    ["SHIFT + p"] = hl.dsp.window.pin(),
    ["SHIFT + r"] = hl.dsp.exec_cmd("hyperctl reload"),

    ["h"]         = hl.dsp.focus({ direction = "left" }),
    ["j"]         = hl.dsp.focus({ direction = "down" }),
    ["k"]         = hl.dsp.focus({ direction = "up" }),
    ["l"]         = hl.dsp.focus({ direction = "right" }),

    ["SHIFT + h"] = hl.dsp.window.move({ direction = "left" }),
    ["SHIFT + j"] = hl.dsp.window.move({ direction = "down" }),
    ["SHIFT + k"] = hl.dsp.window.move({ direction = "up" }),
    ["SHIFT + l"] = hl.dsp.window.move({ direction = "right" }),
}

for i = 1, 9 do
    bindings[tostring(i)] = hl.dsp.focus({ workspace = tostring(i) })
    bindings["SHIFT + " .. tostring(i)] = hl.dsp.window.move({ workspace = tostring(i) })
end
bindings["0"] = hl.dsp.focus({ workspace = "10" })
bindings["SHIFT + 0"] = hl.dsp.window.move({ workspace = "10" })

local mouse_binds = {
    ["mouse:274"] = hl.dsp.window.drag(),
    ["mouse:273"] = hl.dsp.window.resize(),
}

local mod = "SUPER"
for key, action in pairs(bindings) do
    hl.bind(mod .. " + " .. key, action)
end

for button, action in pairs(mouse_binds) do
    hl.bind(mod .. " + " .. button, action, { mouse = true })
end

hl.bind("SUPER + TAB", function()
    local layouts     = { "dwindle", "scrolling", "monocle", "master" }
    local workspace   = hl.get_active_workspace()
	if hl.get_active_special_workspace() then
		workspace = hl.get_active_special_workspace()
	end

    local next_layout = "dwindle"

    if not workspace then
        return
    end

    for i = 1, #layouts do
        if layouts[i] == workspace.tiled_layout then
            local next_layout_idx = (i % #layouts) + 1
            next_layout = layouts[next_layout_idx]
            break
        end
    end

	if workspace.special then
		hl.workspace_rule({ workspace = tostring(workspace.name), layout = next_layout })
	else
		hl.workspace_rule({ workspace = tostring(workspace.id), layout = next_layout })
	end

	hl.dispatch(hl.dsp.exec_cmd("qs ipc call hyprlayout refresh"))
end)

local function layout_bind(bind_table, fallback)
    return function ()
        local workspace = hl.get_active_special_workspace() or
                          hl.get_active_workspace()

        if not workspace then
            return
        end

        local action = bind_table[workspace.tiled_layout] or fallback
        if action then
            hl.dispatch(action)
        end
    end
end

hl.bind("SUPER + A", layout_bind({
    scrolling = hl.dsp.layout("swapcol l"),  -- Scrolling: swap column with left one
    dwindle   = hl.dsp.layout("swapsplit"),  -- Dwindle: swap window split 
    monocle   = hl.dsp.layout("cycleprev"),  -- Monocle and master: cycle prev window
    master    = hl.dsp.layout("cycleprev"),
}))

hl.bind("SUPER + D", layout_bind({
    scrolling = hl.dsp.layout("swapcol r"),   -- Scrolling: swap column with right one
    dwindle   = hl.dsp.layout("togglesplit"), -- Dwindle: toggle window split
    monocle   = hl.dsp.layout("cyclenext"),   -- Monocle and master: cycle next window
    master    = hl.dsp.layout("cyclenext"),
}))

local resize_step = 80
hl.define_submap("resize", function()
    hl.bind("h", layout_bind(
        { scrolling = hl.dsp.layout("colresize -0.05") },
        hl.dsp.window.resize({ x = -resize_step, y = 0, relative = true })
    ), { repeating = true })
    hl.bind("l", layout_bind(
        { scrolling = hl.dsp.layout("colresize +0.05") },
        hl.dsp.window.resize({ x = resize_step, y = 0, relative = true })
    ), { repeating = true })
    hl.bind("k", hl.dsp.window.resize({ x = 0, y = -resize_step, relative = true }), { repeating = true })
    hl.bind("j", hl.dsp.window.resize({ x = 0, y = resize_step, relative = true }), { repeating = true })

    hl.bind("escape", hl.dsp.submap("reset"))
    hl.bind("return", hl.dsp.submap("reset"))
end)

hl.bind("SUPER + W", layout_bind({
    scrolling = hl.dsp.layout("colresize +conf"),
}))

hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("wpctl set-volume -l 1.5 @DEFAULT_AUDIO_SINK@ 5%+"), { repeating = true })
hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"), { repeating = true })
hl.bind("XF86AudioMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"))
hl.bind("XF86AudioMicMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"))

hl.bind("XF86AudioPlay", hl.dsp.exec_cmd("playerctl play-pause"))
hl.bind("XF86AudioPause", hl.dsp.exec_cmd("playerctl play-pause"))
hl.bind("XF86AudioNext", hl.dsp.exec_cmd("playerctl next"))
hl.bind("XF86AudioPrev", hl.dsp.exec_cmd("playerctl previous"))

local primary_monitor = "DP-1"
local secondary_monitor = "DP-2"

hl.monitor({
    output = primary_monitor,
    mode = "2560x1440@165",
    position = "0x0",
    scale = 1,
})

hl.monitor({
    output = secondary_monitor,
    mode = "1920x1080@60",
    position = "auto-up",
    scale = 1,
})


hl.config({
    general = {
        gaps_in = 8,
        gaps_out = 16,

        border_size = 2,
        col = {
            active_border = "#33ccffee",
            inactive_border = "#595959aa",
        },

        resize_on_border = true,
        extend_border_grab_area = 12,
        hover_icon_on_border = true,

        no_focus_fallback = true,
        resize_corner = 0,

        layout = "dwindle",
    },

    cursor = {
        default_monitor = primary_monitor,
    },

    decoration = {
        rounding = 8,

        border_part_of_window = true,

        active_opacity = 1.0,
        inactive_opacity = 0.9,
        fullscreen_opacity = 1.0,

        dim_modal = true,
        dim_inactive = true,
        dim_special = 0.2,
        dim_strength = 0.5,

        blur = {
            enabled = true,
            size = 3,
            passes = 1,
            vibrancy = 0.17,
            xray = true,
        },

        shadow = {
            enabled = true,
        },

        glow = {
            enabled = true,
            range = 4,
        },
    },

    scrolling = {
        fullscreen_on_one_column = true
    },

    xwayland = {
        enabled = true,
        force_zero_scaling = true,
    },

    input = {
        natural_scroll = true,
        sensitivity = -0.05,
        accel_profile = "flat",
    },

    ecosystem = {
        no_update_news = true,
        no_donation_nag = true,

    },

    misc = {
        disable_hyprland_logo = true,
    },
})

hl.workspace_rule({ workspace = "1", monitor = primary_monitor, default = true })
hl.workspace_rule({ workspace = "9", monitor = primary_monitor })
hl.workspace_rule({ workspace = "10", monitor = secondary_monitor, default = true })

hl.window_rule({
    name  = "stream-emulators",
    match = { class = "(?i).*(es-de|es_de|retroarch|dolphin-emu|pcsx2|ppsspp).*" },
    workspace  = "10",
    fullscreen = true,
})

hl.window_rule({
    name  = "stream-steam-big-picture",
    match = { class = "^steam$", title = "^Steam Big Picture Mode$" },
    workspace  = "10",
    fullscreen = true,
})

hl.on("hyprland.start", function()
    hl.exec_cmd("xrandr --output " .. primary_monitor .. " --primary")
    hl.exec_cmd("wal -c && wal -i ~/.cache/wallpaper/current.jpg")
    hl.exec_cmd("hyprpaper")
    hl.exec_cmd("mako")
    hl.exec_cmd("systemctl --user start hyprpolkitagent")
    hl.exec_cmd("wayclip")
    hl.exec_cmd("dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP HYPRLAND_INSTANCE_SIGNATURE")
    hl.exec_cmd("systemctl --user start hyprland-session.target")
    hl.exec_cmd("quickshell")
end)

hl.on("hyprland.shutdown", function()
    hl.exec_cmd("systemctl --user stop hyprland-session.target")
end)

hl.exec_cmd("gsettings set org.gnome.desktop.interface color-scheme 'prefer-dark'")
hl.exec_cmd("gsettings set org.gnome.desktop.interface gtk-theme 'adw-gtk3'")

hl.env("QT_QPA_PLATFORMTHEME", "qt6ct")
hl.env("HYPRSHOT_DIR", os.getenv("HOME") .. "/Pictures/Screenshots")
