/**
 * Apex OS Branding & Asset Studio
 * In-browser interactive avatar and wallpaper generator.
 * Processes images client-side via HTML5 Canvas, simulates desktop & login screen
 * environments, and generates turnkey multi-distribution packaging archives (.ZIP).
 */

class ApexAssetStudio {
  constructor() {
    this.assets = [];
    this.selectedIndex = 0;
    this.previewMode = 'desktop'; // 'desktop' | 'login'
    this.targetDE = 'universal';   // 'universal' | 'gnome' | 'kde' | 'xfce'
    this.targetDistro = 'all';     // 'all' | 'fedora' | 'el9' | 'debian' | 'ubuntu' | 'arch'

    this.accentColors = [
      { id: 'cyan', hex: '#00b4d8', name: 'Apex Cyan' },
      { id: 'turquoise', hex: '#00f5d4', name: 'Cyber Turquoise' },
      { id: 'violet', hex: '#7209b7', name: 'Neon Violet' },
      { id: 'emerald', hex: '#10b981', name: 'Matrix Emerald' },
      { id: 'amber', hex: '#f59e0b', name: 'Solar Amber' },
      { id: 'crimson', hex: '#ef4444', name: 'Sentinel Red' },
      { id: 'blue', hex: '#3b82f6', name: 'Quantum Blue' },
      { id: 'slate', hex: '#64748b', name: 'Stealth Slate' }
    ];

    this.selectedRingColor = this.accentColors[0].hex;

    // Default sample asset
    this.assets.push({
      id: 'apex-default-avatar',
      type: 'avatar',
      name: 'Apex Flagship',
      rawUrl: 'assets/avatars/apex-default.png',
      processedUrl: 'assets/avatars/apex-default.png',
      mode: 'dark',
      ringColor: '#00b4d8',
      isDefault: true,
      de: 'universal',
      distro: 'all'
    });

    this.activeWallpaperUrl = 'assets/wallpapers/apex-default-dark.png';

    this.init();
  }

  init() {
    this.bindEvents();
    this.renderColorSwatches();
    this.renderAssetsList();
    this.updateMockup();
  }

  bindEvents() {
    // Dropzone & File Input
    const dropzone = document.getElementById('studio-dropzone');
    const fileInput = document.getElementById('studio-file-input');

    if (dropzone && fileInput) {
      dropzone.addEventListener('click', () => fileInput.click());

      dropzone.addEventListener('dragover', (e) => {
        e.preventDefault();
        dropzone.classList.add('drag-active');
      });

      dropzone.addEventListener('dragleave', () => {
        dropzone.classList.remove('drag-active');
      });

      dropzone.addEventListener('drop', (e) => {
        e.preventDefault();
        dropzone.classList.remove('drag-active');
        if (e.dataTransfer.files && e.dataTransfer.files.length > 0) {
          this.handleIncomingFiles(e.dataTransfer.files);
        }
      });

      fileInput.addEventListener('change', (e) => {
        if (e.target.files && e.target.files.length > 0) {
          this.handleIncomingFiles(e.target.files);
          fileInput.value = '';
        }
      });
    }

    // Asset Type Radios
    document.querySelectorAll('input[name="studio-asset-type"]').forEach(radio => {
      radio.addEventListener('change', (e) => {
        const item = this.getCurrentAsset();
        if (item) {
          item.type = e.target.value;
          this.updateFormVisibility();
          this.reprocessCurrentAsset();
        }
      });
    });

    // Asset Name Input
    const nameInput = document.getElementById('studio-asset-name');
    if (nameInput) {
      nameInput.addEventListener('input', (e) => {
        const item = this.getCurrentAsset();
        if (item) {
          item.name = e.target.value;
          this.renderAssetsList();
          this.updateGeneratedPaths();
        }
      });
    }

    // Default Avatar Toggle
    const defaultToggle = document.getElementById('studio-avatar-default');
    if (defaultToggle) {
      defaultToggle.addEventListener('change', (e) => {
        const item = this.getCurrentAsset();
        if (item) {
          item.isDefault = e.target.checked;
          this.updateGeneratedPaths();
        }
      });
    }

    // Wallpaper Mode Select
    const modeSelect = document.getElementById('studio-wallpaper-mode');
    if (modeSelect) {
      modeSelect.addEventListener('change', (e) => {
        const item = this.getCurrentAsset();
        if (item) {
          item.mode = e.target.value;
          this.updateGeneratedPaths();
        }
      });
    }

    // Target Desktop Environment
    const deSelect = document.getElementById('studio-target-de');
    if (deSelect) {
      deSelect.addEventListener('change', (e) => {
        this.targetDE = e.target.value;
        const item = this.getCurrentAsset();
        if (item) item.de = this.targetDE;
        this.updateGeneratedPaths();
      });
    }

    // Target Distro / Packaging Format
    const distroSelect = document.getElementById('studio-target-distro');
    if (distroSelect) {
      distroSelect.addEventListener('change', (e) => {
        this.targetDistro = e.target.value;
        const item = this.getCurrentAsset();
        if (item) item.distro = this.targetDistro;
        this.updateGeneratedPaths();
      });
    }

    // Preview Mode Toggle (Desktop vs Login)
    document.querySelectorAll('[data-studio-preview]').forEach(btn => {
      btn.addEventListener('click', () => {
        document.querySelectorAll('[data-studio-preview]').forEach(b => b.classList.remove('active'));
        btn.classList.add('active');
        this.previewMode = btn.getAttribute('data-studio-preview');
        this.updateMockup();
      });
    });

    // Action Buttons
    const exportZipBtn = document.getElementById('studio-export-zip-btn');
    if (exportZipBtn) {
      exportZipBtn.addEventListener('click', () => this.exportZipPackage());
    }

    const downloadImgBtn = document.getElementById('studio-download-img-btn');
    if (downloadImgBtn) {
      downloadImgBtn.addEventListener('click', () => this.downloadCurrentAsset());
    }

    const copyCmdBtn = document.getElementById('studio-copy-cmd-btn');
    if (copyCmdBtn) {
      copyCmdBtn.addEventListener('click', () => this.copyCliCommand());
    }
  }

