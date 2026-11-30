-- daemons are user units bound to graphical-session.target (install.sh)
hl.on("hyprland.start", function()
    hl.exec_cmd("hyprctl setcursor macOS 24")
end)
