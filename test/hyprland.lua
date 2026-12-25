-- Minimal Hyprland session for the test container
hl.monitor({ output = "", mode = "preferred", position = "auto", scale = 1 })
hl.config({
    general = { gaps_in = 5, gaps_out = 10 },
    decoration = { rounding = 10 },
    misc = { disable_hyprland_logo = true },
    ecosystem = { no_update_news = true, no_donation_nag = true },
})

-- labwc, which this runs in, sets it to its own name
hl.env("XDG_CURRENT_DESKTOP", "Hyprland")
-- Normally set by logging in. Pear Desktop needs it to use Wayland
hl.env("XDG_SESSION_TYPE", "wayland")

hl.on("hyprland.start", function()
    hl.exec_cmd("caelestia shell start -d")
    hl.exec_cmd("foot --font='JetBrains Mono Nerd Font:size=11' tmux new -A -s main")
end)

-- Alt instead of Super, which the machine you connect from keeps for itself
hl.bind("ALT + Return", hl.dsp.exec_cmd("foot --font='JetBrains Mono Nerd Font:size=11'"))
hl.bind("ALT + P", hl.dsp.exec_cmd("youtube-music --no-sandbox"))
hl.bind("ALT + W", hl.dsp.exec_cmd("caelestia shell ipc call wallpaper random"))
hl.bind("ALT + Q", hl.dsp.window.close())
