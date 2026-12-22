// TindaGrid Landing Page & Public Web Storefront (Cloudflare Pages)

const API_BASE_URL =
  window.location.hostname === 'localhost' || window.location.hostname === '127.0.0.1'
    ? window.location.port === '3000'
      ? 'http://localhost:3000'
      : 'https://api.tindagrid.us.ci'
    : 'https://api.tindagrid.us.ci';

const PAGE_SIZE = 20;

let allProducts = [];
let currentCategory = 'all';
let currentPage = 0;
let mapInstance = null;

// Return store slug if visiting /:slug or /?store=:slug, or null on root landing page
function getStoreSlug() {
  const urlParams = new URLSearchParams(window.location.search);
  const querySlug = (urlParams.get('store') || '').trim();
  if (querySlug) return querySlug;

  const path = window.location.pathname.replace(/^\/+|\/+$/g, '');
  if (!path || path === 'index.html' || path === '200.html') return null;
  return decodeURIComponent(path.split('/')[0]);
}

function escapeHtml(text) {
  const div = document.createElement('div');
  div.textContent = text == null ? '' : String(text);
  return div.innerHTML;
}

// Theme toggle (Light default)
function initTheme() {
  const toggleBtn = document.getElementById('theme-toggle');
  const saved = localStorage.getItem('tindagrid_theme');
  if (saved === 'dark') {
    document.documentElement.setAttribute('data-theme', 'dark');
    toggleBtn.textContent = '☀️';
  } else {
    document.documentElement.setAttribute('data-theme', 'light');
    toggleBtn.textContent = '🌙';
  }

  toggleBtn.addEventListener('click', () => {
    const isDark = document.documentElement.getAttribute('data-theme') === 'dark';
    const next = isDark ? 'light' : 'dark';
    document.documentElement.setAttribute('data-theme', next);
    localStorage.setItem('tindagrid_theme', next);
    toggleBtn.textContent = next === 'dark' ? '☀️' : '🌙';
  });
}

// ============================================================
// ROOT LANDING PAGE
// ============================================================

function initLandingPage() {
  document.getElementById('landing-view').classList.remove('hidden');
  document.getElementById('live-indicator').textContent = 'OFFLINE-FIRST POS';

  const lookupForm = document.getElementById('store-lookup-form');
  const slugInput = document.getElementById('store-slug-input');
  lookupForm.addEventListener('submit', (e) => {
    e.preventDefault();
    const raw = slugInput.value
      .trim()
      .toLowerCase()
      .replace(/[^a-z0-9-]+/g, '-')
      .replace(/^-+|-+$/g, '');
    if (!raw) return;
    window.location.href = `/${encodeURIComponent(raw)}`;
  });

  const nearbyBtn = document.getElementById('btn-find-nearby');
  nearbyBtn.addEventListener('click', () => findNearbyStores(nearbyBtn));
}

async function findNearbyStores(btn) {
  const section = document.getElementById('nearby-section');
  const status = document.getElementById('nearby-status');
  const grid = document.getElementById('nearby-grid');

  if (!navigator.geolocation) {
    section.classList.remove('hidden');
    status.textContent = 'GPS not supported in this browser.';
    return;
  }

  btn.disabled = true;
  btn.textContent = 'Locating...';
  section.classList.remove('hidden');
  status.textContent = 'Searching within 5 km...';
  grid.innerHTML = '';

  navigator.geolocation.getCurrentPosition(
    async (pos) => {
      try {
        const { latitude, longitude } = pos.coords;
        const res = await fetch(
          `${API_BASE_URL}/storefront/nearby?lat=${encodeURIComponent(latitude)}&lng=${encodeURIComponent(longitude)}&radiusMeters=5000&limit=12`,
        );
        if (!res.ok) throw new Error(`HTTP ${res.status}`);
        const stores = await res.json();

        if (!Array.isArray(stores) || stores.length === 0) {
          status.textContent = '0 stores found within 5 km';
          grid.innerHTML =
            '<p style="color: var(--text-muted); font-size: 0.9rem;">No public TindaGrid stores found near your location yet.</p>';
        } else {
          status.textContent = `${stores.length} store${stores.length === 1 ? '' : 's'} nearby`;
          for (const s of stores) {
            const card = document.createElement('a');
            card.className = 'nearby-card';
            card.href = `/${encodeURIComponent(s.slug)}`;
            const distText =
              s.distanceMeters >= 1000
                ? `${(s.distanceMeters / 1000).toFixed(1)} km away`
                : `${Math.round(s.distanceMeters)} m away`;
            card.innerHTML = `
              <span class="nearby-dist">${escapeHtml(distText)}</span>
              <h3>${escapeHtml(s.name)}</h3>
              <p>${escapeHtml(s.address || 'Neighborhood Sari-Sari Store')}</p>
            `;
            grid.appendChild(card);
          }
        }
      } catch (_err) {
        status.textContent = 'Could not load nearby stores.';
      } finally {
        btn.disabled = false;
        btn.textContent = 'Find Nearby Stores (GPS)';
      }
    },
    (err) => {
      status.textContent = err.message || 'Location permission denied.';
      btn.disabled = false;
      btn.textContent = 'Find Nearby Stores (GPS)';
    },
    { enableHighAccuracy: true, timeout: 12000 },
  );
}

