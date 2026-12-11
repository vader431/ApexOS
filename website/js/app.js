/**
 * Apex OS Main Web Application Orchestrator
 * Controls UI interactions, filters, theme previews, tabs, and notifications.
 */

document.addEventListener('DOMContentLoaded', () => {
  // 1. Initialize Terminal Simulator
  window.apexTerminal = new ApexTerminal('terminal-body', 'terminal-cli-input');

  // 2. Initialize Configurator
  window.apexConfigurator = new ApexConfigurator();

  // 3. Setup Edition Filter Tabs
  const filterBtns = document.querySelectorAll('.filter-btn');
  const editionCards = document.querySelectorAll('.edition-card');

  filterBtns.forEach(btn => {
    btn.addEventListener('click', () => {
      filterBtns.forEach(b => b.classList.remove('active'));
      btn.classList.add('active');

      const filter = btn.getAttribute('data-filter');

      editionCards.forEach(card => {
        if (filter === 'all') {
          card.style.display = 'flex';
        } else {
          const categories = card.getAttribute('data-category') || '';
          if (categories.includes(filter)) {
            card.style.display = 'flex';
          } else {
            card.style.display = 'none';
          }
        }
      });
    });
  });

  // 4. Setup Wallpaper Theme Toggle in Hero
  const btnDark = document.getElementById('theme-btn-dark');
  const btnLight = document.getElementById('theme-btn-light');
  const wpDark = document.getElementById('showcase-wp-dark');
  const wpLight = document.getElementById('showcase-wp-light');
  const captionEl = document.getElementById('showcase-caption');

  if (btnDark && btnLight && wpDark && wpLight) {
    btnDark.addEventListener('click', () => {
      btnDark.classList.add('active');
      btnLight.classList.remove('active');
      wpDark.classList.remove('hidden');
      wpLight.classList.add('hidden');
      if (captionEl) captionEl.innerText = 'Apex Cybernetic Dark UHD (GNOME 48 / Plasma 6 default)';
    });

    btnLight.addEventListener('click', () => {
      btnLight.classList.add('active');
      btnDark.classList.remove('active');
      wpLight.classList.remove('hidden');
      wpDark.classList.add('hidden');
      if (captionEl) captionEl.innerText = 'Apex Radiant Light UHD (Daytime workstation profile)';
    });
  }

  // 5. Setup Quickstart Guide Tabs
  const qsTabs = document.querySelectorAll('.qs-tab-btn');
  const qsContents = document.querySelectorAll('.qs-tab-content');

  qsTabs.forEach(tab => {
    tab.addEventListener('click', () => {
      qsTabs.forEach(t => t.classList.remove('active'));
      qsContents.forEach(c => c.classList.remove('active'));

      tab.classList.add('active');
      const targetId = tab.getAttribute('data-tab');
      const targetContent = document.getElementById(targetId);
      if (targetContent) {
        targetContent.classList.add('active');
      }
    });
  });

  // 6. Clipboard Helper with fallback for non-HTTPS iframe contexts
  function copyTextToClipboard(text) {
    if (navigator.clipboard && window.isSecureContext) {
      return navigator.clipboard.writeText(text);
    }
    return new Promise((resolve, reject) => {
      try {
        const textarea = document.createElement('textarea');
        textarea.value = text;
        textarea.setAttribute('readonly', '');
        textarea.style.position = 'fixed';
        textarea.style.top = '-9999px';
        textarea.style.left = '-9999px';
        document.body.appendChild(textarea);
        textarea.select();
        const ok = document.execCommand('copy');
        document.body.removeChild(textarea);
        if (ok) resolve();
        else reject(new Error('Clipboard copy failed'));
      } catch (err) {
        reject(err);
      }
    });
  }
  window.copyTextToClipboard = copyTextToClipboard;

  // Generic Copy Buttons in Quickstart
  document.querySelectorAll('.qs-copy-btn').forEach(btn => {
    btn.addEventListener('click', () => {
      const codeBlock = btn.parentElement.querySelector('code');
      if (codeBlock) {
        copyTextToClipboard(codeBlock.innerText.trim())
          .then(() => showToast('Snippet copied to clipboard!'))
          .catch(() => showToast('Unable to access clipboard. Select and copy manually.', 'warning'));
      }
    });
  });

  // 7. Control Center: Storage Optimization Panel (/var/cache/apex-build)
  const storagePanel = document.getElementById('storage-opt-panel');
  if (storagePanel) {
    const cacheTargets = {
      dnf: { label: 'DNF / RPM', sizeGb: 18.4, count: 4821, unit: 'RPMs', path: '/var/cache/apex-build/dnf', pruned: false },
      apt: { label: 'APT / DEB', sizeGb: 12.1, count: 3150, unit: 'DEBs', path: '/var/cache/apex-build/apt', pruned: false },
      pacman: { label: 'Pacman / PKG', sizeGb: 9.7, count: 1280, unit: 'PKGs', path: '/var/cache/apex-build/pacman', pruned: false }
    };

    const totalSizeEl = document.getElementById('storage-total-size');
    const totalPkgsEl = document.getElementById('storage-total-pkgs');
    const resetBtn = document.getElementById('storage-reset-btn');
    const pruneAllBtn = document.getElementById('storage-prune-all-btn');
    const inspectBtn = document.getElementById('storage-inspect-cache-btn');

    function renderStorageState() {
      let totalGb = 0;
      let totalPkgs = 0;
      let anyPruned = false;
      let allPruned = true;

      Object.entries(cacheTargets).forEach(([key, state]) => {
        if (state.pruned) {
          anyPruned = true;
        } else {
          allPruned = false;
          totalGb += state.sizeGb;
          totalPkgs += state.count;
        }

        const colEl = storagePanel.querySelector(`.storage-opt-col[data-cache-card="${key}"]`);
        const statusEl = document.getElementById(`storage-status-${key}`);
        const metricsEl = document.getElementById(`storage-metrics-${key}`);
        const pruneBtn = storagePanel.querySelector(`.storage-prune-btn[data-prune-target="${key}"]`);

        if (colEl) {
          colEl.classList.toggle('is-pruned', state.pruned);
        }
        if (statusEl) {
          statusEl.textContent = state.pruned ? 'Pruned' : 'Cached';
          statusEl.classList.toggle('is-pruned', state.pruned);
          statusEl.classList.toggle('is-cached', !state.pruned);
        }
        if (metricsEl) {
          metricsEl.textContent = state.pruned
            ? `0.0 GB · 0 ${state.unit}`
            : `${state.sizeGb.toFixed(1)} GB · ${state.count.toLocaleString()} ${state.unit}`;
        }
        if (pruneBtn) {
          pruneBtn.disabled = state.pruned;
          pruneBtn.textContent = state.pruned ? 'Pruned' : 'Simulate Prune';
        }
      });

      if (totalSizeEl) {
        totalSizeEl.textContent = `${totalGb.toFixed(1)} GB`;
      }
      if (totalPkgsEl) {
        totalPkgsEl.textContent = `${totalPkgs.toLocaleString()} packages`;
      }
      if (resetBtn) {
        resetBtn.disabled = !anyPruned;
      }
      if (pruneAllBtn) {
        pruneAllBtn.disabled = allPruned;
        pruneAllBtn.textContent = allPruned ? 'All Caches Pruned' : 'Prune All Caches';
      }
    }

    storagePanel.querySelectorAll('.storage-copy-btn').forEach(btn => {
      const originalLabel = btn.textContent.trim();
      btn.addEventListener('click', () => {
        const targetId = btn.getAttribute('data-copy-target');
        const ecosystem = btn.getAttribute('data-ecosystem') || 'Cache';
        const cmdEl = targetId ? document.getElementById(targetId) : null;
        if (!cmdEl) return;

        const commandText = cmdEl.textContent.trim();
        copyTextToClipboard(commandText)
          .then(() => {
            btn.textContent = 'Copied';
            setTimeout(() => {
              btn.textContent = originalLabel;
            }, 1400);
            showToast(`${ecosystem} prune command copied to clipboard.`);
          })
          .catch(() => {
            showToast('Clipboard blocked by browser. Copy the command manually.', 'warning');
          });
      });
    });

    storagePanel.querySelectorAll('.storage-prune-btn').forEach(btn => {
      btn.addEventListener('click', () => {
        const key = btn.getAttribute('data-prune-target');
        const target = key && cacheTargets[key];
        if (!target || target.pruned) return;

        target.pruned = true;
        renderStorageState();
        showToast(`Pruned ${target.path} (freed ${target.sizeGb.toFixed(1)} GB).`);

        if (window.apexTerminal) {
          window.apexTerminal.executeCommand(`apex-cache --prune ${key}`);
          window.apexTerminal.scrollToBottom();
        }
      });
    });

    if (pruneAllBtn) {
      pruneAllBtn.addEventListener('click', () => {
        let freedGb = 0;
        Object.values(cacheTargets).forEach(target => {
          if (!target.pruned) {
            freedGb += target.sizeGb;
            target.pruned = true;
          }
        });
        if (freedGb <= 0) return;

        renderStorageState();
        showToast(`Pruned all caches in /var/cache/apex-build (freed ${freedGb.toFixed(1)} GB).`);

        if (window.apexTerminal) {
          window.apexTerminal.executeCommand('apex-cache --clean');
          window.apexTerminal.scrollToBottom();
        }
      });
    }

    if (resetBtn) {
      resetBtn.addEventListener('click', () => {
        Object.values(cacheTargets).forEach(target => {
          target.pruned = false;
        });
        renderStorageState();
        showToast('Restored Storage Optimization preview metrics.');
      });
    }

    if (inspectBtn) {
      inspectBtn.addEventListener('click', () => {
        if (typeof window.runTermCommand === 'function') {
          window.runTermCommand('apex-cache');
        }
        const termSection = document.getElementById('terminal-section');
        if (termSection) {
          termSection.scrollIntoView({ behavior: 'smooth' });
        }
      });
    }

    renderStorageState();
  }
});

