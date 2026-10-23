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

  // 6. Generic Copy Buttons in Quickstart
  document.querySelectorAll('.qs-copy-btn').forEach(btn => {
    btn.addEventListener('click', () => {
      const codeBlock = btn.parentElement.querySelector('code');
      if (codeBlock) {
        navigator.clipboard.writeText(codeBlock.innerText.trim()).then(() => {
          showToast('Snippet copied to clipboard!');
        });
      }
    });
  });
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