  getCurrentAsset() {
    if (this.assets.length === 0) return null;
    return this.assets[this.selectedIndex] || this.assets[0];
  }

  renderColorSwatches() {
    const container = document.getElementById('studio-color-swatches');
    if (!container) return;

    container.innerHTML = '';
    this.accentColors.forEach(c => {
      const swatch = document.createElement('button');
      swatch.type = 'button';
      swatch.className = `studio-color-swatch ${c.hex.toLowerCase() === this.selectedRingColor.toLowerCase() ? 'active' : ''}`;
      swatch.style.background = c.hex;
      swatch.title = c.name;
      swatch.setAttribute('aria-label', c.name);
      swatch.addEventListener('click', () => {
        this.selectedRingColor = c.hex;
        document.querySelectorAll('.studio-color-swatch').forEach(s => s.classList.remove('active'));
        swatch.classList.add('active');
        const item = this.getCurrentAsset();
        if (item) {
          item.ringColor = c.hex;
          this.reprocessCurrentAsset();
        }
      });
      container.appendChild(swatch);
    });
  }

  handleIncomingFiles(fileList) {
    Array.from(fileList).forEach(file => {
      if (!file.type.startsWith('image/')) return;

      const reader = new FileReader();
      reader.onload = (e) => {
        const rawUrl = e.target.result;
        const baseName = file.name.replace(/\.[^/.]+$/, '');
        const isLikelyWallpaper = file.name.toLowerCase().includes('wall') || file.name.toLowerCase().includes('bg');
        const assetType = isLikelyWallpaper ? 'wallpaper' : 'avatar';

        const newAsset = {
          id: 'asset-' + Date.now() + '-' + Math.random().toString(36).substr(2, 4),
          type: assetType,
          name: baseName.replace(/[-_]/g, ' ').replace(/\b\w/g, l => l.toUpperCase()),
          rawUrl: rawUrl,
          processedUrl: rawUrl,
          mode: file.name.toLowerCase().includes('light') ? 'light' : 'dark',
          ringColor: this.selectedRingColor,
          isDefault: file.name.toLowerCase().includes('default'),
          de: this.targetDE,
          distro: this.targetDistro
        };

        this.assets.push(newAsset);
        this.selectedIndex = this.assets.length - 1;
        this.reprocessCurrentAsset();
      };
      reader.readAsDataURL(file);
    });
  }

  reprocessCurrentAsset() {
    const item = this.getCurrentAsset();
    if (!item) return;

    if (item.type === 'avatar') {
      this.renderCircularAvatar(item.rawUrl, item.ringColor, (processedUrl) => {
        item.processedUrl = processedUrl;
        this.updateMockup();
        this.renderAssetsList();
        this.populateFormFields();
      });
    } else {
      item.processedUrl = item.rawUrl;
      this.activeWallpaperUrl = item.rawUrl;
      this.updateMockup();
      this.renderAssetsList();
      this.populateFormFields();
    }
  }

