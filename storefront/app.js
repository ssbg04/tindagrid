// TindaGrid Landing Page & Public Web Storefront (Cloudflare Pages)

const API_BASE_URL =
  window.location.hostname === 'localhost' || window.location.hostname === '127.0.0.1'
    ? window.location.port === '3000'
      ? 'http://localhost:3000'
      : 'https://api.tindagrid.us.ci'
    : 'https://api.tindagrid.us.ci';

const PAGE_SIZE = 25;

let allProducts = [];
let currentCategory = 'all';
let currentPage = 0;
let mapInstance = null;
let storeMapBaseGroup = null;
let phMapBaseGroup = null;
let mapStyleMode = 'street'; // 'street' (lightweight OSM) | 'satellite' (Esri)

function isDarkThemeActive() {
  return document.documentElement.getAttribute('data-theme') === 'dark';
}

function buildBaseTileGroup(styleMode) {
  if (typeof L === 'undefined') return null;
  if (styleMode === 'satellite') {
    const imagery = L.tileLayer(
      'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}',
      {
        attribution: 'Tiles &copy; Esri',
        maxZoom: 19,
      },
    );
    const labels = L.tileLayer(
      'https://services.arcgisonline.com/ArcGIS/rest/services/Reference/World_Boundaries_and_Places/MapServer/tile/{z}/{y}/{x}',
      {
        maxZoom: 19,
        opacity: 0.9,
      },
    );
    return L.layerGroup([imagery, labels]);
  }

  return L.tileLayer('https://tile.openstreetmap.org/{z}/{x}/{y}.png', {
    attribution: '&copy; OpenStreetMap contributors',
    maxZoom: 19,
  });
}

function applyMapBaseLayers() {
  const isStreet = mapStyleMode === 'street';
  const phEl = document.getElementById('ph-map');
  const storeEl = document.getElementById('map');
  if (phEl) phEl.classList.toggle('map-street-mode', isStreet);
  if (storeEl) storeEl.classList.toggle('map-street-mode', isStreet);

  if (phMapInstance) {
    if (phMapBaseGroup) phMapInstance.removeLayer(phMapBaseGroup);
    phMapBaseGroup = buildBaseTileGroup(mapStyleMode);
    if (phMapBaseGroup) phMapBaseGroup.addTo(phMapInstance);
    if (phMapMarkersLayer) phMapMarkersLayer.bringToFront?.();
  }
  if (mapInstance) {
    if (storeMapBaseGroup) mapInstance.removeLayer(storeMapBaseGroup);
    storeMapBaseGroup = buildBaseTileGroup(mapStyleMode);
    if (storeMapBaseGroup) storeMapBaseGroup.addTo(mapInstance);
  }
  const label = mapStyleMode === 'satellite' ? 'Map' : 'Satellite';
  const phBtn = document.getElementById('btn-ph-map-style');
  if (phBtn) phBtn.textContent = label;
  const storeBtn = document.getElementById('btn-store-map-style');
  if (storeBtn) storeBtn.textContent = label;
}

function toggleMapStyle() {
  mapStyleMode = mapStyleMode === 'satellite' ? 'street' : 'satellite';
  applyMapBaseLayers();
}

function getStoreSlug() {
  const urlParams = new URLSearchParams(window.location.search);
  const querySlug = (urlParams.get('store') || '').trim();
  if (querySlug) return querySlug;

  const path = window.location.pathname.replace(/^\/+|\/+$/g, '');
  if (!path || path === 'index.html' || path === '200.html' || path === '404.html') {
    return null;
  }
  return decodeURIComponent(path.split('/')[0]);
}

function initTheme() {
  const toggleBtn = document.getElementById('theme-toggle');
  const moonIcon = document.getElementById('icon-moon');
  const sunIcon = document.getElementById('icon-sun');

  function applyTheme(mode) {
    const isDark = mode === 'dark';
    document.documentElement.setAttribute('data-theme', mode);
    moonIcon.classList.toggle('hidden', isDark);
    sunIcon.classList.toggle('hidden', !isDark);
    toggleBtn.setAttribute('aria-label', isDark ? 'Switch to light theme' : 'Switch to dark theme');
    applyMapBaseLayers();
  }

  const saved = localStorage.getItem('tindagrid_theme');
  applyTheme(saved === 'dark' ? 'dark' : 'light');

  toggleBtn.addEventListener('click', () => {
    const isDark = document.documentElement.getAttribute('data-theme') === 'dark';
    const next = isDark ? 'light' : 'dark';
    localStorage.setItem('tindagrid_theme', next);
    applyTheme(next);
  });
}

