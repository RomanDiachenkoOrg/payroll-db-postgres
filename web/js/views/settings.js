import { api } from '../api.js';
import { currentUser } from '../session.js';
import { esc, fmtMoney, fmtPercent, fmtDateTime, toast, showError, confirmDialog } from '../ui.js';

export async function renderSettings(app) {
  const [brackets, rates, users] = await Promise.all([
    api.list('/tax_brackets', { order: 'lower_bound' }),
    api.list('/rate_settings', { order: 'code' }),
    api.list('/users', { order: 'email' }),
  ]);
  const me = currentUser();

  app.innerHTML = `
    <h1>Settings</h1>

    <div class="panel">
      <h2>Income tax brackets (monthly)</h2>
      <form id="brackets-form">
        <table id="brackets-table">
          <thead><tr><th class="num">From</th><th class="num">To</th><th class="num">Rate (0-1)</th><th>Updated</th></tr></thead>
          <tbody>
            ${brackets.map((b) => `
              <tr data-id="${b.id}">
                <td class="num">${fmtMoney(b.lower_bound)}</td>
                <td class="num">${b.upper_bound === null ? 'and above' : fmtMoney(b.upper_bound)}</td>
                <td class="num"><label class="visually-hidden" for="rate-${b.id}">Rate for bracket from ${fmtMoney(b.lower_bound)}</label>
                  <input id="rate-${b.id}" name="rate-${b.id}" type="number" min="0" max="1" step="0.0001" value="${b.rate}" style="width:7rem"></td>
                <td>${fmtDateTime(b.updated_at)}</td>
              </tr>`).join('')}
          </tbody>
        </table>
        <div class="form-actions"><button type="submit" id="save-brackets">Save tax rates</button></div>
      </form>
    </div>

    <div class="panel">
      <h2>Contribution rates</h2>
      <form id="rates-form">
        <table id="rates-table">
          <thead><tr><th>Code</th><th>Description</th><th class="num">Rate</th><th class="num">Current</th></tr></thead>
          <tbody>
            ${rates.map((r) => `
              <tr>
                <td>${esc(r.code)}</td><td>${esc(r.description)}</td>
                <td class="num"><label class="visually-hidden" for="rs-${r.code}">${esc(r.code)} rate</label>
                  <input id="rs-${r.code}" name="${r.code}" type="number" min="0" max="1" step="0.0001" value="${r.rate}" style="width:7rem"></td>
                <td class="num">${fmtPercent(r.rate)}</td>
              </tr>`).join('')}
          </tbody>
        </table>
        <div class="form-actions"><button type="submit" id="save-rates">Save contribution rates</button></div>
      </form>
    </div>

    <div class="panel">
      <h2>Users</h2>
      <table id="users-table">
        <thead><tr><th>Email</th><th>Employee</th><th>Role</th><th>Active</th><th>Last login</th><th></th></tr></thead>
        <tbody>
          ${users.map((u) => `
            <tr data-id="${u.id}">
              <td>${esc(u.email)}</td>
              <td>${u.employee_id ? `<a href="#/employees/${u.employee_id}">${esc(u.employee_name)}</a>` : '&mdash;'}</td>
              <td>
                <label class="visually-hidden" for="role-${u.id}">Role for ${esc(u.email)}</label>
                <select id="role-${u.id}" data-role="${u.id}" ${u.employee_id ? '' : 'disabled'}>
                  ${['admin', 'manager', 'employee'].map((r) => `<option ${r === u.role ? 'selected' : ''}>${r}</option>`).join('')}
                </select>
              </td>
              <td><input type="checkbox" aria-label="Active" data-active="${u.id}" ${u.is_active ? 'checked' : ''} ${u.id === me.id ? 'disabled' : ''}></td>
              <td>${fmtDateTime(u.last_login_at)}</td>
              <td><button type="button" class="small secondary" data-save-user="${u.id}">Save</button></td>
            </tr>`).join('')}
        </tbody>
      </table>
    </div>`;

  const reload = () => window.dispatchEvent(new HashChangeEvent('hashchange'));

  app.querySelector('#brackets-form').addEventListener('submit', async (e) => {
    e.preventDefault();
    if (!(await confirmDialog('Changing tax rates affects every pay run calculated from now on. Continue?', { okLabel: 'Save' }))) return;
    try {
      for (const b of brackets) {
        const value = Number(e.target.elements[`rate-${b.id}`].value);
        if (value !== Number(b.rate)) await api.update('/tax_brackets', { id: `eq.${b.id}` }, { rate: value });
      }
      toast('Tax rates saved');
      reload();
    } catch (err) { showError(app, err); }
  });

  app.querySelector('#rates-form').addEventListener('submit', async (e) => {
    e.preventDefault();
    try {
      for (const r of rates) {
        const value = Number(e.target.elements[r.code].value);
        if (value !== Number(r.rate)) await api.update('/rate_settings', { code: `eq.${r.code}` }, { rate: value });
      }
      toast('Contribution rates saved');
      reload();
    } catch (err) { showError(app, err); }
  });

  app.querySelectorAll('[data-save-user]').forEach((b) => b.addEventListener('click', async () => {
    const id = Number(b.dataset.saveUser);
    try {
      await api.rpc('update_user', {
        id,
        role: app.querySelector(`[data-role="${id}"]`).value,
        is_active: app.querySelector(`[data-active="${id}"]`).checked,
      });
      toast('User updated');
      reload();
    } catch (err) { showError(app, err); }
  }));
}