  renderCircularAvatar(imageUrl, ringHex, callback) {
    const img = new Image();
    img.crossOrigin = 'anonymous';
    img.onload = () => {
      const canvas = document.createElement('canvas');
      const size = 512;
      canvas.width = size;
      canvas.height = size;
      const ctx = canvas.getContext('2d');

      const cx = size / 2;
      const cy = size / 2;
      const radius = (size / 2) - 14;

      // Anti-aliased circular clip
      ctx.save();
      ctx.beginPath();
      ctx.arc(cx, cy, radius, 0, Math.PI * 2, true);
      ctx.closePath();
      ctx.clip();

      // Draw dark backdrop
      ctx.fillStyle = '#090d16';
      ctx.fillRect(0, 0, size, size);

      // Center-crop and draw image
      const minDim = Math.min(img.width, img.height);
      const sx = (img.width - minDim) / 2;
      const sy = (img.height - minDim) / 2;
      ctx.drawImage(img, sx, sy, minDim, minDim, 0, 0, size, size);
      ctx.restore();

      // Outer accent border ring
      ctx.save();
      ctx.beginPath();
      ctx.arc(cx, cy, radius, 0, Math.PI * 2);
      ctx.strokeStyle = ringHex;
      ctx.lineWidth = 14;
      ctx.shadowColor = ringHex;
      ctx.shadowBlur = 18;
      ctx.stroke();
      ctx.restore();

      callback(canvas.toDataURL('image/png'));
    };
    img.src = imageUrl;
  }

  renderAssetsList() {
    const listContainer = document.getElementById('studio-assets-list');
    if (!listContainer) return;

    listContainer.innerHTML = '';
    this.assets.forEach((item, index) => {
      const chip = document.createElement('div');
      chip.className = `studio-asset-item ${index === this.selectedIndex ? 'active' : ''}`;
      
      const thumb = document.createElement('img');
      thumb.src = item.processedUrl;
      thumb.className = item.type === 'avatar' ? 'studio-thumb-circle' : 'studio-thumb-rect';

      const info = document.createElement('div');
      info.className = 'studio-item-info';
      info.innerHTML = `
        <div class="studio-item-name">${item.name}</div>
        <div class="studio-item-meta">${item.type.toUpperCase()}${item.isDefault ? ' • DEFAULT' : ''}</div>
      `;

      chip.appendChild(thumb);
      chip.appendChild(info);

      chip.addEventListener('click', () => {
        this.selectedIndex = index;
        const cur = this.getCurrentAsset();
        if (cur.type === 'wallpaper') {
          this.activeWallpaperUrl = cur.processedUrl;
        }
        this.renderAssetsList();
        this.populateFormFields();
        this.updateMockup();
      });

      listContainer.appendChild(chip);
    });

    this.populateFormFields();
  }

  populateFormFields() {
    const item = this.getCurrentAsset();
    if (!item) return;

    // Type radio
    const radio = document.querySelector(`input[name="studio-asset-type"][value="${item.type}"]`);
    if (radio) radio.checked = true;

    // Name input
    const nameInput = document.getElementById('studio-asset-name');
    if (nameInput) nameInput.value = item.name;

    // Default toggle
    const defaultToggle = document.getElementById('studio-avatar-default');
    if (defaultToggle) defaultToggle.checked = !!item.isDefault;

    // Mode select
    const modeSelect = document.getElementById('studio-wallpaper-mode');
    if (modeSelect) modeSelect.value = item.mode || 'dark';

    // Color swatch active state
    if (item.ringColor) {
      this.selectedRingColor = item.ringColor;
      this.renderColorSwatches();
    }

    this.updateFormVisibility();
    this.updateGeneratedPaths();
  }

  updateFormVisibility() {
    const item = this.getCurrentAsset();
    if (!item) return;

    const avatarControls = document.getElementById('studio-avatar-controls');
    const wallpaperControls = document.getElementById('studio-wallpaper-controls');

    if (avatarControls && wallpaperControls) {
      if (item.type === 'avatar') {
        avatarControls.style.display = 'block';
        wallpaperControls.style.display = 'none';
      } else {
        avatarControls.style.display = 'none';
        wallpaperControls.style.display = 'block';
      }
    }
  }