// ============================================================
// PUBLIC STOREFRONT VIEW (/:slug)
// ============================================================

async function loadStorefront(slug) {
  document.getElementById('nav-home-link').classList.remove('hidden');
  document.getElementById('live-indicator').textContent = '● LIVE STORE';

  try {
    const storeRes = await fetch(`${API_BASE_URL}/storefront/${encodeURIComponent(slug)}`);
    if (!storeRes.ok) {
      showNotFound(slug);
      return;
    }

    const store = await storeRes.json();
    let products = [];

    try {
      const prodRes = await fetch(
        `${API_BASE_URL}/storefront/${encodeURIComponent(slug)}/products`,
      );
      if (prodRes.ok) {
        const data = await prodRes.json();
        if (Array.isArray(data.products)) {
          products = data.products;
        }
      }
    } catch (_e) {
      products = [];
    }

    document.getElementById('storefront-view').classList.remove('hidden');
    renderStoreHero(store);
    if (store.latitude != null && store.longitude != null) {
      renderMap(store.latitude, store.longitude, store.name, store.address);
    }

    allProducts = products;
    buildCategoryChips(products);
    renderProducts();
  } catch (_err) {
    showNotFound(slug, 'Unable to reach TindaGrid servers right now. Please try again.');
  }
}

function showNotFound(slug, customMsg) {
  document.getElementById('not-found-view').classList.remove('hidden');
  document.getElementById('live-indicator').textContent = 'OFFLINE / PRIVATE';
  document.getElementById('not-found-title').textContent = `Store "${slug}" is unavailable`;
  if (customMsg) {
    document.getElementById('not-found-desc').textContent = customMsg;
  }
}

function renderStoreHero(store) {
  document.title = `${store.name} — TindaGrid Storefront`;
  document.getElementById('store-name').textContent = store.name;
  document.getElementById('store-address').textContent = store.address
    ? `📍 ${store.address}`
    : 'Neighborhood Sari-Sari Store';

  if (store.receiptFooter) {
    const noteEl = document.getElementById('store-footer-note');
    noteEl.textContent = `"${store.receiptFooter}"`;
    noteEl.classList.remove('hidden');
  }

  if (store.photoUrl) {
    const img = document.getElementById('store-photo');
    const fallback = document.getElementById('store-photo-fallback');
    img.src = store.photoUrl;
    img.alt = store.name;
    img.onload = () => {
      img.classList.remove('hidden');
      fallback.classList.add('hidden');
    };
    img.onerror = () => {
      img.classList.add('hidden');
      fallback.classList.remove('hidden');
    };
  }

  const rawPhone = (store.contactPhone || store.phone || '').replace(/[^0-9+]/g, '');
  if (rawPhone) {
    const ctaBox = document.getElementById('cta-actions');
    ctaBox.classList.remove('hidden');
    document.getElementById('btn-call').href = `tel:${rawPhone}`;
    document.getElementById('btn-sms').href =
      `sms:${rawPhone}?body=${encodeURIComponent(`Hi ${store.name}, available pa po ba ito?`)}`;
  }
}

function renderMap(lat, lng, storeName, address) {
  const section = document.getElementById('map-section');
  section.classList.remove('hidden');

  if (address) {
    document.getElementById('map-address-label').textContent = address;
  }

  const dirBtn = document.getElementById('btn-directions');
  dirBtn.href = `https://www.google.com/maps/search/?api=1&query=${encodeURIComponent(`${lat},${lng}`)}`;

  if (typeof L === 'undefined') return;
  if (!mapInstance) {
    mapInstance = L.map('map').setView([lat, lng], 16);
    L.tileLayer('https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png', {
      attribution: '&copy; OpenStreetMap contributors',
      maxZoom: 19,
    }).addTo(mapInstance);
  } else {
    mapInstance.setView([lat, lng], 16);
  }

  L.marker([lat, lng])
    .addTo(mapInstance)
    .bindPopup(`<b>${escapeHtml(storeName)}</b>`)
    .openPopup();
}

