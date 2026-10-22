# Apex OS - Hardware Acceleration & Multimedia Codecs Snippet
# Path: kickstarts/snippets/multimedia-codecs.ks

%packages
# Modern PipeWire Audio Stack & Bluetooth Codecs
pipewire
pipewire-pulseaudio
pipewire-alsa
wireplumber
alsa-utils
pipewire-codec-aptx

# FFmpeg & Codec Libraries (via RPM Fusion)
ffmpeg
ffmpeg-libs
libavcodec-freeworld

# GStreamer Plugins (Base, Good, Bad, Ugly, VA-API)
gstreamer1
gstreamer1-plugins-base
gstreamer1-plugins-good
gstreamer1-plugins-bad-freeworld
gstreamer1-plugins-ugly
gstreamer1-vaapi

# Hardware Video Acceleration (VA-API / VDPAU / Mesa)
mesa-va-drivers
intel-media-driver
libva
libva-utils
vdpauinfo
libvdpau-va-gl
%end