/**
 * Toast Notification & Validation Alert Dispatcher
 * @param {string} message - Primary notification message
 * @param {'success'|'error'|'warning'} [type='success'] - Toast severity variant
 * @param {{ title?: string, actionLabel?: string, onAction?: () => void, duration?: number }} [options={}]
 */
function showToast(message, type = 'success', options = {}) {
  let container = document.getElementById('toast-container');
  if (!container) {
    container = document.createElement('div');
    container.id = 'toast-container';
    container.className = 'toast-container';
    document.body.appendChild(container);
  }

  const isError = type === 'error';
  const isWarning = type === 'warning';
  const toast = document.createElement('div');
  toast.className = `toast toast-${type}`;
  toast.setAttribute('role', isError || isWarning ? 'alert' : 'status');
  toast.setAttribute('aria-live', isError ? 'assertive' : 'polite');

  const iconWrap = document.createElement('span');
  iconWrap.className = 'toast-icon';
  iconWrap.setAttribute('aria-hidden', 'true');
  iconWrap.innerText = isError ? '!' : isWarning ? '!' : '✓';

  const contentWrap = document.createElement('div');
  contentWrap.className = 'toast-content';

  if (options.title || isError || isWarning) {
    const titleEl = document.createElement('div');
    titleEl.className = 'toast-title';
    titleEl.innerText = options.title || (isError ? 'Pre-Flight Validation Alert' : 'Configuration Notice');
    contentWrap.appendChild(titleEl);
  }

  const msgEl = document.createElement('div');
  msgEl.className = 'toast-message';
  msgEl.innerText = message;
  contentWrap.appendChild(msgEl);

  toast.appendChild(iconWrap);
  toast.appendChild(contentWrap);

  if (options.actionLabel && typeof options.onAction === 'function') {
    const actionBtn = document.createElement('button');
    actionBtn.type = 'button';
    actionBtn.className = 'toast-action-btn';
    actionBtn.innerText = options.actionLabel;
    actionBtn.addEventListener('click', () => {
      options.onAction();
      toast.remove();
    });
    toast.appendChild(actionBtn);
  }

  const closeBtn = document.createElement('button');
  closeBtn.type = 'button';
  closeBtn.className = 'toast-close-btn';
  closeBtn.setAttribute('aria-label', 'Dismiss notification');
  closeBtn.innerText = '×';
  closeBtn.addEventListener('click', () => toast.remove());
  toast.appendChild(closeBtn);

  container.appendChild(toast);

  const duration = options.duration || (isError ? 5200 : 3200);
  setTimeout(() => {
    if (!toast.parentElement) return;
    toast.style.transition = 'opacity 0.25s ease, transform 0.25s ease';
    toast.style.opacity = '0';
    toast.style.transform = 'translateX(40px)';
    setTimeout(() => toast.remove(), 260);
  }, duration);
}

window.showToast = showToast;

/**
 * Global helper to select edition preset and jump to configurator
 */
window.selectAndConfigure = function(distro, flavor) {
  if (window.apexConfigurator) {
    window.apexConfigurator.selectPreset(distro, flavor);
    showToast(`Configured for ${distro.toUpperCase()} (${flavor})`);
  }
};
