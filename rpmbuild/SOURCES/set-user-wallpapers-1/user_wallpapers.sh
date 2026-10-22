username=$(whoami)
if getent group girls | grep &>/dev/null "\b${username}\b"; then
gsettings set org.gnome.desktop.background picture-uri "file:///usr/share/backgrounds/EroticWallpapers/$(getent passwd $USER | cut -d : -f 5).jpg"
fi
