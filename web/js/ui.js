// Small DOM / formatting helpers shared by the views.

export function esc(value) {
  if (value === null || value === undefined) return '';
  return String(value)
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}

const money = new Intl.NumberFormat('en-US', { style: 'currency', currency: 'USD' });
export const fmtMoney = (v) => (v === null || v === undefined || v === '' ? '' : money.format(Number(v)));
export const fmtNumber = (v, digits = 2) =>
  v === null || v === undefined ? '' : Number(v).toLocaleString('en-US', { minimumFractionDigits: digits, maximumFractionDigits: digits });
export const fmtPercent = (v) => `${(Number(v) * 100).toFixed(2)}%`;

export function fmtDate(v) {
  if (!v) return '';
  const d = new Date(v.length === 10 ? `${v}T00:00:00` : v);
  return d.toLocaleDateString('en-US', { year: 'numeric', month: 'short', day: 'numeric' });
}

export function fmtDateTime(v) {
  if (!v) return '';
  return new Date(v).toLocaleString('en-US', { dateStyle: 'medium', timeStyle: 'short' });
}

export const badge = (status) => `<span class="badge ${esc(status)}">${esc(status)}</span>`;

export function isoDate(d) {
  const y = d.getFullYear();
  const m = String(d.getMonth() + 1).padStart(2, '0');
  const day = String(d.getDate()).padStart(2, '0');
  return `${y}-${m}-${day}`;
}

export function mondayOf(date) {
  const d = new Date(date);
  const diff = (d.getDay() + 6) % 7;
  d.setDate(d.getDate() - diff);
  return d;
}

export function addDays(iso, n) {
  const d = new Date(`${iso}T00:00:00`);
  d.setDate(d.getDate() + n);
  return isoDate(d);
}

let toastTimer;
export function toast(message, type = 'info') {
  const el = document.getElementById('toast');
  el.textContent = message;
  el.className = `toast ${type}`;
  el.hidden = false;
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => { el.hidden = true; }, 4000);
}

export function confirmDialog(message, { okLabel = 'Confirm', title = 'Please confirm' } = {}) {
  const dialog = document.getElementById('confirm-dialog');
  dialog.querySelector('#confirm-title').textContent = title;
  dialog.querySelector('#confirm-message').textContent = message;
  dialog.querySelector('#confirm-ok').textContent = okLabel;
  dialog.returnValue = '';
  dialog.showModal();
  return new Promise((resolve) => {
    dialog.addEventListener('close', () => resolve(dialog.returnValue === 'ok'), { once: true });
  });
}

export function promptDialog(message, { label = 'Reason', okLabel = 'OK' } = {}) {
  const dialog = document.createElement('dialog');
  dialog.innerHTML = `
    <form method="dialog">
      <h2>${esc(message)}</h2>
      <div class="field">
        <label for="prompt-input">${esc(label)}</label>
        <textarea id="prompt-input" name="value" rows="3" required></textarea>
      </div>
      <div class="form-actions">
        <button type="submit" value="cancel" class="secondary" formnovalidate>Cancel</button>
        <button type="submit" value="ok">${esc(okLabel)}</button>
      </div>
    </form>`;
  document.body.appendChild(dialog);
  dialog.showModal();
  return new Promise((resolve) => {
    dialog.addEventListener('close', () => {
      const value = dialog.querySelector('textarea').value.trim();
      dialog.remove();
      resolve(dialog.returnValue === 'ok' && value ? value : null);
    }, { once: true });
  });
}

export function showError(container, err) {
  const box = document.createElement('div');
  box.className = 'alert error';
  box.setAttribute('role', 'alert');
  box.textContent = err.message || String(err);
  container.prepend(box);
  return box;
}

export function setFieldError(form, name, message) {
  const input = form.elements[name];
  const holder = form.querySelector(`[data-error-for="${name}"]`);
  if (input) input.setAttribute('aria-invalid', message ? 'true' : 'false');
  if (holder) holder.textContent = message || '';
}

export function clearFieldErrors(form) {
  form.querySelectorAll('[data-error-for]').forEach((el) => { el.textContent = ''; });
  form.querySelectorAll('[aria-invalid]').forEach((el) => el.removeAttribute('aria-invalid'));
}

export function pagination({ page, pageSize, total, onChange }) {
  const pages = Math.max(1, Math.ceil(total / pageSize));
  const nav = document.createElement('nav');
  nav.className = 'pagination';
  nav.setAttribute('aria-label', 'Pagination');
  nav.innerHTML = `
    <span class="muted">${total} record(s)</span>
    <button type="button" class="secondary small" data-page="prev" ${page <= 1 ? 'disabled' : ''}>Previous</button>
    <span>Page ${page} of ${pages}</span>
    <button type="button" class="secondary small" data-page="next" ${page >= pages ? 'disabled' : ''}>Next</button>`;
  nav.addEventListener('click', (e) => {
    const dir = e.target.dataset.page;
    if (dir === 'prev' && page > 1) onChange(page - 1);
    if (dir === 'next' && page < pages) onChange(page + 1);
  });
  return nav;
}
