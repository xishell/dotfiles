-- session env lives in ~/.config/uwsm/env so systemd units get it too

-- Permissions
hl.config({
    ecosystem = {
        enforce_permissions = true,
    },
})

hl.permission("/usr/(bin|local/bin)/grim",                              "screencopy", "allow")
hl.permission("/usr/(lib|libexec|lib64)/xdg-desktop-portal-hyprland",   "screencopy", "allow")
hl.permission("/usr/(bin|local/bin)/hyprpm",                            "plugin",     "allow")
