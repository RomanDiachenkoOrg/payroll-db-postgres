import { api } from '../api.js';
import { currentUser, isAdmin, hasRole } from '../session.js';
import { navigate } from '../router.js';
import { esc, badge, fmtDate, fmtNumber, isoDate, mondayOf, addDays, toast, showError, confirmDialog, promptDialog } from '../ui.js';

const DAYS = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

export async function renderTimesheetEditor(app, params) {
  const user = currentUser();
  let ts = null;
  if (params.id) {
    ts = await api.one('/timesheets', { id: `eq.${params.id}` });
  }

  const employees = isAdmin() && !ts
    ? await api.list('/employee_directory', { select: 'id,full_name', status: 'eq.active', order: 'last_name' })
    : [];

  const weekStart = ts ? ts.week_start : isoDate(mondayOf(new Date()));
  const hours = ts ? ts.hours.map(Number) : [0, 0, 0, 0, 0, 0, 0];
  const editable = !ts || ['draft', 'rejected'].includes(ts.status);
  const own = !ts || ts.employee_id === user.employee_id;
  const canEdit = editable && (own || isAdmin());
  const canReview = ts && ts.status === 'submitted' && hasRole('admin', 'manager') && ts.employee_id !== user.employee_id;

  app.innerHTML = `
    <div class="page-header">
      <h1>${ts ? `Timesheet &ndash; ${esc(ts.employee_name)}` : 'New timesheet'} ${ts ? badge(ts.status) : ''}</h1>
      <a href="#/timesheets" class="no-print">Back to timesheets</a>
    </div>
    ${ts && ts.status === 'rejected' ? `<div class="alert error" role="alert">Rejected: ${esc(ts.reject_reason)}</div>` : ''}
    <div class="panel">
      <form id="timesheet-form" novalidate>
        <div class="toolbar">
          ${employees.length ? `
          <label for="ts-employee">Employee
            <select id="ts-employee" name="employee_id">
              ${employees.map((e) => `<option value="${e.id}" ${e.id === user.employee_id ? 'selected' : ''}>${esc(e.full_name)}</option>`).join('')}
            </select>
          </label>` : ''}
          <label for="ts-week">Week starting (Monday)
            <input id="ts-week" name="week_start" type="date" value="${weekStart}" ${ts ? 'disabled' : ''} required>
          </label>
        </div>
        <table class="hours-grid" id="hours-grid">
          <thead><tr>${DAYS.map((d, i) => `<th class="num">${d}<br><small class="muted" data-day-label="${i}"></small></th>`).join('')}<th class="num">Total</th></tr></thead>
          <tbody><tr>
            ${hours.map((h, i) => `<td class="num">
              <label class="visually-hidden" for="h${i}">${DAYS[i]} hours</label>
              <input id="h${i}" name="h${i}" type="number" min="0" max="24" step="0.25" value="${h}" ${canEdit ? '' : 'disabled'}>
            </td>`).join('')}
            <td class="num"><strong id="total-hours">${fmtNumber(hours.reduce((a, b) => a + b, 0))}</strong></td>
          </tr></tbody>
        </table>
        <p class="error" id="hours-error" role="alert"></p>
        <div class="field">
          <label for="ts-notes">Notes</label>
          <textarea id="ts-notes" name="notes" rows="2" maxlength="500" ${canEdit ? '' : 'disabled'}>${esc(ts?.notes)}</textarea>
        </div>
        <div class="form-actions">
          ${canEdit ? '<button type="submit" class="secondary" id="save-draft">Save draft</button>' : ''}
          ${canEdit ? '<button type="button" id="submit-timesheet">Submit for approval</button>' : ''}
          ${canEdit && ts ? '<button type="button" class="danger" id="delete-timesheet">Delete</button>' : ''}
          ${canReview ? '<button type="button" id="approve-timesheet">Approve</button><button type="button" class="danger" id="reject-timesheet">Reject</button>' : ''}
        </div>
      </form>
    </div>
    ${ts?.decided_by ? `<p class="muted">Decided by ${esc(ts.decided_by)} on ${fmtDate(ts.decided_at)}</p>` : ''}`;

  const form = app.querySelector('#timesheet-form');
  const errorEl = app.querySelector('#hours-error');

  const updateLabels = () => {
    const start = form.elements.week_start.value;
    DAYS.forEach((_, i) => {
      const el = app.querySelector(`[data-day-label="${i}"]`);
      el.textContent = start ? addDays(start, i).slice(5) : '';
    });
  };
  const readHours = () => DAYS.map((_, i) => Number(form.elements[`h${i}`].value || 0));
  const updateTotal = () => {
    app.querySelector('#total-hours').textContent = fmtNumber(readHours().reduce((a, b) => a + b, 0));
  };
  form.elements.week_start.addEventListener('change', updateLabels);
  form.addEventListener('input', updateTotal);
  updateLabels();

  const validate = () => {
    errorEl.textContent = '';
    const start = form.elements.week_start.value;
    if (!start) { errorEl.textContent = 'Week start is required'; return null; }
    if (new Date(`${start}T00:00:00`).getDay() !== 1) { errorEl.textContent = 'Week must start on a Monday'; return null; }
    const values = readHours();
    const bad = values.findIndex((h) => Number.isNaN(h) || h < 0 || h > 24);
    if (bad >= 0) { errorEl.textContent = `${DAYS[bad]}: hours must be between 0 and 24`; return null; }
    return values;
  };

  const save = async () => {
    const values = validate();
    if (!values) return null;
    const employeeId = ts ? ts.employee_id : Number(form.elements.employee_id?.value || user.employee_id);
    return api.rpc('save_timesheet', {
      employee_id: employeeId,
      week_start: form.elements.week_start.value,
      hours: values,
      notes: form.elements.notes.value,
    });
  };

  form.addEventListener('submit', async (e) => {
    e.preventDefault();
    try {
      const id = await save();
      if (id === null) return;
      toast('Timesheet saved');
      navigate(`/timesheets/${id}`);
    } catch (err) { showError(app, err); }
  });

  app.querySelector('#submit-timesheet')?.addEventListener('click', async () => {
    try {
      const id = await save();
      if (id === null) return;
      await api.rpc('submit_timesheet', { id });
      toast('Timesheet submitted');
      navigate(`/timesheets/${id}`);
    } catch (err) { showError(app, err); }
  });

  app.querySelector('#delete-timesheet')?.addEventListener('click', async () => {
    if (!(await confirmDialog('Delete this timesheet?', { okLabel: 'Delete' }))) return;
    try {
      await api.rpc('delete_timesheet', { id: ts.id });
      toast('Timesheet deleted');
      navigate('/timesheets');
    } catch (err) { showError(app, err); }
  });

  app.querySelector('#approve-timesheet')?.addEventListener('click', async () => {
    try {
      await api.rpc('approve_timesheet', { id: ts.id });
      toast('Timesheet approved');
      navigate('/timesheets');
    } catch (err) { showError(app, err); }
  });

  app.querySelector('#reject-timesheet')?.addEventListener('click', async () => {
    const reason = await promptDialog('Reject timesheet', { label: 'Reason for rejection', okLabel: 'Reject' });
    if (!reason) return;
    try {
      await api.rpc('reject_timesheet', { id: ts.id, reason });
      toast('Timesheet rejected');
      navigate('/timesheets');
    } catch (err) { showError(app, err); }
  });
}