// ============================================================
// ROOT LANDING PAGE
// ============================================================

function initLandingPage() {
  document.getElementById('landing-view').classList.remove('hidden');
  document.getElementById('live-indicator').textContent = 'Offline-first POS';

  const lookupForm = document.getElementById('store-lookup-form');
  const slugInput = document.getElementById('store-slug-input');
  const errorEl = document.getElementById('lookup-error');

  slugInput.addEventListener('input', () => {
    errorEl.classList.add('hidden');
    errorEl.textContent = '';
    slugInput.removeAttribute('aria-invalid');
  });

  lookupForm.addEventListener('submit', (e) => {
    e.preventDefault();
    const raw = slugInput.value
      .trim()
      .toLowerCase()
      .replace(/[^a-z0-9-]+/g, '-')
      .replace(/^-+|-+$/g, '');

    if (!raw) {
      errorEl.textContent = 'Enter a store slug first (for example: aling-nena).';
      errorEl.classList.remove('hidden');
      slugInput.setAttribute('aria-invalid', 'true');
      slugInput.focus();
      return;
    }

    window.location.href = `/${encodeURIComponent(raw)}`;
  });

  const nearbyBtn = document.getElementById('btn-find-nearby');
  nearbyBtn.addEventListener('click', () => findNearbyStores(nearbyBtn));

  const exploreMapBtn = document.getElementById('btn-explore-map');
  if (exploreMapBtn) {
    exploreMapBtn.addEventListener('click', () => openPhilippinesMap());
  }

  const phMapGpsBtn = document.getElementById('btn-ph-map-gps');
  if (phMapGpsBtn) {
    phMapGpsBtn.addEventListener('click', () => findNearbyStores(nearbyBtn));
  }

  const phMapStyleBtn = document.getElementById('btn-ph-map-style');
  if (phMapStyleBtn) {
    phMapStyleBtn.addEventListener('click', toggleMapStyle);
  }
}

let phMapInstance = null;
let phMapMarkersLayer = null;
let phMapMoveTimer = null;

async function openPhilippinesMap(options = {}) {
  const section = document.getElementById('ph-map-section');
  const statusEl = document.getElementById('ph-map-status');
  if (!section) return;

  section.classList.remove('hidden');
  statusEl.textContent = 'Loading Philippines map...';

  try {
    await ensureLeafletLoaded();
  } catch (_) {
    statusEl.textContent = 'Unable to load map tiles right now.';
    return;
  }

  if (typeof L === 'undefined') return;

  if (!phMapInstance) {
    phMapInstance = L.map('ph-map', {
      minZoom: 5,
      maxZoom: 19,
    }).setView([12.8797, 121.7740], 6);

    applyMapBaseLayers();

    phMapMarkersLayer = L.layerGroup().addTo(phMapInstance);

    phMapInstance.on('moveend', () => {
      clearTimeout(phMapMoveTimer);
      phMapMoveTimer = setTimeout(() => refreshPhilippinesMapPins(), 350);
    });
  }

  if (options.flyTo && Number.isFinite(options.flyTo.lat) && Number.isFinite(options.flyTo.lng)) {
    phMapInstance.flyTo([options.flyTo.lat, options.flyTo.lng], 15, { duration: 0.7 });
  } else {
    setTimeout(() => {
      phMapInstance.invalidateSize();
      refreshPhilippinesMapPins();
    }, 60);
  }
}

