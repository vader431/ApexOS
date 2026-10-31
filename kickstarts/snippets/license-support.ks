# Apex OS - Licensing & Activation Support Snippet
# Target: All Fedora and Enterprise Linux Kickstart Spins
# Path: kickstarts/snippets/license-support.ks

%post --erroronfail
echo "=== Configuring Apex OS Licensing & Activation Engine ==="

mkdir -p /etc/apex/keys

# 1. Default Activation Server URL
cat > /etc/apex/activation-server.url << 'EOF'
https://activate.apexos.org
EOF
chmod 644 /etc/apex/activation-server.url

# 2. Check for bootloader / kernel cmdline automated product key injection
# e.g.: inst.apex_key=APEX-PRO-XXXX-XXXX-XXX
APEX_CMDLINE_KEY=""
if [ -f /proc/cmdline ]; then
    for param in $(cat /proc/cmdline); do
        case "$param" in
            inst.apex_key=*|apex_key=*)
                APEX_CMDLINE_KEY="${param#*=}"
                ;;
        esac
    done
fi

if [ -n "${APEX_CMDLINE_KEY}" ]; then
    echo "Found automated product key in kernel cmdline: ${APEX_CMDLINE_KEY}"
    if command -v apex-activate >/dev/null 2>&1; then
        apex-activate --key "${APEX_CMDLINE_KEY}" || true
    fi
else
    # Provision default Community Edition license if none exists
    if [ ! -f /etc/apex/license.json ]; then
        cat > /etc/apex/license.json << 'EOF'
{
  "payload": {
    "key": null,
    "tier": "COMMUNITY",
    "status": "unactivated",
    "installed_by": "Apex Kickstart Installer",
    "features": [
      "community-base",
      "open-source-desktop"
    ]
  },
  "signature": "community_default"
}
EOF
        chmod 644 /etc/apex/license.json
    fi
fi

echo "=== Apex Licensing Subsystem Configured Successfully ==="
%end

