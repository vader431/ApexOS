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
 * Toast Notification Dispatcher
 */
function showToast(message) {
  let container = document.getElementById('toast-container');
  if (!container) {
    container = document.createElement('div');
    container.id = 'toast-container';
    container.className = 'toast-container';
    document.body.appendChild(container);
  }

  const toast = document.createElement('div');
  toast.className = 'toast';
  toast.innerHTML = `
    <span style="color:var(--apex-cyan); font-weight:800;">✓</span>
    <span>${message}</span>
  `;

  container.appendChild(toast);

  setTimeout(() => {
    toast.style.transition = 'opacity 0.3s ease, transform 0.3s ease';
    toast.style.opacity = '0';
    toast.style.transform = 'translateX(50px)';
    setTimeout(() => toast.remove(), 300);
  }, 3200);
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