function buildCategoryChips(products) {
  const container = document.getElementById('category-chips');
  container.innerHTML = '';

  const categories = new Set();
  let hasTingi = false;
  for (const p of products) {
    if (p.isTingi) hasTingi = true;
    if (p.category && p.category.trim()) {
      categories.add(p.category.trim());
    }
  }

  const chips = [{ key: 'all', label: 'All' }];
  if (hasTingi) chips.push({ key: 'tingi', label: 'Tingi / Sachet' });
  for (const cat of Array.from(categories).sort()) {
    chips.push({ key: cat.toLowerCase(), label: cat });
  }

  for (const c of chips) {
    const btn = document.createElement('button');
    btn.type = 'button';
    btn.className = `chip${c.key === currentCategory ? ' active' : ''}`;
    btn.textContent = c.label;
    btn.addEventListener('click', () => {
      currentCategory = c.key;
      currentPage = 0;
      container.querySelectorAll('.chip').forEach((el) => el.classList.remove('active'));
      btn.classList.add('active');
      renderProducts();
    });
    container.appendChild(btn);
  }
}

function renderProducts() {
  const query = (document.getElementById('search-input').value || '').toLowerCase().trim();
  const grid = document.getElementById('product-grid');
  const paginationBar = document.getElementById('pagination-bar');
  grid.innerHTML = '';

  const filtered = allProducts.filter((p) => {
    const matchesQuery =
      !query ||
      (p.name || '').toLowerCase().includes(query) ||
      (p.category || '').toLowerCase().includes(query);
    if (!matchesQuery) return false;

    if (currentCategory === 'all') return true;
    if (currentCategory === 'tingi') return Boolean(p.isTingi);
    return (p.category || '').toLowerCase() === currentCategory;
  });

  document.getElementById('item-counter').textContent =
    `${filtered.length} ${filtered.length === 1 ? 'item' : 'items'}`;

  if (filtered.length === 0) {
    paginationBar.classList.add('hidden');
    grid.innerHTML = `
      <div style="grid-column: 1 / -1; text-align: center; padding: 36px; color: var(--text-muted); background: var(--bg-card); border: 1px solid var(--border); border-radius: 12px;">
        <p style="font-size: 1.8rem; margin-bottom: 6px;">🛒</p>
        <p style="font-weight: 700;">${allProducts.length === 0 ? 'No products published yet.' : 'No matching products.'}</p>
      </div>
    `;
    return;
  }

  const totalPages = Math.max(1, Math.ceil(filtered.length / PAGE_SIZE));
  if (currentPage >= totalPages) currentPage = totalPages - 1;
  const start = currentPage * PAGE_SIZE;
  const pageItems = filtered.slice(start, start + PAGE_SIZE);

  for (const p of pageItems) {
    const card = document.createElement('div');
    card.className = 'product-card';

    const tingiBadge = p.isTingi ? '<span class="product-badge">Tingi</span>' : '';
    const imgContent = p.imageUrl
      ? `<img src="${escapeHtml(p.imageUrl)}" alt="${escapeHtml(p.name)}" loading="lazy" />`
      : '🛍️';

    card.innerHTML = `
      ${tingiBadge}
      <div class="product-img-box">${imgContent}</div>
      <div class="product-title">${escapeHtml(p.name)}</div>
      <div class="product-cat">${escapeHtml(p.category || 'General')}</div>
      <div class="product-footer">
        <div class="product-price">₱${Number(p.sellingPrice || 0).toFixed(2)}</div>
        <div class="product-unit">per ${escapeHtml(p.unit || 'piece')}</div>
      </div>
    `;
    grid.appendChild(card);
  }

  if (totalPages > 1) {
    paginationBar.classList.remove('hidden');
    document.getElementById('page-indicator').textContent =
      `Page ${currentPage + 1} of ${totalPages}`;
    document.getElementById('btn-prev-page').disabled = currentPage <= 0;
    document.getElementById('btn-next-page').disabled = currentPage >= totalPages - 1;
  } else {
    paginationBar.classList.add('hidden');
  }
}

// Search & Pagination Listeners
document.getElementById('search-input').addEventListener('input', () => {
  currentPage = 0;
  renderProducts();
});

document.getElementById('btn-prev-page').addEventListener('click', () => {
  if (currentPage > 0) {
    currentPage--;
    renderProducts();
    window.scrollTo({ top: 0, behavior: 'smooth' });
  }
});

document.getElementById('btn-next-page').addEventListener('click', () => {
  currentPage++;
  renderProducts();
  window.scrollTo({ top: 0, behavior: 'smooth' });
});

// Bootstrap
window.addEventListener('DOMContentLoaded', () => {
  initTheme();
  const slug = getStoreSlug();
  if (!slug) {
    initLandingPage();
  } else {
    loadStorefront(slug);
  }
});