async function refreshPhilippinesMapPins() {
  if (!phMapInstance || !phMapMarkersLayer) return;
  const statusEl = document.getElementById('ph-map-status');
  const bounds = phMapInstance.getBounds();
  const minLat = bounds.getSouth().toFixed(5);
  const maxLat = bounds.getNorth().toFixed(5);
  const minLng = bounds.getWest().toFixed(5);
  const maxLng = bounds.getEast().toFixed(5);

  try {
    const res = await fetch(
      `${API_BASE_URL}/storefront/map?minLat=${minLat}&maxLat=${maxLat}&minLng=${minLng}&maxLng=${maxLng}&limit=150`,
    );
    if (!res.ok) throw new Error(`HTTP ${res.status}`);
    const stores = await res.json();

    phMapMarkersLayer.clearLayers();
    if (!Array.isArray(stores) || stores.length === 0) {
      statusEl.textContent = '0 public stores pinned in this area — pan or zoom out to explore.';
      return;
    }

    statusEl.textContent = `${stores.length} public ${stores.length === 1 ? 'store' : 'stores'} in view — tap any pin to open.`;

    for (const s of stores) {
      if (!Number.isFinite(s.latitude) || !Number.isFinite(s.longitude)) continue;

      const popup = document.createElement('div');
      popup.style.minWidth = '160px';

      const title = document.createElement('strong');
      title.textContent = s.name || s.slug;
      title.style.display = 'block';
      title.style.marginBottom = '3px';
      popup.appendChild(title);

      if (s.address) {
        const addr = document.createElement('div');
        addr.textContent = s.address;
        addr.style.fontSize = '12px';
        addr.style.opacity = '0.75';
        addr.style.marginBottom = '8px';
        popup.appendChild(addr);
      }

      const link = document.createElement('a');
      link.href = `/${encodeURIComponent(s.slug)}`;
      link.textContent = 'Open Store →';
      link.style.display = 'inline-block';
      link.style.fontWeight = '700';
      link.style.fontSize = '12.5px';
      link.style.color = '#123C7C';
      link.style.textDecoration = 'none';
      popup.appendChild(link);

      L.marker([s.latitude, s.longitude]).bindPopup(popup).addTo(phMapMarkersLayer);
    }
  } catch (_) {
    statusEl.textContent = 'Could not load store pins right now.';
  }
}

async function findNearbyStores(btn) {
  const section = document.getElementById('nearby-section');
  const status = document.getElementById('nearby-status');
  const list = document.getElementById('nearby-list');
  const labelEl = document.getElementById('btn-nearby-label');

  if (!navigator.geolocation) {
    section.classList.remove('hidden');
    status.textContent = 'GPS not supported in this browser';
    return;
  }

  btn.disabled = true;
  labelEl.textContent = 'Locating nearby stores...';
  section.classList.remove('hidden');
  status.textContent = 'Searching within 5 km...';
  list.replaceChildren();

  navigator.geolocation.getCurrentPosition(
    async (pos) => {
      try {
        const { latitude, longitude } = pos.coords;
        openPhilippinesMap({ flyTo: { lat: latitude, lng: longitude } });
        const res = await fetch(
          `${API_BASE_URL}/storefront/nearby?lat=${encodeURIComponent(latitude)}&lng=${encodeURIComponent(longitude)}&radiusMeters=5000&limit=12`,
        );
        if (!res.ok) throw new Error(`HTTP ${res.status}`);
        const stores = await res.json();

        if (!Array.isArray(stores) || stores.length === 0) {
          status.textContent = '0 stores within 5 km';
          const empty = document.createElement('p');
          empty.className = 'empty-row';
          empty.textContent = 'No public TindaGrid stores found near your location yet.';
          list.appendChild(empty);
        } else {
          status.textContent = `${stores.length} ${stores.length === 1 ? 'store' : 'stores'} nearby`;
          for (const s of stores) {
            const row = document.createElement('a');
            row.className = 'directory-row';
            row.href = `/${encodeURIComponent(s.slug)}`;

            const info = document.createElement('div');
            const name = document.createElement('span');
            name.className = 'directory-name';
            name.textContent = s.name || s.slug;

            const addr = document.createElement('span');
            addr.className = 'directory-addr';
            addr.textContent = s.address || 'Neighborhood Sari-Sari Store';

            info.appendChild(name);
            info.appendChild(addr);

            const dist = document.createElement('span');
            dist.className = 'directory-dist';
            dist.textContent =
              s.distanceMeters >= 1000
                ? `${(s.distanceMeters / 1000).toFixed(1)} km`
                : `${Math.round(s.distanceMeters)} m`;

            row.appendChild(info);
            row.appendChild(dist);
            list.appendChild(row);
          }
        }
      } catch (_err) {
        status.textContent = 'Could not load nearby stores';
      } finally {
        btn.disabled = false;
        labelEl.textContent = 'Find nearby stores using GPS';
      }
    },
    (err) => {
      status.textContent = err.message || 'Location permission denied';
      btn.disabled = false;
      labelEl.textContent = 'Find nearby stores using GPS';
    },
    { enableHighAccuracy: true, timeout: 12000 },
  );
}