  updateMockup() {
    const item = this.getCurrentAsset();
    const mockScreen = document.getElementById('studio-mock-screen');
    const mockAvatar = document.getElementById('studio-mock-avatar');
    const mockUserName = document.getElementById('studio-mock-username');
    const mockDesktopView = document.getElementById('studio-mock-desktop-view');
    const mockLoginView = document.getElementById('studio-mock-login-view');
    const mockTopUserAvatar = document.getElementById('studio-mock-top-avatar');

    if (!mockScreen) return;

    // Set background wallpaper
    mockScreen.style.backgroundImage = `url('${this.activeWallpaperUrl}')`;

    if (item && item.type === 'avatar') {
      if (mockAvatar) mockAvatar.src = item.processedUrl;
      if (mockTopUserAvatar) mockTopUserAvatar.src = item.processedUrl;
      if (mockUserName) mockUserName.textContent = item.name || 'liveuser';
    }

    if (this.previewMode === 'login') {
      if (mockDesktopView) mockDesktopView.style.display = 'none';
      if (mockLoginView) mockLoginView.style.display = 'flex';
      mockScreen.classList.add('login-mode-active');
    } else {
      if (mockDesktopView) mockDesktopView.style.display = 'flex';
      if (mockLoginView) mockLoginView.style.display = 'none';
      mockScreen.classList.remove('login-mode-active');
    }
  }

  updateGeneratedPaths() {
    const item = this.getCurrentAsset();
    if (!item) return;

    const slug = (item.name || 'custom').toLowerCase().replace(/[^a-z0-9_-]/g, '-');
    const pathsBox = document.getElementById('studio-generated-paths');
    if (!pathsBox) return;

    if (item.type === 'avatar') {
      pathsBox.innerHTML = `
        <div><strong>Primary Avatar:</strong> <code>/usr/share/pixmaps/faces/${slug}.png</code></div>
        ${item.isDefault ? `<div><strong>System Default:</strong> <code>/etc/skel/.face</code> &amp; <code>/var/lib/AccountsService/icons/liveuser</code></div>` : ''}
        <div><strong>Package Target:</strong> <code>apex-desktop-branding</code> (.rpm / .deb / airootfs)</div>
      `;
    } else {
      pathsBox.innerHTML = `
        <div><strong>Wallpaper File:</strong> <code>/usr/share/backgrounds/apex/${slug}.png</code></div>
        <div><strong>GNOME Catalog:</strong> <code>/usr/share/gnome-background-properties/apex-wallpapers.xml</code></div>
        <div><strong>Theme Key:</strong> <code>${item.mode === 'light' ? 'picture-uri' : 'picture-uri-dark'}</code></div>
      `;
    }
  }

  copyCliCommand() {
    const item = this.getCurrentAsset();
    if (!item) return;

    const slug = (item.name || 'custom').toLowerCase().replace(/[^a-z0-9_-]/g, '-');
    let cmd = '';

    if (item.type === 'avatar') {
      cmd = `.\\scripts\\import-assets.ps1\n# Or Linux:\n./scripts/manage-assets.sh add-avatar custom-assets/avatars/${slug}.png ${item.isDefault ? '--default' : ''}`;
    } else {
      cmd = `.\\scripts\\import-assets.ps1\n# Or Linux:\n./scripts/manage-assets.sh add-wallpaper custom-assets/wallpapers/${slug}.png --name "${item.name}" --mode ${item.mode}`;
    }

    const copyFn = window.copyTextToClipboard || ((t) => navigator.clipboard.writeText(t));
    copyFn(cmd)
      .then(() => {
        const btn = document.getElementById('studio-copy-cmd-btn');
        if (btn) {
          const orig = btn.innerHTML;
          btn.innerHTML = '<span>Copied to Clipboard!</span>';
          setTimeout(() => { btn.innerHTML = orig; }, 2000);
        }
        if (window.showToast) {
          window.showToast('Asset import command copied to clipboard!');
        }
      })
      .catch(() => {
        if (window.showToast) {
          window.showToast('Unable to access clipboard. Copy command manually.', 'warning');
        }
      });
  }

  downloadCurrentAsset() {
    const item = this.getCurrentAsset();
    if (!item) return;

    const slug = (item.name || 'custom').toLowerCase().replace(/[^a-z0-9_-]/g, '-');
    const a = document.createElement('a');
    a.href = item.processedUrl;
    a.download = `${slug}.png`;
    document.body.appendChild(a);
    a.click();
    document.body.removeChild(a);
  }

