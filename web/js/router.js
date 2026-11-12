// Minimal hash router: '#/employees/12' -> { view, params: { id: '12' } }

const routes = [];

export function route(pattern, handler, { roles = null, public: isPublic = false } = {}) {
  const keys = [];
  const regex = new RegExp(
    '^' + pattern.replace(/:([a-zA-Z]+)/g, (_, key) => { keys.push(key); return '([^/]+)'; }) + '$'
  );
  routes.push({ pattern, regex, keys, handler, roles, isPublic });
}

export function resolve(hash) {
  const [path, queryString = ''] = (hash.replace(/^#/, '') || '/').split('?');
  for (const r of routes) {
    const m = path.match(r.regex);
    if (m) {
      const params = Object.fromEntries(r.keys.map((k, i) => [k, decodeURIComponent(m[i + 1])]));
      return { ...r, params, query: new URLSearchParams(queryString), path };
    }
  }
  return null;
}

export function navigate(path) {
  if (window.location.hash === `#${path}`) {
    window.dispatchEvent(new HashChangeEvent('hashchange'));
  } else {
    window.location.hash = path;
  }
}

export function setQuery(params) {
  const [path] = window.location.hash.replace(/^#/, '').split('?');
  const qs = new URLSearchParams();
  Object.entries(params).forEach(([k, v]) => { if (v !== '' && v !== null && v !== undefined) qs.set(k, v); });
  const next = qs.toString() ? `${path}?${qs}` : path;
  window.location.hash = next;
}
