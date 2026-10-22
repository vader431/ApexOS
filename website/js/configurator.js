/**
 * Apex OS Interactive ISO Build Configurator
 * Computes exact build parameters, kickstart/profile mappings,
 * Volume IDs (guaranteeing <= 32 chars), and copyable CLI commands.
 */

class ApexConfigurator {
  constructor() {
    this.distro = 'fedora';
    this.flavor = 'ai';
    this.storage = 'btrfs';
    this.options = {
      cuda: true,
      zram: true,
      flatpak: true,
      dev: true
    };

    this.init();
  }

  init() {
    // Bind option card buttons for Distro
    document.querySelectorAll('[data-config-distro]').forEach(btn => {
      btn.addEventListener('click', (e) => {
        document.querySelectorAll('[data-config-distro]').forEach(b => b.classList.remove('active'));
        btn.classList.add('active');
        this.distro = btn.getAttribute('data-config-distro');
        this.updateFlavorAvailability();
        this.render();
      });
    });

    // Bind option card buttons for Flavor / Role
    document.querySelectorAll('[data-config-flavor]').forEach(btn => {
      btn.addEventListener('click', (e) => {
        document.querySelectorAll('[data-config-flavor]').forEach(b => b.classList.remove('active'));
        btn.classList.add('active');
        this.flavor = btn.getAttribute('data-config-flavor');
        this.render();
      });
    });

    // Bind Storage radio buttons
    document.querySelectorAll('[data-config-storage]').forEach(btn => {
      btn.addEventListener('click', (e) => {
        document.querySelectorAll('[data-config-storage]').forEach(b => b.classList.remove('active'));
        btn.classList.add('active');
        this.storage = btn.getAttribute('data-config-storage');
        this.render();
      });
    });

    // Bind Checkboxes
    const chkCuda = document.getElementById('chk-cuda');
    const chkZram = document.getElementById('chk-zram');
    const chkFlatpak = document.getElementById('chk-flatpak');
    const chkDev = document.getElementById('chk-dev');

    if (chkCuda) chkCuda.addEventListener('change', (e) => { this.options.cuda = e.target.checked; this.render(); });
    if (chkZram) chkZram.addEventListener('change', (e) => { this.options.zram = e.target.checked; this.render(); });
    if (chkFlatpak) chkFlatpak.addEventListener('change', (e) => { this.options.flatpak = e.target.checked; this.render(); });
    if (chkDev) chkDev.addEventListener('change', (e) => { this.options.dev = e.target.checked; this.render(); });

    // Copy command button
    const copyBtn = document.getElementById('copy-cmd-btn');
    if (copyBtn) {
      copyBtn.addEventListener('click', () => {
        const cmdText = document.getElementById('code-command-output').innerText;
        navigator.clipboard.writeText(cmdText).then(() => {
          if (window.showToast) {
            window.showToast('Build command copied to clipboard!');
          }
        });
      });
    }

    this.render();
  }

  updateFlavorAvailability() {
    // If distro is arch or debian, server or AI may not be native script targets
    if ((this.distro === 'arch' || this.distro === 'debian') && this.flavor === 'ai') {
      this.flavor = 'workstation-gnome';
      this.setActiveFlavorBtn('workstation-gnome');
    }
  }

  setActiveFlavorBtn(flavorKey) {
    document.querySelectorAll('[data-config-flavor]').forEach(btn => {
      if (btn.getAttribute('data-config-flavor') === flavorKey) {
        btn.classList.add('active');
      } else {
        btn.classList.remove('active');
      }
    });
  }

  selectPreset(distro, flavor) {
    this.distro = distro;
    this.flavor = flavor;

    // Update UI active states
    document.querySelectorAll('[data-config-distro]').forEach(b => {
      b.classList.toggle('active', b.getAttribute('data-config-distro') === distro);
    });
    document.querySelectorAll('[data-config-flavor]').forEach(b => {
      b.classList.toggle('active', b.getAttribute('data-config-flavor') === flavor);
    });

    this.render();

    // Scroll smoothly to configurator
    const el = document.getElementById('configurator');
    if (el) {
      el.scrollIntoView({ behavior: 'smooth', block: 'start' });
    }
  }

