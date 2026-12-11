/**
 * Apex OS Interactive Web Terminal & MOTD Simulator
 * Simulates the dynamic pre-login issue banner and interactive ANSI MOTD
 * from the Apex OS kickstart snippets and system overlays.
 */

class ApexTerminal {
  constructor(containerId, inputId) {
    this.container = document.getElementById(containerId);
    this.input = document.getElementById(inputId);
    this.history = [];
    this.historyIndex = -1;
    this.init();
  }

  init() {
    if (!this.container || !this.input) return;

    this.renderMotd();

    this.input.addEventListener('keydown', (e) => {
      if (e.key === 'Enter') {
        const cmd = this.input.value.trim();
        if (cmd) {
          this.history.push(cmd);
          this.historyIndex = this.history.length;
          this.executeCommand(cmd);
        } else {
          this.appendOutput(`<div class="terminal-input-row"><span class="terminal-prompt-label">liveuser@apex:~$</span></div>`);
        }
        this.input.value = '';
        this.scrollToBottom();
      } else if (e.key === 'ArrowUp') {
        e.preventDefault();
        if (this.historyIndex > 0) {
          this.historyIndex--;
          this.input.value = this.history[this.historyIndex];
        }
      } else if (e.key === 'ArrowDown') {
        e.preventDefault();
        if (this.historyIndex < this.history.length - 1) {
          this.historyIndex++;
          this.input.value = this.history[this.historyIndex];
        } else {
          this.historyIndex = this.history.length;
          this.input.value = '';
        }
      }
    });

    // Focus input on terminal click
    this.container.addEventListener('click', () => {
      this.input.focus();
    });
  }

  appendOutput(html) {
    const div = document.createElement('div');
    div.innerHTML = html;
    this.container.appendChild(div);
  }

  scrollToBottom() {
    this.container.scrollTop = this.container.scrollHeight;
  }

  clear() {
    this.container.innerHTML = '';
  }

  renderMotd() {
    const motd = `
<pre><span class="term-cyan term-bold">    ___    ____  _______  __   ____  _____
   /   |  / __ \\/ ____/ |/ /  / __ \\/ ___/
  / /| | / /_/ / __/  |   /  / / / /\\__ \\ 
 / ___ |/ ____/ /___ /   |  / /_/ /___/ / 
/_/  |_/_/   /_____//_/|_|  \\____//____/  </span>

<span class="term-bold">Apex OS</span> (<span class="term-blue">Apex Edge 44 Workstation</span>) - x86_64 Live Environment
Kernel: <span class="term-green">6.14.0-58.fc44.x86_64</span> | GNOME <span class="term-green">48.2 (Wayland)</span>

<span class="term-bold">System Status:</span>
 • <span class="term-gray">Memory:</span>     3.8 GiB / 31.2 GiB (12%)  |  <span class="term-cyan">ZRAM zstd: 31.2 GiB [Active]</span>
 • <span class="term-gray">Storage:</span>    Btrfs Subvolumes: <span class="term-blue">@ (root), @home, @var, @snapshots</span>
 • <span class="term-gray">Network:</span>    enp5s0: <span class="term-yellow">192.168.1.142</span> (DHCP)
 • <span class="term-gray">Web Console:</span><span class="term-cyan">https://192.168.1.142:9090</span> (Cockpit Socket Active)
 • <span class="term-gray">AI Studio:</span>  ComfyUI Service [<span class="term-green">ACTIVE</span>] on <span class="term-cyan">http://127.0.0.1:8188</span>
 • <span class="term-gray">GPU Accel:</span>  NVIDIA GeForce RTX (CUDA 12.4 / Driver 570.86)

Type <span class="term-cyan term-bold">'help'</span> to inspect simulated commands or test the ISO generator.</pre>`;
    this.appendOutput(motd);
  }

