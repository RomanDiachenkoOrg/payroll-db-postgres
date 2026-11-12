import { api } from '../api.js';
import { isAdmin } from '../session.js';
import { setQuery } from '../router.js';
import { esc, badge, fmtMoney, fmtDate, pagination, confirmDialog, toast, showError } from '../ui.js';

const PAGE_SIZE = 10;
const SORTABLE = {
  name: 'last_name,first_name',
  department: 'department,last_name',
  hire_date: 'hire_date',
  employee_no: 'employee_no',
};

export async function renderEmployees(app, _params, query) {
  const search = query.get('q') || '';
  const departmentId = query.get('department') || '';
  const status = query.get('status') ?? 'active';
  const sort = SORTABLE[query.get('sort')] ? query.get('sort') : 'name';
  const dir = query.get('dir') === 'desc' ? 'desc' : 'asc';
  const page = Math.max(1, Number(query.get('page')) || 1);

  const departments = await api.list('/departments', { select: 'id,name', order: 'name' });

  const qs = new URLSearchParams();
  qs.set('select', 'id,employee_no,full_name,email,department,job_title,employment_type,annual_salary,hourly_rate,hire_date,status');
  if (search) qs.set('search_text', `ilike.*${search.toLowerCase()}*`);
  if (departmentId) qs.set('department_id', `eq.${departmentId}`);
  if (status) qs.set('status', `eq.${status}`);
  qs.set('order', SORTABLE[sort].split(',').map((c) => `${c}.${dir}`).join(','));
  qs.set('limit', PAGE_SIZE);
  qs.set('offset', (page - 1) * PAGE_SIZE);

  const { data: rows, total } = await api.list('/employee_directory', qs, { count: true });

  const sortHeader = (key, label) => {
    const active = sort === key;
    const nextDir = active && dir === 'asc' ? 'desc' : 'asc';
    const arrow = active ? (dir === 'asc' ? ' ▲' : ' ▼') : '';
    return `<th aria-sort="${active ? (dir === 'asc' ? 'ascending' : 'descending') : 'none'}">
      <button type="button" class="sort" data-sort="${key}" data-dir="${nextDir}">${label}${arrow}</button></th>`;
  };

  app.innerHTML = `
    <div class="page-header">
      <h1>Employees</h1>
      ${isAdmin() ? '<a href="#/employees/new"><button type="button" id="new-employee">New employee</button></a>' : ''}
    </div>
    <form class="toolbar" id="employee-filters" role="search">
      <label>Search
        <input type="search" name="q" value="${esc(search)}" placeholder="Name, email or number">
      </label>
      <label>Department
        <select name="department">
          <option value="">All departments</option>
          ${departments.map((d) => `<option value="${d.id}" ${String(d.id) === departmentId ? 'selected' : ''}>${esc(d.name)}</option>`).join('')}
        </select>
      </label>
      <label>Status
        <select name="status">
          <option value="active" ${status === 'active' ? 'selected' : ''}>Active</option>
          <option value="inactive" ${status === 'inactive' ? 'selected' : ''}>Inactive</option>
          <option value="" ${status === '' ? 'selected' : ''}>All</option>
        </select>
      </label>
      <button type="submit" class="secondary">Apply</button>
    </form>
    <table id="employees-table">
      <thead><tr>
        ${sortHeader('employee_no', 'No.')}
        ${sortHeader('name', 'Name')}
        ${sortHeader('department', 'Department')}
        <th>Job title</th>
        <th class="num">Pay</th>
        ${sortHeader('hire_date', 'Hired')}
        <th>Status</th>
        ${isAdmin() ? '<th><span class="visually-hidden">Actions</span></th>' : ''}
      </tr></thead>
      <tbody>
        ${rows.length ? rows.map((r) => `
          <tr data-id="${r.id}">
            <td>${esc(r.employee_no)}</td>
            <td><a href="#/employees/${r.id}">${esc(r.full_name)}</a><br><small class="muted">${esc(r.email)}</small></td>
            <td>${esc(r.department)}</td>
            <td>${esc(r.job_title)}</td>
            <td class="num">${r.employment_type === 'salaried' ? `${fmtMoney(r.annual_salary)}/yr` : `${fmtMoney(r.hourly_rate)}/h`}</td>
            <td>${fmtDate(r.hire_date)}</td>
            <td>${badge(r.status)}</td>
            ${isAdmin() ? `<td>
              <a href="#/employees/${r.id}/edit"><button type="button" class="small secondary">Edit</button></a>
              ${r.status === 'active' ? `<button type="button" class="small danger" data-deactivate="${r.id}" data-name="${esc(r.full_name)}">Deactivate</button>` : ''}
            </td>` : ''}
          </tr>`).join('') : `<tr><td colspan="8" class="muted">No employees match the filters.</td></tr>`}
      </tbody>
    </table>`;

  app.appendChild(pagination({
    page, pageSize: PAGE_SIZE, total: total ?? rows.length,
    onChange: (p) => setQuery({ q: search, department: departmentId, status, sort, dir, page: p }),
  }));

  app.querySelector('#employee-filters').addEventListener('submit', (e) => {
    e.preventDefault();
    const f = e.target.elements;
    setQuery({ q: f.q.value.trim(), department: f.department.value, status: f.status.value, sort, dir, page: 1 });
  });

  app.querySelectorAll('button.sort').forEach((b) => b.addEventListener('click', () => {
    setQuery({ q: search, department: departmentId, status, sort: b.dataset.sort, dir: b.dataset.dir, page: 1 });
  }));

  app.querySelectorAll('[data-deactivate]').forEach((b) => b.addEventListener('click', async () => {
    const ok = await confirmDialog(`Deactivate ${b.dataset.name}? Their login will be disabled.`, { okLabel: 'Deactivate' });
    if (!ok) return;
    try {
      await api.rpc('deactivate_employee', { employee_id: Number(b.dataset.deactivate) });
      toast('Employee deactivated');
      setQuery({ q: search, department: departmentId, status, sort, dir, page });
      window.dispatchEvent(new HashChangeEvent('hashchange'));
    } catch (err) {
      showError(app, err);
    }
  }));
}