// ============================================================
// PUBLIC STOREFRONT VIEW (/:slug)
// ============================================================

async function loadStorefront(slug) {
  document.getElementById('nav-home-link').classList.remove('hidden');
  document.getElementById('live-indicator').textContent = 'Live catalog';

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
  document.getElementById('nav-home-link').classList.remove('hidden');
  document.getElementById('live-indicator').textContent = 'Unavailable';
  document.getElementById('not-found-title').textContent = `Store "${slug}" is unavailable`;
  if (customMsg) {
    document.getElementById('not-found-desc').textContent = customMsg;
  }
}

function renderStoreHero(store) {
  const safeName = store.name || 'Neighborhood Store';
  document.title = `${safeName} — TindaGrid Storefront`;
  document.getElementById('store-name').textContent = safeName;
  document.getElementById('store-monogram-letter').textContent = safeName.trim().charAt(0).toUpperCase() || 'T';
  document.getElementById('store-address').textContent = store.address || 'Neighborhood Sari-Sari Store';

  if (store.receiptFooter) {
    const noteEl = document.getElementById('store-footer-note');
    noteEl.textContent = `"${store.receiptFooter}"`;
    noteEl.classList.remove('hidden');
  }

  if (store.photoUrl) {
    const img = document.getElementById('store-photo');
    const fallback = document.getElementById('store-photo-fallback');
    const showPhoto = () => {
      img.classList.remove('hidden');
      fallback.classList.add('hidden');
    };
    img.loading = 'eager';
    img.decoding = 'async';
    img.alt = `${safeName} storefront`;
    img.onload = showPhoto;
    img.onerror = () => {
      img.classList.add('hidden');
      fallback.classList.remove('hidden');
    };
    img.src = store.photoUrl;
    if (img.complete && img.naturalWidth > 0) {
      showPhoto();
    }
  }

  const rawPhone = (store.contactPhone || store.phone || '').replace(/[^0-9+]/g, '');
  if (rawPhone) {
    const ctaBox = document.getElementById('cta-actions');
    ctaBox.classList.remove('hidden');
    document.getElementById('btn-call').href = `tel:${rawPhone}`;
    document.getElementById('btn-sms').href =
      `sms:${rawPhone}?body=${encodeURIComponent(`Hi ${safeName}, available pa po ba ito?`)}`;
  }
}

let leafletLoadPromise = null;

function ensureLeafletLoaded() {
  if (typeof L !== 'undefined') return Promise.resolve();
  if (leafletLoadPromise) return leafletLoadPromise;

  leafletLoadPromise = new Promise((resolve, reject) => {
    const css = document.createElement('link');
    css.rel = 'stylesheet';
    css.href = 'https://unpkg.com/leaflet@1.9.4/dist/leaflet.css';
    css.integrity = 'sha256-p4NxAoJBhIIN+hmNHrzRCf9tD/miZyoHS5obTRR9BMY=';
    css.crossOrigin = '';
    document.head.appendChild(css);

    const script = document.createElement('script');
    script.src = 'https://unpkg.com/leaflet@1.9.4/dist/leaflet.js';
    script.integrity = 'sha256-20nQCchB9co0qIjJZRGuk2/Z9VM+kNiyxNV1lvTlZBo=';
    script.crossOrigin = '';
    script.async = true;
    script.onload = () => resolve();
    script.onerror = (err) => {
      leafletLoadPromise = null;
      reject(err);
    };
    document.body.appendChild(script);
  });

  return leafletLoadPromise;
}