  executeCommand(cmd) {
    // Print prompt line
    this.appendOutput(`
      <div style="margin-top: 0.5rem; margin-bottom: 0.25rem;">
        <span class="terminal-prompt-label">liveuser@apex:~$</span> <span style="color:#ffffff;">${this.escapeHtml(cmd)}</span>
      </div>
    `);

    const normalized = cmd.trim().replace(/\s+/g, ' ').replace(/^sudo\s+/i, '');
    const parts = normalized.split(' ');
    const root = (parts[0] || '').toLowerCase();

    switch (root) {
      case 'help':
        this.appendOutput(`
<pre><span class="term-bold">Available Interactive Commands:</span>
  <span class="term-cyan">motd</span>              Print the dynamic pre-login issue banner and telemetry
  <span class="term-cyan">editions</span>          Display the 6 distribution baselines and VolIDs
  <span class="term-cyan">apex-admin</span>        Launch the interactive Apex Control Center menu
  <span class="term-cyan">apex-firewall</span>     Inspect universal firewall status & active profiles
  <span class="term-cyan">apex-gpg</span>          Display GPG release signing authority & fingerprints
  <span class="term-cyan">apex-cache</span>        Inspect or prune /var/cache/apex-build (--prune dnf|apt|pacman|all)
  <span class="term-cyan">run-container-build</span> Simulate containerized appliance ISO generation
  <span class="term-cyan">apex-clean-storage</span> Simulate deep system storage reclamation
  <span class="term-cyan">manage-assets</span>      Inspect branding assets and custom drop-in folder
  <span class="term-cyan">build-iso</span>         Simulate the universal Live ISO generator script
  <span class="term-cyan">apex-fetch-model</span>  Simulate the AI model downloader utility
  <span class="term-cyan">podman ps</span>         Inspect active container Quadlets and services
  <span class="term-cyan">zramctl</span>           Inspect ZRAM memory swap device and compression
  <span class="term-cyan">uname -a</span>          Print kernel architecture and release
  <span class="term-cyan">clear</span>             Clear the terminal screen
</pre>`);
        break;

      case 'motd':
        this.renderMotd();
        break;

      case 'editions':
        this.appendOutput(`
<pre><span class="term-bold">Apex OS Unified Distribution Matrix:</span>
┌─────────────────────┬──────────────────┬───────────────────┬─────────────────────┐
│ Edition             │ Baseline         │ Desktop / Role    │ Volume ID (<=32)    │
├─────────────────────┼──────────────────┼───────────────────┼─────────────────────┤
│ <span class="term-cyan">Apex Edge</span>           │ Fedora 44        │ GNOME 48 / Plasma6│ APEX-EDGE-44-WS     │
│ <span class="term-magenta">Apex Edge AI Studio</span> │ Fedora 44 + CUDA │ ComfyUI Native    │ APEX-EDGE-44-AI     │
│ <span class="term-blue">Apex Velocity</span>       │ Arch Rolling     │ GNOME 48 Wayland  │ APEX_VELOCITY       │
│ <span class="term-yellow">Apex Pulse</span>          │ Ubuntu LTS       │ GNOME 48 / Plasma6│ APEX_PULSE_LTS      │
│ <span class="term-magenta">Apex Horizon</span>        │ Debian 13        │ GNOME 48 Calamares│ APEX_HORIZON_13     │
│ <span class="term-green">Apex Iron</span>           │ Rocky Linux 9    │ GNOME 40 / Server │ APEX-IRON-9-SRV     │
│ <span class="term-blue">Apex Core</span>           │ AlmaLinux 9      │ GNOME 40 / Server │ APEX-CORE-9-SRV     │
└─────────────────────┴──────────────────┴───────────────────┴─────────────────────┘</pre>`);
        break;

      case 'apex-admin':
        this.appendOutput(`
<pre><span class="term-bold term-cyan">==================================================================</span>
<span class="term-bold">                Apex OS: Control Center (v1.0.0)             </span>
<span class="term-bold term-cyan">==================================================================</span>
  [1] <span class="term-cyan">Firewall Configuration</span>          (ufw / firewalld / nftables)
  [2] <span class="term-cyan">Static Network Configuration</span>    (IP, Subnet, Gateway, DNS)
  [3] <span class="term-cyan">Clean System Storage</span>            (Journal, Caches, Containers)
  [4] <span class="term-cyan">Update Linux System</span>             (Safe OS Updates)
  [5] <span class="term-cyan">Upgrade Distribution Release</span>    (Debian dist-upgrade / DNF)
  [6] <span class="term-cyan">User Account Management</span>         (Create user, SSH keys)
  [7] <span class="term-cyan">Desktop Environment Installer</span>   (GNOME, KDE, XFCE...)
  [8] <span class="term-cyan">GitLab Server Setup</span>             (Omnibus CE/EE)
  [9] <span class="term-cyan">Post-Install Hardening</span>          (Baseline provisioning)
  [W] <span class="term-yellow">Web Management Console</span>          (http://127.0.0.1:3000)
<span class="term-bold term-cyan">==================================================================</span>
Active Backend: <span class="term-green">firewalld + NetworkManager (Fedora 44 Baseline)</span>
Packaging: <span class="term-blue">apex-admin-tools (RPM / DEB / Arch PKGBUILD)</span></pre>`);
        break;

      case 'apex-firewall':
        this.appendOutput(`
<pre><span class="term-bold">[+] Apex Firewall Manager (Configure-Firewall.sh)</span>
Backend Detected: <span class="term-green">firewalld</span> (Default Zone: <span class="term-cyan">FedoraWorkstation</span>)
Active Status:    <span class="term-green">RUNNING</span>
Rollback Safe:    <span class="term-yellow">Enabled (30-second automated timeout)</span>

<span class="term-bold">Active Rules:</span>
  • Port 22/tcp     -> <span class="term-green">ACCEPT</span> (Rate-limited: 6 attempts / 30s)
  • Port 80/tcp     -> <span class="term-green">ACCEPT</span> (Profile: Web Server)
  • Port 443/tcp    -> <span class="term-green">ACCEPT</span> (Profile: Web Server)
  • Port 8188/tcp   -> <span class="term-cyan">ACCEPT</span> (Profile: ComfyUI AI Studio)
  • Port 9090/tcp   -> <span class="term-cyan">ACCEPT</span> (Profile: Cockpit Console)

Backup snapshot saved: <span class="term-gray">/var/backups/firewall-config/firewalld-preflight.bak</span></pre>`);
        break;

      case 'apex-clean-storage':
        this.appendOutput(`
<pre><span class="term-bold">[+] Apex Storage Reclamation (Clean-System-Storage.sh)</span>
[1/5] Vacuuming systemd journal logs (--vacuum-size=128M)...  <span class="term-green">Freed 482 MB</span>
[2/5] Purging DNF / APT package manager cache...               <span class="term-green">Freed 1.14 GB</span>
[3/5] Cleaning Podman unused container layers & build cache... <span class="term-green">Freed 2.38 GB</span>
[4/5] Pruning unreferenced Flatpak / Snap runtimes...         <span class="term-green">Freed 620 MB</span>
[5/5] Flushing /var/tmp and /tmp scratch files...              <span class="term-green">Freed 185 MB</span>
<span class="term-bold term-green">[✓] Total Storage Reclaimed: 4.80 GB</span></pre>`);
        break;

      case 'manage-assets':
        this.appendOutput(`
<pre><span class="term-bold">[+] Apex Visual Asset Manager (scripts/manage-assets.sh)</span>
Usage: manage-assets [list | add-avatar &lt;file&gt; | add-wallpaper &lt;file&gt; | auto-import | sync]

<span class="term-bold">Installed Profile Avatars (8):</span>
  • <span class="term-cyan">apex-default.png</span>         (Flagship Cyan) [DEFAULT -&gt; /etc/skel/.face]
  • <span class="term-green">apex-matrix-emerald.png</span>  (Hacker Terminal)
  • <span class="term-magenta">apex-neon-violet.png</span>     (Synthwave Violet)
  • <span class="term-yellow">apex-solar-amber.png</span>     (Solar Core)
  • <span class="term-blue">apex-quantum-blue.png</span>    (Electric Blue)
  • <span class="term-cyan">apex-cyber-cyan.png</span>      (Turquoise)
  • <span class="term-red">apex-crimson-red.png</span>     (Sentinel Red)
  • <span class="term-gray">apex-stealth-slate.png</span>   (Monochrome Titanium)

<span class="term-bold">Drop-in Folder:</span> <span class="term-cyan">custom-assets/</span>
One-click import: <span class="term-yellow">.\\scripts\\import-assets.ps1</span></pre>`);
        break;

      case 'build-iso':
        this.appendOutput(`
<pre><span class="term-bold">Apex OS Universal Image Builder (scripts/build-iso.sh)</span>
Usage: sudo ./scripts/build-iso.sh [OPTIONS]

Options:
  --distro  [fedora|rocky|alma]      Target distribution ecosystem
  --release [44|9]                   Release version identifier
  --spin    [workstation|kde|xfce|server|ai] Target desktop or headless profile
  --no-virt                          Run direct chroot build (requires root & loop)
  --test                             Trigger post-build automated QEMU smoke test

Example:
  <span class="term-cyan">sudo ./scripts/build-iso.sh --distro fedora --release 44 --spin ai</span></pre>`);
        break;

      case 'apex-fetch-model':
        const flag = parts[1] || '--list';
        if (flag === '--list') {
          this.appendOutput(`
<pre><span class="term-bold">Curated Models in Apex AI Registry:</span>
  • <span class="term-cyan">sdxl-base-1.0</span>       Stable Diffusion XL Base (6.94 GB) -> /var/lib/comfyui/models/checkpoints/
  • <span class="term-cyan">flux-1-schnell</span>      FLUX.1 Schnell 4-step (23.8 GB)   -> /var/lib/comfyui/models/unet/
  • <span class="term-cyan">sd-turbo</span>            SD Turbo Realtime 512 (2.1 GB)    -> /var/lib/comfyui/models/checkpoints/
  • <span class="term-cyan">controlnet-canny</span>    ControlNet 1.1 Canny (1.45 GB)    -> /var/lib/comfyui/models/controlnet/

Use: <span class="term-yellow">apex-fetch-model --get &lt;model-name&gt;</span> to download with SHA-256 validation.</pre>`);
        } else if (flag === '--get') {
          const modelName = parts[2] || 'sd-turbo';
          this.appendOutput(`
<pre>[+] Fetching model: <span class="term-cyan">${this.escapeHtml(modelName)}</span>
[+] Target Directory: /var/lib/comfyui/models/checkpoints/
[+] Downloading: 100% [==================================] 2.1 GB (78.4 MB/s)
[+] Verifying SHA-256 checksum... <span class="term-green">OK</span>
[+] Permissions granted to group: <span class="term-blue">comfyui</span>
[✓] Model ready in ComfyUI workflow graph.</pre>`);
        } else {
          this.appendOutput(`<div class="term-yellow">Unknown argument. Try 'apex-fetch-model --list' or 'apex-fetch-model --get sd-turbo'</div>`);
        }
        break;

      case 'podman':
        if (parts[1] === 'ps') {
          this.appendOutput(`
<pre>CONTAINER ID  IMAGE                              COMMAND               CREATED        STATUS            PORTS                   NAMES
a8f192b0c3d4  ghcr.io/comfyanonymous/comfyui:cu124  python main.py --...  2 hours ago    Up 2 hours        0.0.0.0:8188->8188/tcp  comfyui-quadlet
3c9e11f0a2e7  systemd/cockpit-ws:latest          /usr/libexec/cock...  4 days ago     Up 4 days (socket) 0.0.0.0:9090->9090/tcp  cockpit-service</pre>`);
        } else {
          this.appendOutput(`<pre>Emulated podman. Try: <span class="term-cyan">podman ps</span></pre>`);
        }
        break;

      case 'apex-gpg':
        this.appendOutput(`
<pre><span class="term-bold term-cyan">==================================================================</span>
<span class="term-bold">           Apex OS GPG Release Signing Authority (v1.0.0)         </span>
<span class="term-bold term-cyan">==================================================================</span>
  Key ID:       <span class="term-yellow">7B3D9656E9326201</span> [Ed25519 - No Expiration]
  Fingerprint:  <span class="term-cyan">EFCB 642C 5A66 6DD9 5C60 01E7 7B3D 9656 E932 6201</span>
  User ID:      <span class="term-green">Apex OS Release Signing Key &lt;security@apex-os.org&gt;</span>
  Keyring:      /app/applet/.gnupg-apex/ (Permissions: 0700)
  Public Key:   <span class="term-blue">/etc/pki/rpm-gpg/RPM-GPG-KEY-apex-release</span>
  Status:       <span class="term-green">ACTIVE &amp; TRUSTED</span>

  Signing Pipelines:
    • RPM Packages:    <span class="term-cyan">rpmsign --addsign --key-id 7B3D9656E9326201</span>
    • Repo Metadata:   <span class="term-cyan">gpg --detach-sign --armor repomd.xml</span>
    • ISO Manifest:    <span class="term-cyan">gpg --clearsign SHA256SUMS.txt</span>
<span class="term-bold term-cyan">==================================================================</span></pre>`);
        break;

      case 'apex-cache':
      case './scripts/setup-cache.sh':
      case 'scripts/setup-cache.sh': {
        const subArg = parts[1] || '--status';
        if (subArg === '--prune') {
          const pruneTarget = (parts[2] || '').toLowerCase();
          if (pruneTarget === 'dnf') {
            this.appendOutput(`
<pre><span class="term-bold">=== Pruning DNF Package Cache (/var/cache/apex-build/dnf) ===</span>
[+] Running: <span class="term-cyan">dnf clean all --setopt=cachedir=/var/cache/apex-build/dnf</span>
[+] Removing 4,821 cached RPM packages...
[+] Rebuilding shared sticky directory (/var/cache/apex-build/dnf, mode 1777)
<span class="term-bold term-green">[✓] DNF cache pruned successfully. Reclaimed: 18.4 GB</span></pre>`);
          } else if (pruneTarget === 'apt') {
            this.appendOutput(`
<pre><span class="term-bold">=== Pruning APT Package Cache (/var/cache/apex-build/apt) ===</span>
[+] Running: <span class="term-cyan">apt-get clean -o Dir::Cache::archives=/var/cache/apex-build/apt/archives</span>
[+] Removing 3,150 cached DEB archives...
[+] Restoring partial staging dir (/var/cache/apex-build/apt/archives/partial, mode 1777)
<span class="term-bold term-green">[✓] APT cache pruned successfully. Reclaimed: 12.1 GB</span></pre>`);
          } else if (pruneTarget === 'pacman') {
            this.appendOutput(`
<pre><span class="term-bold">=== Pruning Pacman Package Cache (/var/cache/apex-build/pacman) ===</span>
[+] Running: <span class="term-cyan">paccache -rk0 -c /var/cache/apex-build/pacman</span>
[+] Removing 1,280 cached .pkg.tar.zst archives...
[+] Rebuilding shared sticky directory (/var/cache/apex-build/pacman, mode 1777)
<span class="term-bold term-green">[✓] Pacman cache pruned successfully. Reclaimed: 9.7 GB</span></pre>`);
          } else if (pruneTarget === 'all') {
            this.appendOutput(`
<pre><span class="term-bold">=== Cleaning All Apex OS Package Caches (/var/cache/apex-build) ===</span>
[+] Purged /var/cache/apex-build/dnf    (4,821 RPMs -> <span class="term-green">18.4 GB freed</span>)
[+] Purged /var/cache/apex-build/apt    (3,150 DEBs -> <span class="term-green">12.1 GB freed</span>)
[+] Purged /var/cache/apex-build/pacman (1,280 PKGs -> <span class="term-green">9.7 GB freed</span>)
[+] Reinitialized sticky 1777 directory layout under /var/cache/apex-build
<span class="term-bold term-green">[✓] Total Cache Reclaimed: 40.2 GB</span></pre>`);
          } else {
            this.appendOutput(`<pre><span class="term-yellow">Usage: apex-cache --prune [dnf|apt|pacman|all]</span></pre>`);
          }
        } else if (subArg === '--clean') {
          this.appendOutput(`
<pre><span class="term-bold">=== Cleaning All Apex OS Package Caches (/var/cache/apex-build) ===</span>
[+] Purged /var/cache/apex-build/dnf    (4,821 RPMs -> <span class="term-green">18.4 GB freed</span>)
[+] Purged /var/cache/apex-build/apt    (3,150 DEBs -> <span class="term-green">12.1 GB freed</span>)
[+] Purged /var/cache/apex-build/pacman (1,280 PKGs -> <span class="term-green">9.7 GB freed</span>)
[+] Reinitialized sticky 1777 directory layout under /var/cache/apex-build
<span class="term-bold term-green">[✓] Total Cache Reclaimed: 40.2 GB</span></pre>`);
        } else {
          this.appendOutput(`
<pre><span class="term-bold term-cyan">==================================================================</span>
<span class="term-bold">       Apex OS Multi-Distribution Package Cache (/var/cache)      </span>
<span class="term-bold term-cyan">==================================================================</span>
  Cache Root:   <span class="term-cyan">/var/cache/apex-build</span> (Mode: 1777 shared sticky)
  
  Ecosystem Storage Metrics:
    [DNF / RPM]   Size: <span class="term-green">18.4 GB</span>  | Cached Packages: <span class="term-yellow">4,821 RPMs</span>
    [APT / DEB]   Size: <span class="term-green">12.1 GB</span>  | Cached Packages: <span class="term-yellow">3,150 DEBs</span>
    [Pacman/PKG]  Size: <span class="term-green">9.7 GB</span>   | Cached Packages: <span class="term-yellow">1,280 PKGs</span>
    [Mock Root]   Size: <span class="term-green">4.2 GB</span>   | Active Chroots:   <span class="term-yellow">EL9 x86_64</span>
  
  Cache Efficiency:
    • Repeat Build Acceleration: <span class="term-green">~3.2x faster</span> (22m -> 6m 45s)
    • Network Bandwidth Saved:   <span class="term-cyan">44.4 GB per full matrix cycle</span>
    • DNF keepcache=1 status:    <span class="term-green">ENABLED</span>
<span class="term-bold term-cyan">==================================================================</span></pre>`);
        }
        break;
      }

      case 'dnf':
        if (parts[1] === 'clean') {
          this.appendOutput(`<pre>[+] Executed DNF clean targeting <span class="term-cyan">/var/cache/apex-build/dnf</span> -> <span class="term-green">18.4 GB freed</span></pre>`);
        } else {
          this.appendOutput(`<pre>Emulated dnf. Try: <span class="term-cyan">dnf clean all --setopt=cachedir=/var/cache/apex-build/dnf</span></pre>`);
        }
        break;

      case 'apt-get':
        if (parts[1] === 'clean') {
          this.appendOutput(`<pre>[+] Executed APT archive clean targeting <span class="term-cyan">/var/cache/apex-build/apt/archives</span> -> <span class="term-green">12.1 GB freed</span></pre>`);
        } else {
          this.appendOutput(`<pre>Emulated apt-get. Try: <span class="term-cyan">apt-get clean -o Dir::Cache::archives=/var/cache/apex-build/apt/archives</span></pre>`);
        }
        break;

      case 'paccache':
        this.appendOutput(`<pre>[+] Executed paccache -rk0 targeting <span class="term-cyan">/var/cache/apex-build/pacman</span> -> <span class="term-green">9.7 GB freed</span></pre>`);
        break;

      case 'run-container-build':
        this.appendOutput(`
<pre><span class="term-bold">[+] Launching Apex OS Container Appliance (Podman)</span>
[+] Containerfile: <span class="term-cyan">Containerfile.builder</span> (Fedora 44 Base)
[+] Image:         <span class="term-yellow">apex-iso-builder:latest</span>
[+] Engine:        podman 5.0.2 (rootless + privileged loop mounts)
[+] Mounted Volumes:
    • /dev:/dev (loop control active)
    • /var/cache/apex-build:/var/cache/apex-build:z
    • /workspace:/workspace:z
    • /out:/out:z
[+] Executing Container Command:
    <span class="term-cyan">./scripts/build-iso.sh --distro fedora --release 44 --spin ai --use-cache --gpg-sign --outdir /out</span>
[✓] Output Target: <span class="term-green">/out/Apex-Fedora-Ai-Live-44_x86_64.iso</span> (Signed SHA256SUMS.txt.asc generated)</pre>`);
        break;

      case 'zramctl':
        this.appendOutput(`
<pre>NAME       ALGORITHM DISKSIZE  DATA  COMPR  TOTAL STREAMS MOUNTPOINT
/dev/zram0 zstd         31.2G  1.2G 380.4M 412.0M      16 [SWAP]
Memory Compression Ratio: <span class="term-green">3.15x</span> | Zero-paging overhead.</pre>`);
        break;

      case 'uname':
        this.appendOutput(`<pre>Linux apex-workstation 6.14.0-58.fc44.x86_64 #1 SMP PREEMPT_DYNAMIC Sun Mar 29 18:22:10 UTC 2026 x86_64 GNU/Linux</pre>`);
        break;

      case 'clear':
        this.clear();
        break;

      default:
        this.appendOutput(`
<pre><span class="term-magenta">bash: command not found: ${this.escapeHtml(cmd)}</span>
Type <span class="term-cyan">'help'</span> to see available simulated commands.</pre>`);
        break;
    }
  }

  escapeHtml(str) {
    return str.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
  }
}

// Global hook for quick-command buttons
window.runTermCommand = function(cmd) {
  if (window.apexTerminal) {
    const input = window.apexTerminal.input;
    input.value = cmd;
    window.apexTerminal.executeCommand(cmd);
    input.value = '';
    window.apexTerminal.scrollToBottom();
    input.focus();
  }
};
