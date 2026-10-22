# Apex OS - ComfyUI Model Cache Hierarchy & Downloader CLI Snippet
# Path: kickstarts/snippets/ai-comfyui-models-cache.ks

%packages
curl
wget
tar
gzip
%end

%post --erroronfail
echo "=== Initializing ComfyUI Model Hierarchy & Fetcher Tool ==="

# 1. Establish Standard Model Hierarchy under /var/lib/comfyui/models
BASE_MODELS_DIR="/var/lib/comfyui/models"
mkdir -p "${BASE_MODELS_DIR}"/{checkpoints,clip,clip_vision,configs,controlnet,diffusers,embeddings,gligen,hypernetworks,loras,photomaker,style_models,unet,upscale_models,vae,vae_approx}
mkdir -p /var/lib/comfyui/{input,output,custom_nodes}

# Symlink into native app directory if present
if [ -d /opt/comfyui/app ]; then
    rm -rf /opt/comfyui/app/models
    ln -s "${BASE_MODELS_DIR}" /opt/comfyui/app/models
fi

# 2. Deploy Model Fetcher CLI Utility (/usr/local/bin/apex-fetch-model)
cat > /usr/local/bin/apex-fetch-model << 'EOF'
#!/bin/bash
# Apex OS ComfyUI Model Downloader Utility
# Usage: apex-fetch-model <checkpoint|unet|vae|lora|controlnet|clip> <URL> [filename]
set -e

CATEGORY="$1"
URL="$2"
FILENAME="$3"
BASE_DIR="/var/lib/comfyui/models"

show_help() {
    echo "Apex OS ComfyUI Model Downloader"
    echo "Usage: apex-fetch-model <category> <direct_download_url> [custom_filename]"
    echo ""
    echo "Supported Categories:"
    echo "  checkpoint   -> ${BASE_DIR}/checkpoints/"
    echo "  unet         -> ${BASE_DIR}/unet/"
    echo "  vae          -> ${BASE_DIR}/vae/"
    echo "  lora         -> ${BASE_DIR}/loras/"
    echo "  controlnet   -> ${BASE_DIR}/controlnet/"
    echo "  clip         -> ${BASE_DIR}/clip/"
    echo "  upscale      -> ${BASE_DIR}/upscale_models/"
    echo "  embedding    -> ${BASE_DIR}/embeddings/"
    echo ""
    echo "Example:"
    echo "  apex-fetch-model checkpoint https://huggingface.co/.../model.safetensors flux-schnell.safetensors"
    exit 1
}

if [ -z "$CATEGORY" ] || [ -z "$URL" ]; then
    show_help
fi

case "$CATEGORY" in
    checkpoint|checkpoints) TARGET_DIR="${BASE_DIR}/checkpoints" ;;
    unet|unets) TARGET_DIR="${BASE_DIR}/unet" ;;
    vae) TARGET_DIR="${BASE_DIR}/vae" ;;
    lora|loras) TARGET_DIR="${BASE_DIR}/loras" ;;
    controlnet) TARGET_DIR="${BASE_DIR}/controlnet" ;;
    clip) TARGET_DIR="${BASE_DIR}/clip" ;;
    upscale) TARGET_DIR="${BASE_DIR}/upscale_models" ;;
    embedding|embeddings) TARGET_DIR="${BASE_DIR}/embeddings" ;;
    *)
        echo "Error: Unknown category '$CATEGORY'."
        show_help
        ;;
esac

mkdir -p "$TARGET_DIR"

if [ -z "$FILENAME" ]; then
    FILENAME=$(basename "$URL" | cut -d'?' -f1)
fi

TARGET_PATH="${TARGET_DIR}/${FILENAME}"

echo "Downloading ${CATEGORY} to ${TARGET_PATH}..."
curl -L -C - --progress-bar "$URL" -o "$TARGET_PATH"

chmod 664 "$TARGET_PATH"
chown -R comfyui:wheel "$TARGET_PATH" 2>/dev/null || true

echo "Download completed successfully: ${TARGET_PATH}"
EOF
chmod 755 /usr/local/bin/apex-fetch-model

# 3. Permissions & Group Collaboration (wheel group can manage models without root)
chown -R comfyui:wheel /var/lib/comfyui 2>/dev/null || true
chmod -R 2775 /var/lib/comfyui

echo "Model hierarchy and download utility successfully configured."
%end