async function renderMap(lat, lng, storeName, address) {
  const section = document.getElementById('map-section');
  section.classList.remove('hidden');

  document.getElementById('map-address-label').textContent = address || 'Neighborhood store pin';
  document.getElementById('btn-directions').href =
    `https://www.google.com/maps/search/?api=1&query=${encodeURIComponent(`${lat},${lng}`)}`;

  try {
    await ensureLeafletLoaded();
  } catch (_) {
    return;
  }

  if (typeof L === 'undefined') return;
  if (!mapInstance) {
    mapInstance = L.map('map').setView([lat, lng], 16);
    applyMapBaseLayers();
    const storeStyleBtn = document.getElementById('btn-store-map-style');
    if (storeStyleBtn && !storeStyleBtn.dataset.bound) {
      storeStyleBtn.dataset.bound = '1';
      storeStyleBtn.addEventListener('click', toggleMapStyle);
    }
  } else {
    mapInstance.setView([lat, lng], 16);
  }

  const popupNode = document.createElement('strong');
  popupNode.textContent = storeName || 'Store';
  L.marker([lat, lng]).addTo(mapInstance).bindPopup(popupNode).openPopup();
}

function buildCategoryChips(products) {
  const container = document.getElementById('category-chips');
  container.replaceChildren();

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
    const isActive = c.key === currentCategory;
    btn.className = `chip${isActive ? ' active' : ''}`;
    btn.setAttribute('aria-pressed', isActive ? 'true' : 'false');
    btn.textContent = c.label;
    btn.addEventListener('click', () => {
      currentCategory = c.key;
      currentPage = 0;
      container.querySelectorAll('.chip').forEach((el) => {
        el.classList.remove('active');
        el.setAttribute('aria-pressed', 'false');
      });
      btn.classList.add('active');
      btn.setAttribute('aria-pressed', 'true');
      renderProducts();
    });
    container.appendChild(btn);
  }
}

function renderProducts() {
  const query = (document.getElementById('search-input').value || '').toLowerCase().trim();
  const list = document.getElementById('product-list');
  const paginationBar = document.getElementById('pagination-bar');
  list.replaceChildren();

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
    const empty = document.createElement('li');
    empty.className = 'empty-row';
    empty.textContent =
      allProducts.length === 0
        ? 'No products published in this catalog yet.'
        : 'No matching products for that filter.';
    list.appendChild(empty);
    return;
  }

  const totalPages = Math.max(1, Math.ceil(filtered.length / PAGE_SIZE));
  if (currentPage >= totalPages) currentPage = totalPages - 1;
  const start = currentPage * PAGE_SIZE;
  const pageItems = filtered.slice(start, start + PAGE_SIZE);

  for (const p of pageItems) {
    const row = document.createElement('li');
    row.className = 'product-row';

    const main = document.createElement('div');
    main.className = 'product-main';

    const nameLine = document.createElement('div');
    nameLine.className = 'product-name-line';

    const title = document.createElement('span');
    title.className = 'product-title';
    title.textContent = p.name || 'Unnamed item';
    nameLine.appendChild(title);

    if (p.isTingi) {
      const tag = document.createElement('span');
      tag.className = 'tingi-tag';
      tag.textContent = 'Tingi';
      nameLine.appendChild(tag);
    }

    const cat = document.createElement('div');
    cat.className = 'product-cat';
    cat.textContent = p.category || 'General';

    main.appendChild(nameLine);
    main.appendChild(cat);

    const priceCol = document.createElement('div');
    priceCol.className = 'product-price-col';

    const price = document.createElement('div');
    price.className = 'product-price';
    price.textContent = `₱${Number(p.sellingPrice || 0).toFixed(2)}`;

    const unit = document.createElement('div');
    unit.className = 'product-unit';
    unit.textContent = `per ${p.unit || 'piece'}`;

    priceCol.appendChild(price);
    priceCol.appendChild(unit);

    row.appendChild(main);
    row.appendChild(priceCol);
    list.appendChild(row);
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

window.addEventListener('DOMContentLoaded', () => {
  initTheme();
  const slug = getStoreSlug();
  if (!slug) {
    initLandingPage();
  } else {
    loadStorefront(slug);
  }
});
