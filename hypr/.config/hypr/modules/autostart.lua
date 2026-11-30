-- daemons are user units bound to graphical-session.target (install.sh)
hl.on("hyprland.start", function()
    hl.exec_cmd("hyprctl setcursor win11-Dark 24")
end)
