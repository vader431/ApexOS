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
      dev: true,
      cache: true,
      gpg: true,
      container: false
    };

    // Build tracker simulation state
    this.buildState = 'idle'; // 'idle' | 'running' | 'completed' | 'aborted' | 'failed'
    this.buildProgress = 0;
    this.currentStage = 0;
    this.totalStages = 7;
    this.buildStartTime = 0;
    this.elapsedTimerId = null;
    this.stepTimeouts = [];
    this.logEntries = [];

    // Host Pre-Flight Prerequisites state
    this.prerequisites = {
      root: false,
      space: false,
      loop: true
    };

    this.currentMeta = {
      volId: 'APEX-EDGE-44-AI',
      buildCommand: '',
      recipePath: 'kickstarts/apex-edge-44-ai-workstation.ks',
      installerTool: 'livemedia-creator (Lorax)',
      description: '',
      isoName: 'Apex-Edge-AI-Workstation-Live-44_x86_64.iso'
    };

    this.init();
  }

  init() {
    // Bind option card buttons for Distro
    document.querySelectorAll('[data-config-distro]').forEach(btn => {
      btn.addEventListener('click', () => {
        document.querySelectorAll('[data-config-distro]').forEach(b => b.classList.remove('active'));
        btn.classList.add('active');
        this.distro = btn.getAttribute('data-config-distro');
        this.updateFlavorAvailability();
        this.render();
        this.resetBuildTracker(true);
      });
    });

    // Bind option card buttons for Flavor / Role
    document.querySelectorAll('[data-config-flavor]').forEach(btn => {
      btn.addEventListener('click', () => {
        document.querySelectorAll('[data-config-flavor]').forEach(b => b.classList.remove('active'));
        btn.classList.add('active');
        this.flavor = btn.getAttribute('data-config-flavor');
        this.render();
        this.resetBuildTracker(true);
      });
    });

    // Bind Storage radio buttons
    document.querySelectorAll('[data-config-storage]').forEach(btn => {
      btn.addEventListener('click', () => {
        document.querySelectorAll('[data-config-storage]').forEach(b => b.classList.remove('active'));
        btn.classList.add('active');
        this.storage = btn.getAttribute('data-config-storage');
        this.render();
        this.resetBuildTracker(true);
      });
    });

    // Bind Feature Checkboxes
    const chkCuda = document.getElementById('chk-cuda');
    const chkZram = document.getElementById('chk-zram');
    const chkFlatpak = document.getElementById('chk-flatpak');
    const chkDev = document.getElementById('chk-dev');
    const chkCache = document.getElementById('chk-cache');
    const chkGpg = document.getElementById('chk-gpg');
    const chkContainer = document.getElementById('chk-container');

    if (chkCuda) chkCuda.addEventListener('change', (e) => { this.options.cuda = e.target.checked; this.render(); this.resetBuildTracker(true); });
    if (chkZram) chkZram.addEventListener('change', (e) => { this.options.zram = e.target.checked; this.render(); this.resetBuildTracker(true); });
    if (chkFlatpak) chkFlatpak.addEventListener('change', (e) => { this.options.flatpak = e.target.checked; this.render(); this.resetBuildTracker(true); });
    if (chkDev) chkDev.addEventListener('change', (e) => { this.options.dev = e.target.checked; this.render(); this.resetBuildTracker(true); });
    if (chkCache) chkCache.addEventListener('change', (e) => { this.options.cache = e.target.checked; this.render(); this.resetBuildTracker(true); });
    if (chkGpg) chkGpg.addEventListener('change', (e) => { this.options.gpg = e.target.checked; this.render(); this.resetBuildTracker(true); });
    if (chkContainer) chkContainer.addEventListener('change', (e) => { this.options.container = e.target.checked; this.render(); this.resetBuildTracker(true); });

    // Bind Host Prerequisite Checkboxes
    const chkPrereqRoot = document.getElementById('chk-prereq-root');
    const chkPrereqSpace = document.getElementById('chk-prereq-space');
    const chkPrereqLoop = document.getElementById('chk-prereq-loop');
    const toggleAllPrereqBtn = document.getElementById('prereq-toggle-all-btn');

    if (chkPrereqRoot) {
      this.prerequisites.root = chkPrereqRoot.checked;
      chkPrereqRoot.addEventListener('change', (e) => {
        this.prerequisites.root = e.target.checked;
        this.updatePrereqUI();
      });
    }

    if (chkPrereqSpace) {
      this.prerequisites.space = chkPrereqSpace.checked;
      chkPrereqSpace.addEventListener('change', (e) => {
        this.prerequisites.space = e.target.checked;
        this.updatePrereqUI();
      });
    }

    if (chkPrereqLoop) {
      this.prerequisites.loop = chkPrereqLoop.checked;
      chkPrereqLoop.addEventListener('change', (e) => {
        this.prerequisites.loop = e.target.checked;
        this.updatePrereqUI();
      });
    }

    if (toggleAllPrereqBtn) {
      toggleAllPrereqBtn.addEventListener('click', () => {
        const allMet = this.prerequisites.root && this.prerequisites.space && this.prerequisites.loop;
        const targetState = !allMet;
        this.setAllPrerequisites(targetState);
        if (window.showToast) {
          if (targetState) {
            window.showToast('All host pre-flight prerequisites verified (root, ≥25 GB /var/tmp, loop0).', 'success');
          } else {
            window.showToast('Simulated unprivileged host state with low /var/tmp disk space.', 'warning');
          }
        }
      });
    }

    // Copy command button
    const copyBtn = document.getElementById('copy-cmd-btn');
    if (copyBtn) {
      copyBtn.addEventListener('click', () => {
        const cmdText = document.getElementById('code-command-output').innerText;
        const copyFn = window.copyTextToClipboard || ((t) => navigator.clipboard.writeText(t));
        copyFn(cmdText)
          .then(() => {
            if (window.showToast) {
              window.showToast('Build command copied to clipboard!');
            }
          })
          .catch(() => {
            if (window.showToast) {
              window.showToast('Unable to access clipboard. Copy command manually.', 'warning');
            }
          });
      });
    }

    // Simulate Build button
    const simBtn = document.getElementById('simulate-build-btn');
    if (simBtn) {
      simBtn.addEventListener('click', () => {
        if (this.buildState === 'running') {
          this.abortBuildSimulation();
        } else {
          this.startBuildSimulation();
        }
      });
    }

    // Reset Build Tracker button
    const resetBtn = document.getElementById('reset-build-btn');
    if (resetBtn) {
      resetBtn.addEventListener('click', () => {
        this.resetBuildTracker(false);
        if (window.showToast) {
          window.showToast('Build status tracker reset.');
        }
      });
    }

    // Copy Build Log button
    const copyLogBtn = document.getElementById('copy-build-log-btn');
    if (copyLogBtn) {
      copyLogBtn.addEventListener('click', () => {
        const plainLogs = this.logEntries
          .map(entry => `${entry.ts} [${entry.tag}] ${entry.msg}`)
          .join('\n');
        const copyFn = window.copyTextToClipboard || ((t) => navigator.clipboard.writeText(t));
        copyFn(plainLogs || 'No build logs recorded.')
          .then(() => {
            if (window.showToast) {
              window.showToast('Build pipeline log copied to clipboard!');
            }
          })
          .catch(() => {
            if (window.showToast) {
              window.showToast('Unable to access clipboard. Copy log manually.', 'warning');
            }
          });
      });
    }

    this.updatePrereqUI();
    this.render();
    this.resetBuildTracker(true);
  }

  setAllPrerequisites(fulfilled) {
    this.prerequisites.root = fulfilled;
    this.prerequisites.space = fulfilled;
    this.prerequisites.loop = fulfilled;

    const chkPrereqRoot = document.getElementById('chk-prereq-root');
    const chkPrereqSpace = document.getElementById('chk-prereq-space');
    const chkPrereqLoop = document.getElementById('chk-prereq-loop');

    if (chkPrereqRoot) chkPrereqRoot.checked = fulfilled;
    if (chkPrereqSpace) chkPrereqSpace.checked = fulfilled;
    if (chkPrereqLoop) chkPrereqLoop.checked = fulfilled;

    this.updatePrereqUI();
  }

  updatePrereqUI() {
    const rootMeta = document.getElementById('prereq-root-meta');
    const spaceMeta = document.getElementById('prereq-space-meta');
    const loopMeta = document.getElementById('prereq-loop-meta');
    const statusLabel = document.getElementById('prereq-status-label');
    const toggleBtn = document.getElementById('prereq-toggle-all-btn');

    if (rootMeta) {
      rootMeta.innerText = this.prerequisites.root
        ? 'Verified: UID 0 (sudo root session active)'
        : 'Current: unprivileged user (UID 1000 — missing sudo)';
      rootMeta.className = `prereq-item-meta ${this.prerequisites.root ? 'met' : 'unmet'}`;
    }

    if (spaceMeta) {
      spaceMeta.innerText = this.prerequisites.space
        ? 'Verified: 42.8 GB free in /var/tmp (≥ 25 GB required)'
        : 'Current: 8.4 GB available in /var/tmp (requires ≥ 25 GB)';
      spaceMeta.className = `prereq-item-meta ${this.prerequisites.space ? 'met' : 'unmet'}`;
    }

    if (loopMeta) {
      loopMeta.innerText = this.prerequisites.loop
        ? 'Verified: SELinux permissive & /dev/loop0 free'
        : 'Current: SELinux enforcing / no free loop device';
      loopMeta.className = `prereq-item-meta ${this.prerequisites.loop ? 'met' : 'unmet'}`;
    }

    const allMet = this.prerequisites.root && this.prerequisites.space && this.prerequisites.loop;

    if (statusLabel) {
      statusLabel.innerText = allMet ? 'Verified' : 'Action Required';
      statusLabel.className = `prereq-status-label ${allMet ? 'verified' : 'unverified'}`;
    }

    if (toggleBtn) {
      toggleBtn.innerText = allMet ? 'Uncheck All' : 'Fulfill All';
    }
  }

  validatePrerequisites() {
    const missing = [];
    const errors = [];

    if (!this.prerequisites.root) {
      missing.push('Root privileges (sudo / UID 0)');
      errors.push('Permission denied (EACCES): chroot and livemedia-creator require root privileges (UID 0 / sudo).');
    }

    if (!this.prerequisites.space) {
      missing.push('≥ 25 GB free disk space in /var/tmp (only 8.4 GB available)');
      errors.push('Insufficient storage (ENOSPC): /var/tmp has 8.4 GB free; at least 25.0 GB is required for SquashFS staging.');
    }

    if (!this.prerequisites.loop) {
      missing.push('Loopback device (/dev/loop0) & permissive SELinux');
      errors.push('Loop mount blocked (EPERM): SELinux must be permissive (setenforce 0) with a free /dev/loop* device.');
    }

    return {
      valid: missing.length === 0,
      missing,
      errors
    };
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

  selectPreset(distro, flavor, autoStart = false) {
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
    this.resetBuildTracker(true);

    // Scroll smoothly to configurator
    const el = document.getElementById('configurator');
    if (el) {
      el.scrollIntoView({ behavior: 'smooth', block: 'start' });
    }

    if (autoStart) {
      setTimeout(() => this.startBuildSimulation(), 350);
    }
  }

  render() {
    let volId = '';
    let buildCommand = '';
    let recipePath = '';
    let installerTool = '';
    let description = '';
    let isoName = '';

    const flagArgs = [];
    if (this.options.cuda) flagArgs.push('--with-cuda');
    if (this.options.zram) flagArgs.push('--zram-zstd');
    if (this.options.flatpak) flagArgs.push('--flathub');
    if (this.options.dev) flagArgs.push('--dev-suite');
    if (this.options.cache) flagArgs.push('--use-cache');
    else flagArgs.push('--no-cache');
    if (this.options.gpg) flagArgs.push('--gpg-sign');
    else flagArgs.push('--no-sign');
    const extraFlagsStr = flagArgs.length ? ' ' + flagArgs.join(' ') : '';

    const isContainer = this.options.container;
    const runnerPrefix = isContainer
      ? './scripts/run-container-build.sh'
      : 'sudo setenforce 0\nsudo ./scripts/build-iso.sh';

    // Calculate details based on Distro + Flavor
    if (this.distro === 'fedora') {
      installerTool = isContainer ? 'Podman Appliance (Containerfile.builder)' : 'livemedia-creator (Lorax)';
      if (this.flavor === 'ai') {
        volId = 'APEX-EDGE-44-AI';
        recipePath = 'kickstarts/apex-edge-44-ai-workstation.ks';
        isoName = 'Apex-Edge-AI-Workstation-Live-44_x86_64.iso';
        description = 'Fedora 44 Rawhide/Branch with GNOME 48/50, NVIDIA CUDA 12.4, ComfyUI Systemd Service & PyTorch 2.6.';
        buildCommand = `${runnerPrefix} --distro fedora --release 44 --spin ai${extraFlagsStr}`;
      } else if (this.flavor === 'workstation-kde') {
        volId = 'APEX-EDGE-44-KDE';
        recipePath = 'kickstarts/apex-edge-44-kde.ks';
        isoName = 'Apex-Edge-KDE-Live-44_x86_64.iso';
        description = 'Fedora 44 with KDE Plasma 6 (Wayland-native), SDDM autologin, and BreezeDark branding.';
        buildCommand = `${runnerPrefix} --distro fedora --release 44 --spin kde${extraFlagsStr}`;
      } else if (this.flavor === 'server') {
        volId = 'APEX-EDGE-44-SRV';
        recipePath = 'kickstarts/apex-edge-44-server.ks';
        isoName = 'Apex-Edge-Server-44_x86_64.iso';
        description = 'Fedora 44 Headless Server with Cockpit web console (:9090), Podman 5, and Btrfs subvolumes.';
        buildCommand = `${runnerPrefix} --distro fedora --release 44 --spin server${extraFlagsStr}`;
      } else if (this.flavor === 'xfce') {
        volId = 'APEX-EDGE-44-XFCE';
        recipePath = 'kickstarts/apex-edge-44-xfce.ks';
        isoName = 'Apex-Edge-XFCE-Live-44_x86_64.iso';
        description = 'Fedora 44 lightweight desktop with XFCE, LightDM greeter, and low memory footprint.';
        buildCommand = `${runnerPrefix} --distro fedora --release 44 --spin xfce${extraFlagsStr}`;
      } else {
        volId = 'APEX-EDGE-44-WS';
        recipePath = 'kickstarts/apex-edge-44-workstation.ks';
        isoName = 'Apex-Edge-Workstation-Live-44_x86_64.iso';
        description = 'Fedora 44 Flagship Workstation with GNOME 48, PipeWire, DNF 5, and developer productivity suite.';
        buildCommand = `${runnerPrefix} --distro fedora --release 44 --spin workstation${extraFlagsStr}`;
      }
    } else if (this.distro === 'arch') {
      installerTool = isContainer ? 'Podman Appliance (mkarchiso)' : 'mkarchiso (Archiso)';
      volId = 'APEX_VELOCITY';
      recipePath = 'archiso/apex-velocity/profiledef.sh';
      isoName = 'Apex-Velocity-Rolling_x86_64.iso';
      description = 'Arch Linux rolling release, GNOME 48 Wayland, Calamares installer, Snapper/Btrfs, and PipeWire.';
      buildCommand = `sudo ./scripts/build-arch-iso.sh${extraFlagsStr}`;
    } else if (this.distro === 'debian') {
      installerTool = isContainer ? 'Podman Appliance (live-build)' : 'live-build (Debian Trixie)';
      volId = 'APEX_HORIZON_13';
      recipePath = 'livebuild/apex-horizon/auto/config';
      isoName = 'Apex-Horizon-13-Trixie_amd64.iso';
      description = 'Debian 13 (Trixie), non-free firmware, Calamares installer, GNOME 48, and hybrid live ISO.';
      buildCommand = `sudo ./scripts/build-debian-iso.sh${extraFlagsStr}`;
    } else if (this.distro === 'ubuntu') {
      installerTool = isContainer ? 'Podman Appliance (Casper LTS)' : 'live-build (Casper LTS)';
      if (this.flavor === 'workstation-kde') {
        volId = 'APEX_PULSE_KDE';
        recipePath = 'livebuild/apex-pulse-kde/auto/config';
        isoName = 'Apex-Pulse-KDE-LTS_amd64.iso';
        description = 'Ubuntu LTS Noble/Resolute with KDE Plasma 6 (Wayland), Flatpak Flathub, native deb Firefox, and Calamares.';
        buildCommand = `sudo ./scripts/build-ubuntu-iso.sh --desktop kde${extraFlagsStr}`;
      } else {
        volId = 'APEX_PULSE_LTS';
        recipePath = 'livebuild/apex-pulse/auto/config';
        isoName = 'Apex-Pulse-Workstation-LTS_amd64.iso';
        description = 'Ubuntu LTS Noble/Resolute with GNOME 48, Flatpak-first, native deb Firefox repository, and Calamares.';
        buildCommand = `sudo ./scripts/build-ubuntu-iso.sh --desktop gnome${extraFlagsStr}`;
      }
    } else if (this.distro === 'rocky') {
      installerTool = isContainer ? 'Podman Appliance (Lorax EL9)' : 'livemedia-creator (Lorax)';
      if (this.flavor === 'server') {
        volId = 'APEX-IRON-9-SRV';
        recipePath = 'kickstarts/apex-iron-9-server.ks';
        isoName = 'Apex-Iron-Server-9_x86_64.iso';
        description = 'Rocky Linux 9 Enterprise Server, KVM virtualization, LVM on XFS, and Cockpit web console.';
        buildCommand = `${runnerPrefix} --distro rocky --release 9 --spin server${extraFlagsStr}`;
      } else {
        volId = 'APEX-IRON-9-WS';
        recipePath = 'kickstarts/apex-iron-9-workstation.ks';
        isoName = 'Apex-Iron-Workstation-Live-9_x86_64.iso';
        description = 'Rocky Linux 9 Enterprise Workstation, GNOME 40 enterprise baseline, PipeWire, and EPEL 9.';
        buildCommand = `${runnerPrefix} --distro rocky --release 9 --spin workstation${extraFlagsStr}`;
      }
    } else if (this.distro === 'alma') {
      installerTool = isContainer ? 'Podman Appliance (Lorax EL9)' : 'livemedia-creator (Lorax)';
      if (this.flavor === 'server') {
        volId = 'APEX-CORE-9-SRV';
        recipePath = 'kickstarts/apex-core-9-server.ks';
        isoName = 'Apex-Core-Server-9_x86_64.iso';
        description = 'AlmaLinux 9 Enterprise Cloud & Compute Server, Cockpit, Podman 5, and LVM storage.';
        buildCommand = `${runnerPrefix} --distro alma --release 9 --spin server${extraFlagsStr}`;
      } else {
        volId = 'APEX-CORE-9-WS';
        recipePath = 'kickstarts/apex-core-9-workstation.ks';
        isoName = 'Apex-Core-Workstation-Live-9_x86_64.iso';
        description = 'AlmaLinux 9 Community Workstation, GNOME 40 enterprise desktop, PipeWire, and CRB.';
        buildCommand = `${runnerPrefix} --distro alma --release 9 --spin workstation${extraFlagsStr}`;
      }
    }

    this.currentMeta = {
      volId,
      buildCommand,
      recipePath,
      installerTool,
      description,
      isoName
    };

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

  clearBuildTimers() {
    if (this.elapsedTimerId) {
      clearInterval(this.elapsedTimerId);
      this.elapsedTimerId = null;
    }
    this.stepTimeouts.forEach(t => clearTimeout(t));
    this.stepTimeouts = [];
  }

  formatElapsed(ms) {
    const totalSec = Math.max(0, ms / 1000);
    const mins = Math.floor(totalSec / 60);
    const secs = (totalSec % 60).toFixed(1).padStart(4, '0');
    return `${String(mins).padStart(2, '0')}:${secs}`;
  }

  updateTrackerUI({ state, stage, progress, phaseText }) {
    if (state) this.buildState = state;
    if (typeof stage === 'number') this.currentStage = stage;
    if (typeof progress === 'number') this.buildProgress = progress;

    const dotEl = document.getElementById('build-state-dot');
    const labelEl = document.getElementById('build-state-label');
    const stageEl = document.getElementById('build-stage-counter');
    const pctEl = document.getElementById('build-progress-pct');
    const fillEl = document.getElementById('build-progress-fill');
    const wrapEl = document.getElementById('build-progress-bar-wrap');
    const phaseEl = document.getElementById('build-phase-text');
    const simBtnText = document.getElementById('simulate-build-btn-text');

    if (dotEl) {
      dotEl.className = `build-state-indicator ${this.buildState}`;
    }

    if (labelEl) {
      labelEl.className = `build-state-label ${this.buildState}`;
      const stateMap = {
        idle: 'Ready',
        running: 'Building ISO',
        completed: 'Completed',
        aborted: 'Stopped',
        failed: 'Pre-Flight Failed'
      };
      labelEl.innerText = stateMap[this.buildState] || 'Ready';
    }

    if (stageEl) {
      stageEl.innerText = `Stage ${this.currentStage} / ${this.totalStages}`;
    }

    if (pctEl) {
      pctEl.innerText = `${Math.round(this.buildProgress)}%`;
    }

    if (fillEl) {
      fillEl.classList.remove('completed', 'aborted', 'failed');
      if (this.buildState === 'completed') fillEl.classList.add('completed');
      if (this.buildState === 'aborted') fillEl.classList.add('aborted');
      if (this.buildState === 'failed') fillEl.classList.add('failed');
      const scaleVal = Math.max(0, Math.min(1, this.buildProgress / 100));
      fillEl.style.transform = `scaleX(${scaleVal})`;
    }

    if (wrapEl) {
      wrapEl.setAttribute('aria-valuenow', String(Math.round(this.buildProgress)));
    }

    if (phaseEl && phaseText) {
      phaseEl.innerText = phaseText;
    }

    if (simBtnText) {
      if (this.buildState === 'running') {
        simBtnText.innerText = 'Stop Build';
      } else if (this.buildState === 'completed') {
        simBtnText.innerText = 'Rebuild ISO';
      } else {
        simBtnText.innerText = 'Simulate Build';
      }
    }
  }

  appendLog(tag, tagClass, msg, isMuted = false) {
    const elapsedMs = this.buildStartTime ? (performance.now() - this.buildStartTime) : 0;
    const ts = `[${this.formatElapsed(elapsedMs)}]`;
    this.logEntries.push({ ts, tag, msg });

    const logWin = document.getElementById('build-log-window');
    if (!logWin) return;

    const row = document.createElement('div');
    row.className = `build-log-line${isMuted ? ' log-muted' : ''}`;

    const tsSpan = document.createElement('span');
    tsSpan.className = 'log-ts';
    tsSpan.innerText = ts;

    const tagSpan = document.createElement('span');
    tagSpan.className = `log-tag ${tagClass}`;
    tagSpan.innerText = tag;

    const msgSpan = document.createElement('span');
    msgSpan.className = 'log-msg';
    msgSpan.innerText = msg;

    row.appendChild(tsSpan);
    row.appendChild(tagSpan);
    row.appendChild(msgSpan);
    logWin.appendChild(row);

    logWin.scrollTop = logWin.scrollHeight;
  }

  resetBuildTracker(silent = false) {
    this.clearBuildTimers();
    this.buildStartTime = 0;
    this.logEntries = [];

    const elapsedEl = document.getElementById('build-elapsed-time');
    if (elapsedEl) elapsedEl.innerText = '00:00.0';

    const logWin = document.getElementById('build-log-window');
    if (logWin) logWin.innerHTML = '';

    const { volId, recipePath, installerTool } = this.currentMeta;
    this.updateTrackerUI({
      state: 'idle',
      stage: 0,
      progress: 0,
      phaseText: `Awaiting build execution for ${volId}`
    });

    this.appendLog(
      'READY',
      'tag-info',
      `Target ${volId} (${installerTool}) queued via ${recipePath}.`,
      true
    );
  }

  abortBuildSimulation() {
    this.clearBuildTimers();
    this.appendLog('WARN', 'tag-warn', 'Build interrupted by user signal (SIGINT). Unmounting chroot...');
    this.updateTrackerUI({
      state: 'aborted',
      phaseText: `Build stopped at Stage ${this.currentStage} / ${this.totalStages}`
    });
    if (window.showToast) {
      window.showToast('ISO build simulation stopped.', 'warning');
    }
  }

  buildPipelineSteps() {
    const { volId, recipePath, installerTool, isoName } = this.currentMeta;
    const isRpm = ['fedora', 'rocky', 'alma'].includes(this.distro);
    const isArch = this.distro === 'arch';

    const flattenStep = isRpm
      ? `Running ksflatten -c ${recipePath} -o /var/tmp/flat-${volId.toLowerCase()}.ks`
      : isArch
        ? `Validating ${recipePath} and copying airootfs overlays to work_dir`
        : `Executing lb config in ${recipePath.replace('/auto/config', '')} with Calamares hooks`;

    const activeFlags = [];
    if (this.options.cuda) activeFlags.push('CUDA 12.4 repo');
    if (this.options.zram) activeFlags.push('100% RAM zstd ZRAM');
    if (this.options.flatpak) activeFlags.push('Flathub remote');
    if (this.options.dev) activeFlags.push('VS Code & developer toolchain');
    const flagsSummary = activeFlags.length ? activeFlags.join(', ') : 'standard minimal profile';

    const pkgStep = isRpm
      ? `Installing @base-x and target spin RPM groups into /var/tmp/lmc-work-root`
      : isArch
        ? `pacstrap -C pacman.conf: installing packages.x86_64 into airootfs`
        : `debootstrap & apt-get: unpacking chroot package lists and Mozilla APT pin`;

    return [
      {
        delay: 250,
        stage: 1,
        progress: 12,
        phase: 'Stage 1/7: Host Pre-Flight & Loopback Validation',
        tag: 'STAGE',
        tagClass: 'tag-stage',
        msg: `Checking SELinux permissive mode, /dev/loop0 availability, and /var/tmp free space (42.8 GB free).`
      },
      {
        delay: 700,
        stage: 1,
        progress: 18,
        phase: 'Stage 1/7: ISO9660 Volume ID Verification',
        tag: 'OK',
        tagClass: 'tag-ok',
        msg: `Verified Volume ID "${volId}" (${volId.length}/32 chars) complies with ISO9660 strict standard.`
      },
      {
        delay: 1250,
        stage: 2,
        progress: 29,
        phase: 'Stage 2/7: Flattening Build Recipe & Snippets',
        tag: 'STAGE',
        tagClass: 'tag-stage',
        msg: flattenStep
      },
      {
        delay: 1850,
        stage: 3,
        progress: 44,
        phase: 'Stage 3/7: Synchronizing Package Repositories & GPG Keys',
        tag: 'INFO',
        tagClass: 'tag-info',
        msg: `Enabling feature layers: ${flagsSummary}. Verifying RPM-GPG-KEY-apex-release.`
      },
      {
        delay: 2550,
        stage: 4,
        progress: 62,
        phase: 'Stage 4/7: Chroot Package Transaction',
        tag: 'STAGE',
        tagClass: 'tag-stage',
        msg: pkgStep
      },
      {
        delay: 3300,
        stage: 5,
        progress: 76,
        phase: 'Stage 5/7: Executing %post Hooks & Compiling GLib Schemas',
        tag: 'INFO',
        tagClass: 'tag-info',
        msg: `Running glib-compile-schemas /usr/share/glib-2.0/schemas/ and applying 49-apex-liveuser.rules.`
      },
      {
        delay: 4100,
        stage: 6,
        progress: 91,
        phase: 'Stage 6/7: Compressing SquashFS & Mastering Hybrid UEFI/BIOS ISO',
        tag: 'STAGE',
        tagClass: 'tag-stage',
        msg: `Packing rootfs.img with zstd (-Xcompression-level 19) and embedding GRUB2 El Torito boot image.`
      },
      {
        delay: 4850,
        stage: 7,
        progress: 100,
        phase: `Completed: ~/ISO/${isoName} ready for QEMU verification`,
        tag: 'OK',
        tagClass: 'tag-ok',
        msg: `Artifact generated: ~/ISO/${isoName} (SHA-256 verified) via ${installerTool}.`,
        complete: true
      }
    ];
  }

  startBuildSimulation() {
    this.clearBuildTimers();

    // Validate host prerequisites before starting the ISO build
    const check = this.validatePrerequisites();
    if (!check.valid) {
      this.buildStartTime = 0;
      this.logEntries = [];

      const logWin = document.getElementById('build-log-window');
      if (logWin) logWin.innerHTML = '';

      this.updateTrackerUI({
        state: 'failed',
        stage: 0,
        progress: 8,
        phaseText: `Pre-flight check failed: ${check.missing.length} prerequisite(s) unmet`
      });

      check.errors.forEach(errMsg => {
        this.appendLog('ERROR', 'tag-error', errMsg);
      });
      this.appendLog(
        'WARN',
        'tag-warn',
        'ISO build aborted. Verify Host Pre-Flight Prerequisites above and retry.'
      );

      if (window.showToast) {
        window.showToast(
          `Cannot build ISO — missing prerequisites: ${check.missing.join('; ')}.`,
          'error',
          {
            title: 'Pre-Flight Prerequisite Alert',
            actionLabel: 'Fulfill & Build',
            onAction: () => {
              this.setAllPrerequisites(true);
              this.startBuildSimulation();
            }
          }
        );
      }
      return;
    }

    this.logEntries = [];

    const logWin = document.getElementById('build-log-window');
    if (logWin) logWin.innerHTML = '';

    this.buildStartTime = performance.now();
    const elapsedEl = document.getElementById('build-elapsed-time');

    this.elapsedTimerId = setInterval(() => {
      if (elapsedEl && this.buildState === 'running') {
        elapsedEl.innerText = this.formatElapsed(performance.now() - this.buildStartTime);
      }
    }, 100);

    const { volId, installerTool } = this.currentMeta;
    this.updateTrackerUI({
      state: 'running',
      stage: 1,
      progress: 4,
      phaseText: `Initializing ${installerTool} for ${volId}...`
    });

    this.appendLog('INFO', 'tag-info', `Starting ${installerTool} pipeline for Volume ID ${volId}...`);

    const steps = this.buildPipelineSteps();
    steps.forEach(step => {
      const tid = setTimeout(() => {
        if (this.buildState !== 'running') return;

        this.appendLog(step.tag, step.tagClass, step.msg);
        this.updateTrackerUI({
          state: step.complete ? 'completed' : 'running',
          stage: step.stage,
          progress: step.progress,
          phaseText: step.phase
        });

        if (step.complete) {
          this.clearBuildTimers();
          if (elapsedEl) {
            elapsedEl.innerText = this.formatElapsed(performance.now() - this.buildStartTime);
          }
          if (window.showToast) {
            window.showToast(`ISO build complete: ${this.currentMeta.isoName}`, 'success');
          }
        }
      }, step.delay);

      this.stepTimeouts.push(tid);
    });
  }
}

// Global instance setup
window.ApexConfigurator = ApexConfigurator;
