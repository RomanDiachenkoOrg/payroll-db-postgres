import { api } from '../api.js';
import { setQuery } from '../router.js';
import { esc, fmtDateTime, pagination } from '../ui.js';

const PAGE_SIZE = 25;
const TABLES = ['hr.department', 'hr.employee', 'hr.salary_history', 'payroll.timesheet', 'payroll.pay_run',
  'payroll.tax_bracket', 'payroll.rate_setting', 'payroll.employee_deduction', 'auth.app_user'];

function diff(row) {
  if (row.action === 'UPDATE' && row.changed_fields) {
    return row.changed_fields
      .map((f) => `${esc(f)}: ${esc(JSON.stringify(row.old_data?.[f]))} → ${esc(JSON.stringify(row.new_data?.[f]))}`)
      .join('<br>');
  }
  const data = row.new_data || row.old_data || {};
  const name = data.email || data.name || (data.first_name ? `${data.first_name} ${data.last_name}` : '');
  return esc(name);
}

export async function renderAudit(app, _params, query) {
  const table = query.get('table') || '';
  const actor = query.get('actor') || '';
  const action = query.get('action') || '';
  const from = query.get('from') || '';
  const page = Math.max(1, Number(query.get('page')) || 1);

  const qs = new URLSearchParams({ order: 'occurred_at.desc,id.desc', limit: PAGE_SIZE, offset: (page - 1) * PAGE_SIZE });
  if (table) qs.set('table_name', `eq.${table}`);
  if (actor) qs.set('actor', `ilike.*${actor}*`);
  if (action) qs.set('action', `eq.${action}`);
  if (from) qs.set('occurred_at', `gte.${from}`);

  const { data: rows, total } = await api.list('/audit_log', qs, { count: true });

  app.innerHTML = `
    <h1>Audit log</h1>
    <form class="toolbar" id="audit-filters">
      <label>Table
        <select name="table">
          <option value="">All tables</option>
          ${TABLES.map((t) => `<option ${t === table ? 'selected' : ''}>${t}</option>`).join('')}
        </select>
      </label>
      <label>Action
        <select name="action">
          <option value="">Any</option>
          ${['INSERT', 'UPDATE', 'DELETE'].map((a) => `<option ${a === action ? 'selected' : ''}>${a}</option>`).join('')}
        </select>
      </label>
      <label>User <input name="actor" value="${esc(actor)}" placeholder="email"></label>
      <label>Since <input name="from" type="date" value="${esc(from)}"></label>
      <button type="submit" class="secondary">Filter</button>
    </form>
    <table id="audit-table">
      <thead><tr><th>When</th><th>User</th><th>Action</th><th>Table</th><th>Record</th><th>Details</th></tr></thead>
      <tbody>
        ${rows.length ? rows.map((r) => `
          <tr>
            <td>${fmtDateTime(r.occurred_at)}</td>
            <td>${esc(r.actor)}</td>
            <td>${esc(r.action)}</td>
            <td>${esc(r.table_name)}</td>
            <td>${esc(r.record_id)}</td>
            <td class="json">${diff(r)}</td>
          </tr>`).join('') : '<tr><td colspan="6" class="muted">No entries.</td></tr>'}
      </tbody>
    </table>`;

  app.appendChild(pagination({
    page, pageSize: PAGE_SIZE, total: total ?? rows.length,
    onChange: (p) => setQuery({ table, actor, action, from, page: p }),
  }));

  app.querySelector('#audit-filters').addEventListener('submit', (e) => {
    e.preventDefault();
    const f = e.target.elements;
    setQuery({ table: f.table.value, action: f.action.value, actor: f.actor.value.trim(), from: f.from.value, page: 1 });
  });
}
