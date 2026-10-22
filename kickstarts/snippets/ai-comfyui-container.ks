# Apex OS - ComfyUI Podman 5 Quadlet Container Snippet
# Target: Headless AI Servers & Container Appliances
# Path: kickstarts/snippets/ai-comfyui-container.ks

%packages
podman
netavark
crun
%end

%post --erroronfail
echo "=== Configuring Podman 5 Quadlet for ComfyUI ==="

mkdir -p /etc/containers/systemd
mkdir -p /var/lib/comfyui/models
mkdir -p /var/lib/comfyui/custom_nodes
mkdir -p /var/lib/comfyui/output
mkdir -p /var/lib/comfyui/input

cat > /etc/containers/systemd/comfyui.container << 'EOF'
[Unit]
Description=Apex OS ComfyUI Container Service (Podman Quadlet)
After=network-online.target local-fs.target
Wants=network-online.target

[Container]
Image=ghcr.io/ai-dock/comfyui:latest
ContainerName=comfyui
AutoUpdate=registry
PublishPort=8188:8188
Volume=/var/lib/comfyui/models:/app/models:Z
Volume=/var/lib/comfyui/custom_nodes:/app/custom_nodes:Z
Volume=/var/lib/comfyui/output:/app/output:Z
Volume=/var/lib/comfyui/input:/app/input:Z
Environment=WEB_ENABLE_AUTH=false
Environment=CFG_PORT=8188
Environment=COMFYUI_PORT=8188
# Device mapping for AMD / Intel DRM and NVIDIA Container Device Interface (CDI)
AddDevice=/dev/dri
Restart=always

[Service]
Restart=on-failure
TimeoutStartSec=900s

[Install]
WantedBy=multi-user.target default.target
EOF
chmod 644 /etc/containers/systemd/comfyui.container

# Ensure permissions allow rootless or root container binding
chmod 775 /var/lib/comfyui /var/lib/comfyui/*

echo "ComfyUI Podman Quadlet configuration applied."
%end