  render() {
    let volId = '';
    let buildCommand = '';
    let recipePath = '';
    let installerTool = '';
    let description = '';

    // Calculate details based on Distro + Flavor
    if (this.distro === 'fedora') {
      installerTool = 'livemedia-creator (Lorax)';
      if (this.flavor === 'ai') {
        volId = 'APEX-EDGE-44-AI';
        recipePath = 'kickstarts/apex-edge-44-ai-workstation.ks';
        description = 'Fedora 44 Rawhide/Branch with GNOME 48/50, NVIDIA CUDA 12.4, ComfyUI Systemd Service & PyTorch 2.6.';
        buildCommand = `sudo setenforce 0
sudo ./scripts/build-iso.sh --distro fedora --release 44 --spin ai`;
      } else if (this.flavor === 'workstation-kde') {
        volId = 'APEX-EDGE-44-KDE';
        recipePath = 'kickstarts/apex-edge-44-kde.ks';
        description = 'Fedora 44 with KDE Plasma 6 (Wayland-native), SDDM autologin, and BreezeDark branding.';
        buildCommand = `sudo setenforce 0
sudo ./scripts/build-iso.sh --distro fedora --release 44 --spin kde`;
      } else if (this.flavor === 'server') {
        volId = 'APEX-EDGE-44-SRV';
        recipePath = 'kickstarts/apex-edge-44-server.ks';
        description = 'Fedora 44 Headless Server with Cockpit web console (:9090), Podman 5, and Btrfs subvolumes.';
        buildCommand = `sudo setenforce 0
sudo ./scripts/build-iso.sh --distro fedora --release 44 --spin server`;
      } else if (this.flavor === 'xfce') {
        volId = 'APEX-EDGE-44-XFCE';
        recipePath = 'kickstarts/apex-edge-44-xfce.ks';
        description = 'Fedora 44 lightweight desktop with XFCE, LightDM greeter, and low memory footprint.';
        buildCommand = `sudo setenforce 0
sudo ./scripts/build-iso.sh --distro fedora --release 44 --spin xfce`;
      } else {
        volId = 'APEX-EDGE-44-WS';
        recipePath = 'kickstarts/apex-edge-44-workstation.ks';
        description = 'Fedora 44 Flagship Workstation with GNOME 48, PipeWire, DNF 5, and developer productivity suite.';
        buildCommand = `sudo setenforce 0
sudo ./scripts/build-iso.sh --distro fedora --release 44 --spin workstation`;
      }
    } else if (this.distro === 'arch') {
      installerTool = 'mkarchiso (Archiso)';
      volId = 'APEX_VELOCITY';
      recipePath = 'archiso/apex-velocity/profiledef.sh';
      description = 'Arch Linux rolling release, GNOME 48 Wayland, Calamares installer, Snapper/Btrfs, and PipeWire.';
      buildCommand = `sudo ./scripts/build-arch-iso.sh`;
    } else if (this.distro === 'debian') {
      installerTool = 'live-build (Debian Trixie)';
      volId = 'APEX_HORIZON_13';
      recipePath = 'livebuild/apex-horizon/auto/config';
      description = 'Debian 13 (Trixie), non-free firmware, Calamares installer, GNOME 48, and hybrid live ISO.';
      buildCommand = `sudo ./scripts/build-debian-iso.sh`;
    } else if (this.distro === 'ubuntu') {
      installerTool = 'live-build (Casper LTS)';
      if (this.flavor === 'workstation-kde') {
        volId = 'APEX_PULSE_KDE';
        recipePath = 'livebuild/apex-pulse-kde/auto/config';
        description = 'Ubuntu LTS Noble/Resolute with KDE Plasma 6 (Wayland), Flatpak Flathub, native deb Firefox, and Calamares.';
        buildCommand = `sudo ./scripts/build-ubuntu-iso.sh --desktop kde`;
      } else {
        volId = 'APEX_PULSE_LTS';
        recipePath = 'livebuild/apex-pulse/auto/config';
        description = 'Ubuntu LTS Noble/Resolute with GNOME 48, Flatpak-first, native deb Firefox repository, and Calamares.';
        buildCommand = `sudo ./scripts/build-ubuntu-iso.sh --desktop gnome`;
      }
    } else if (this.distro === 'rocky') {
      installerTool = 'livemedia-creator (Lorax)';
      if (this.flavor === 'server') {
        volId = 'APEX-IRON-9-SRV';
        recipePath = 'kickstarts/apex-iron-9-server.ks';
        description = 'Rocky Linux 9 Enterprise Server, KVM virtualization, LVM on XFS, and Cockpit web console.';
        buildCommand = `sudo setenforce 0
sudo ./scripts/build-iso.sh --distro rocky --release 9 --spin server`;
      } else {
        volId = 'APEX-IRON-9-WS';
        recipePath = 'kickstarts/apex-iron-9-workstation.ks';
        description = 'Rocky Linux 9 Enterprise Workstation, GNOME 40 enterprise baseline, PipeWire, and EPEL 9.';
        buildCommand = `sudo setenforce 0
sudo ./scripts/build-iso.sh --distro rocky --release 9 --spin workstation`;
      }
    } else if (this.distro === 'alma') {
      installerTool = 'livemedia-creator (Lorax)';
      if (this.flavor === 'server') {
        volId = 'APEX-CORE-9-SRV';
        recipePath = 'kickstarts/apex-core-9-server.ks';
        description = 'AlmaLinux 9 Enterprise Cloud & Compute Server, Cockpit, Podman 5, and LVM storage.';
        buildCommand = `sudo setenforce 0
sudo ./scripts/build-iso.sh --distro alma --release 9 --spin server`;
      } else {
        volId = 'APEX-CORE-9-WS';
        recipePath = 'kickstarts/apex-core-9-workstation.ks';
        description = 'AlmaLinux 9 Community Workstation, GNOME 40 enterprise desktop, PipeWire, and CRB.';
        buildCommand = `sudo setenforce 0
sudo ./scripts/build-iso.sh --distro alma --release 9 --spin workstation`;
      }
    }

    // Update UI elements
    const volIdEl = document.getElementById('output-volid-val');
    const volIdCountEl = document.getElementById('output-volid-count');
    const volIdStatusEl = document.getElementById('output-volid-status');
    const codeOutputEl = document.getElementById('code-command-output');
    const recipeEl = document.getElementById('output-recipe-path');
    const toolEl = document.getElementById('output-build-tool');
    const descEl = document.getElementById('output-distro-desc');

    if (volIdEl) volIdEl.innerText = volId;
    if (volIdCountEl) volIdCountEl.innerText = `${volId.length} / 32 chars`;
    
    if (volIdStatusEl) {
      if (volId.length <= 32) {
        volIdStatusEl.innerText = 'VALID ISO9660';
        volIdStatusEl.className = 'volid-status valid';
      } else {
        volIdStatusEl.innerText = 'EXCEEDS 32 LIMIT';
        volIdStatusEl.className = 'volid-status invalid';
      }
    }

    if (codeOutputEl) codeOutputEl.innerText = buildCommand;
    if (recipeEl) recipeEl.innerText = recipePath;
    if (toolEl) toolEl.innerText = installerTool;
    if (descEl) descEl.innerText = description;
  }
}

// Global instance setup
window.ApexConfigurator = ApexConfigurator;