  async exportZipPackage() {
    if (typeof JSZip === 'undefined') {
      if (window.showToast) {
        window.showToast('JSZip library is still loading. Please try again in a moment.', 'warning');
      }
      return;
    }

    const zip = new JSZip();
    const item = this.getCurrentAsset();
    const slug = (item.name || 'custom').toLowerCase().replace(/[^a-z0-9_-]/g, '-');

    const rootFolder = zip.folder("apex-branding-package");

    // Helper: convert dataURL to binary blob
    const dataUrlToBlob = (dataUrl) => {
      const parts = dataUrl.split(';base64,');
      const contentType = parts[0].split(':')[1];
      const raw = window.atob(parts[1]);
      const rawLength = raw.length;
      const uInt8Array = new Uint8Array(rawLength);
      for (let i = 0; i < rawLength; ++i) {
        uInt8Array[i] = raw.charCodeAt(i);
      }
      return new Blob([uInt8Array], { type: contentType });
    };

    // 1. Package all current assets
    const facesFolder = rootFolder.folder("usr/share/pixmaps/faces");
    const wallpapersFolder = rootFolder.folder("usr/share/backgrounds/apex");
    const skelFolder = rootFolder.folder("etc/skel");

    for (const asset of this.assets) {
      const assetSlug = (asset.name || 'custom').toLowerCase().replace(/[^a-z0-9_-]/g, '-');
      if (asset.processedUrl.startsWith('data:image')) {
        const blob = dataUrlToBlob(asset.processedUrl);
        if (asset.type === 'avatar') {
          facesFolder.file(`${assetSlug}.png`, blob);
          if (asset.isDefault) {
            facesFolder.file("default.png", blob);
            skelFolder.file(".face", blob);
            skelFolder.file(".face.icon", blob);
          }
        } else {
          wallpapersFolder.file(`${assetSlug}.png`, blob);
        }
      }
    }

    // 2. Add GNOME wallpapers catalog XML
    const xmlContent = `<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE wallpapers SYSTEM "gnome-wp-list.dtd">
<wallpapers>
  <wallpaper deleted="false">
    <name>${item.name || 'Apex Custom'}</name>
    <filename>/usr/share/backgrounds/apex/${slug}.png</filename>
    <filename-dark>/usr/share/backgrounds/apex/${slug}.png</filename-dark>
    <options>zoom</options>
    <shade_type>solid</shade_type>
    <pcolor>#1a1b26</pcolor>
    <scolor>#1a1b26</scolor>
  </wallpaper>
</wallpapers>
`;
    rootFolder.folder("usr/share/gnome-background-properties").file("apex-wallpapers.xml", xmlContent);

    // 3. Add standalone installation script
    const installScript = `#!/usr/bin/env bash
# Apex OS Turnkey Asset Installer
set -e
if [ "$(id -u)" -ne 0 ]; then
    echo "Please run as root (sudo ./install-assets.sh)" >&2
    exit 1
fi

echo "Installing Apex visual identity assets..."
mkdir -p /usr/share/pixmaps/faces /usr/share/backgrounds/apex /etc/skel /var/lib/AccountsService/icons
cp -rv usr/share/pixmaps/faces/* /usr/share/pixmaps/faces/ 2>/dev/null || true
cp -rv usr/share/backgrounds/apex/* /usr/share/backgrounds/apex/ 2>/dev/null || true
cp -rv usr/share/gnome-background-properties/* /usr/share/gnome-background-properties/ 2>/dev/null || true
cp -rv etc/skel/* /etc/skel/ 2>/dev/null || true

if [ -f /usr/share/pixmaps/faces/default.png ]; then
    cp -p /usr/share/pixmaps/faces/default.png /var/lib/AccountsService/icons/liveuser
fi

echo "[✓] Apex branding assets installed successfully."
`;
    rootFolder.file("install-assets.sh", installScript);

    // 4. Generate and trigger download
    const exportBtn = document.getElementById('studio-export-zip-btn');
    if (exportBtn) exportBtn.innerHTML = '<span>Building ZIP Archive...</span>';

    const content = await zip.generateAsync({ type: "blob" });
    const a = document.createElement('a');
    a.href = URL.createObjectURL(content);
    a.download = `apex-branding-package-${Date.now()}.zip`;
    document.body.appendChild(a);
    a.click();
    document.body.removeChild(a);

    if (exportBtn) {
      exportBtn.innerHTML = '<span>Export Branding Package (.ZIP)</span>';
    }
  }
}

// Instantiate on DOM load
document.addEventListener('DOMContentLoaded', () => {
  window.apexAssetStudio = new ApexAssetStudio();
});

