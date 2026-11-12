import { api } from '../api.js';
import { currentUser, hasRole } from '../session.js';
import { setQuery } from '../router.js';
import { esc, badge, fmtDate, fmtNumber, toast, showError, promptDialog, pagination } from '../ui.js';

const PAGE_SIZE = 15;
const STATUSES = ['draft', 'submitted', 'approved', 'rejected'];

export async function renderTimesheets(app, _params, query) {
  const user = currentUser();
  const reviewer = hasRole('admin', 'manager');
  const status = query.get('status') ?? (reviewer ? 'submitted' : '');
  const page = Math.max(1, Number(query.get('page')) || 1);

  const qs = new URLSearchParams({
    select: 'id,employee_id,employee_name,department,week_start,week_end,status,total_hours,reject_reason,submitted_at',
    order: 'week_start.desc,employee_name.asc',
    limit: PAGE_SIZE,
    offset: (page - 1) * PAGE_SIZE,
  });
  if (status) qs.set('status', `eq.${status}`);
  if (!reviewer) qs.set('employee_id', `eq.${user.employee_id}`);

  const { data: rows, total } = await api.list('/timesheets', qs, { count: true });

  app.innerHTML = `
    <div class="page-header">
      <h1>Timesheets</h1>
      ${user.employee_id || user.role === 'admin' ? '<a href="#/timesheets/new"><button type="button" id="new-timesheet">New timesheet</button></a>' : ''}
    </div>
    <div class="toolbar">
      <label>Status
        <select id="status-filter">
          <option value="">All</option>
          ${STATUSES.map((s) => `<option value="${s}" ${s === status ? 'selected' : ''}>${s}</option>`).join('')}
        </select>
      </label>
    </div>
    <table id="timesheets-table">
      <thead><tr>
        ${reviewer ? '<th>Employee</th><th>Department</th>' : ''}
        <th>Week</th><th class="num">Hours</th><th>Status</th><th>Notes</th><th></th>
      </tr></thead>
      <tbody>
        ${rows.length ? rows.map((t) => `
          <tr data-id="${t.id}">
            ${reviewer ? `<td>${esc(t.employee_name)}</td><td>${esc(t.department)}</td>` : ''}
            <td><a href="#/timesheets/${t.id}">${fmtDate(t.week_start)} &ndash; ${fmtDate(t.week_end)}</a></td>
            <td class="num">${fmtNumber(t.total_hours)}</td>
            <td>${badge(t.status)}</td>
            <td>${t.status === 'rejected' ? esc(t.reject_reason) : ''}</td>
            <td>
              ${reviewer && t.status === 'submitted' && t.employee_id !== user.employee_id ? `
                <button type="button" class="small" data-approve="${t.id}">Approve</button>
                <button type="button" class="small danger" data-reject="${t.id}">Reject</button>` : ''}
            </td>
          </tr>`).join('') : `<tr><td colspan="7" class="muted">No timesheets.</td></tr>`}
      </tbody>
    </table>`;

  app.appendChild(pagination({
    page, pageSize: PAGE_SIZE, total: total ?? rows.length,
    onChange: (p) => setQuery({ status, page: p }),
  }));

  app.querySelector('#status-filter').addEventListener('change', (e) => setQuery({ status: e.target.value, page: 1 }));

  const reload = () => window.dispatchEvent(new HashChangeEvent('hashchange'));

  app.querySelectorAll('[data-approve]').forEach((b) => b.addEventListener('click', async () => {
    b.disabled = true;
    try {
      await api.rpc('approve_timesheet', { id: Number(b.dataset.approve) });
      toast('Timesheet approved');
      reload();
    } catch (err) {
      b.disabled = false;
      showError(app, err);
    }
  }));

  app.querySelectorAll('[data-reject]').forEach((b) => b.addEventListener('click', async () => {
    const reason = await promptDialog('Reject timesheet', { label: 'Reason for rejection', okLabel: 'Reject' });
    if (!reason) return;
    try {
      await api.rpc('reject_timesheet', { id: Number(b.dataset.reject), reason });
      toast('Timesheet rejected');
      reload();
    } catch (err) {
      showError(app, err);
    }
  }));
}
