# Apex OS - ComfyUI Native Systemd Deployment Snippet
# Target: Workstations & Native Compute Hosts
# Path: kickstarts/snippets/ai-comfyui-native.ks

# Dedicated System User for ComfyUI Execution
user --name=comfyui --system --shell=/sbin/nologin --homedir=/var/lib/comfyui --groups=video,render

%packages
git
python3-virtualenv
%end

%post --erroronfail
echo "=== Installing and Configuring Native ComfyUI Execution Stack ==="

# 1. Directory Structure Setup
mkdir -p /opt/comfyui/app
mkdir -p /opt/comfyui/venv
mkdir -p /var/lib/comfyui
mkdir -p /etc/firewalld/services
mkdir -p /usr/local/bin

# 2. Fetch ComfyUI Core Application Source
if [ ! -f /opt/comfyui/app/main.py ]; then
    echo "Cloning ComfyUI upstream repository..."
    git clone --depth 1 https://github.com/comfyanonymous/ComfyUI.git /opt/comfyui/app || true
fi

# 3. Create Smart Bootstrap & Hardware Detection Script
cat > /usr/local/bin/apex-comfyui-bootstrap << 'EOF'
#!/bin/bash
# Apex OS ComfyUI Hardware Autodetection & Python Environment Bootstrapper
set -e

APP_DIR="/opt/comfyui/app"
VENV_DIR="/opt/comfyui/venv"

echo "=== Apex OS ComfyUI Bootstrapper ==="

# Create isolated virtual environment if missing
if [ ! -f "${VENV_DIR}/bin/activate" ]; then
    echo "Creating Python virtual environment in ${VENV_DIR}..."
    python3 -m venv "${VENV_DIR}"
fi

source "${VENV_DIR}/bin/activate"
pip install --upgrade pip setuptools wheel

# Autodetect Compute Hardware Stack
if [ ! -f "${VENV_DIR}/.torch_installed" ]; then
    if command -v nvidia-smi &>/dev/null && nvidia-smi &>/dev/null; then
        echo "NVIDIA GPU detected. Installing PyTorch with CUDA 12.4 support..."
        pip install torch torchvision torchaudio --index-url https://download.pytorch.org/whl/cu124
    elif [ -c /dev/kfd ] && command -v rocminfo &>/dev/null; then
        echo "AMD ROCm GPU detected. Installing PyTorch with ROCm 6.2 support..."
        pip install torch torchvision torchaudio --index-url https://download.pytorch.org/whl/rocm6.2
    else
        echo "No dedicated GPU detected or running in VM/CPU mode. Installing PyTorch CPU..."
        pip install torch torchvision torchaudio --index-url https://download.pytorch.org/whl/cpu
    fi
    touch "${VENV_DIR}/.torch_installed"
fi

# Install ComfyUI Core Dependencies
if [ -f "${APP_DIR}/requirements.txt" ]; then
    echo "Installing ComfyUI requirements..."
    pip install -r "${APP_DIR}/requirements.txt"
fi

echo "ComfyUI environment bootstrap complete."
EOF
chmod 755 /usr/local/bin/apex-comfyui-bootstrap

# 4. Create ComfyUI Launcher Wrapper Script
cat > /usr/local/bin/apex-comfyui-launcher << 'EOF'
#!/bin/bash
# Apex OS ComfyUI Runtime Launcher
set -e

APP_DIR="/opt/comfyui/app"
VENV_DIR="/opt/comfyui/venv"
PORT="${COMFYUI_PORT:-8188}"
LISTEN_HOST="${COMFYUI_LISTEN:-127.0.0.1}"

# Run bootstrap check if venv or torch is missing
if [ ! -f "${VENV_DIR}/.torch_installed" ]; then
    /usr/local/bin/apex-comfyui-bootstrap
fi

source "${VENV_DIR}/bin/activate"
exec python3 "${APP_DIR}/main.py" --listen "${LISTEN_HOST}" --port "${PORT}" --output-directory "/var/lib/comfyui/output" --input-directory "/var/lib/comfyui/input"
EOF
chmod 755 /usr/local/bin/apex-comfyui-launcher

# 5. Systemd Service Definition
cat > /etc/systemd/system/comfyui.service << 'EOF'
[Unit]
Description=Apex OS ComfyUI Generative AI Engine
After=network.target network-online.target local-fs.target
Wants=network-online.target

[Service]
Type=simple
User=comfyui
Group=comfyui
SupplementaryGroups=video render wheel
WorkingDirectory=/opt/comfyui/app
ExecStartPre=/usr/local/bin/apex-comfyui-bootstrap
ExecStart=/usr/local/bin/apex-comfyui-launcher
Restart=on-failure
RestartSec=5s
TimeoutStartSec=600s
Environment="COMFYUI_PORT=8188"
Environment="COMFYUI_LISTEN=127.0.0.1"

# Hardening & Resource Protection
ProtectSystem=strict
ReadWritePaths=/var/lib/comfyui /opt/comfyui
ProtectHome=read-only
PrivateTmp=true

[Install]
WantedBy=multi-user.target
EOF
chmod 644 /etc/systemd/system/comfyui.service

# 6. Firewalld Service Definition (Port 8188/tcp)
cat > /etc/firewalld/services/comfyui.xml << 'EOF'
<?xml version="1.0" encoding="utf-8"?>
<service>
  <short>ComfyUI</short>
  <description>ComfyUI Node-Based Generative AI Web Interface</description>
  <port protocol="tcp" port="8188"/>
</service>
EOF
chmod 644 /etc/firewalld/services/comfyui.xml

# 7. Desktop Application Entry
mkdir -p /usr/share/applications
cat > /usr/share/applications/comfyui.desktop << 'EOF'
[Desktop Entry]
Version=1.0
Type=Application
Name=ComfyUI
GenericName=Generative AI Studio
Comment=Node-Based Modular Generative AI Workflow Editor
Exec=sh -c "systemctl start comfyui.service; xdg-open http://127.0.0.1:8188"
Icon=applications-graphics
Terminal=false
Categories=Graphics;Development;AudioVideo;
StartupNotify=true
EOF
chmod 644 /usr/share/applications/comfyui.desktop

# Set filesystem permissions
chown -R comfyui:comfyui /opt/comfyui /var/lib/comfyui
chmod 775 /opt/comfyui /var/lib/comfyui

echo "Native ComfyUI stack configuration complete."
%end
