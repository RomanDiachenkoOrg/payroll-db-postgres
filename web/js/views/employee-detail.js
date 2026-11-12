import { api } from '../api.js';
import { isAdmin } from '../session.js';
import { esc, badge, fmtMoney, fmtDate, toast, confirmDialog, showError, setFieldError, clearFieldErrors } from '../ui.js';

export async function renderEmployeeDetail(app, params) {
  const id = Number(params.id);
  const [employee, history, payslips, deductions, ytd] = await Promise.all([
    api.one('/employee_directory', { id: `eq.${id}` }),
    api.list('/salary_history', { employee_id: `eq.${id}`, order: 'effective_date.desc' }),
    api.list('/payslips', { employee_id: `eq.${id}`, order: 'period_start.desc',
      select: 'id,period_start,period_end,pay_date,pay_run_status,gross,net' }),
    api.list('/employee_deductions', { employee_id: `eq.${id}` }),
    api.rpcGet('employee_ytd', { employee_id: id }),
  ]);
  const e = employee;
  const hourly = e.employment_type === 'hourly';
  const payFmt = (row) => (row.hourly_rate != null ? `${fmtMoney(row.hourly_rate)}/h` : `${fmtMoney(row.annual_salary)}/yr`);

  app.innerHTML = `
    <div class="page-header">
      <h1>${esc(e.full_name)} ${badge(e.status)}</h1>
      ${isAdmin() ? `<div class="no-print">
        <a href="#/employees/${e.id}/edit"><button type="button" class="secondary">Edit</button></a>
        ${e.status === 'active'
          ? '<button type="button" class="danger" id="deactivate">Deactivate</button>'
          : '<button type="button" id="reactivate">Reactivate</button>'}
      </div>` : ''}
    </div>

    <div class="panel">
      <h2>Profile</h2>
      <dl class="payslip" id="employee-profile">
        <dt>Employee no.</dt><dd>${esc(e.employee_no)}</dd>
        <dt>Email</dt><dd>${esc(e.email)}</dd>
        <dt>Department</dt><dd>${esc(e.department)}</dd>
        <dt>Job title</dt><dd>${esc(e.job_title)}</dd>
        <dt>Employment</dt><dd>${hourly ? 'Hourly' : 'Salaried'} &mdash; ${payFmt(e)}</dd>
        <dt>Hire date</dt><dd>${fmtDate(e.hire_date)}</dd>
        ${e.termination_date ? `<dt>Termination date</dt><dd>${fmtDate(e.termination_date)}</dd>` : ''}
        <dt>Deductions</dt><dd>${deductions.length ? deductions.map((d) => `${esc(d.name)} ${fmtMoney(d.amount)}`).join(', ') : 'None'}</dd>
        <dt>Paid this year</dt><dd>${fmtMoney(ytd.gross)} gross / ${fmtMoney(ytd.net)} net (${ytd.payslips} payslips)</dd>
      </dl>
    </div>

    <div class="panel">
      <h2>Salary history</h2>
      <table id="salary-history">
        <thead><tr><th>Effective</th><th class="num">Pay</th><th>Reason</th><th>Recorded by</th></tr></thead>
        <tbody>${history.map((h) => `
          <tr><td>${fmtDate(h.effective_date)}</td><td class="num">${payFmt(h)}</td>
              <td>${esc(h.reason)}</td><td>${esc(h.created_by)}</td></tr>`).join('')}
        </tbody>
      </table>
      ${isAdmin() && e.status === 'active' ? `
      <h2>Add raise / rate change</h2>
      <form id="raise-form" class="grid" novalidate>
        <div class="field">
          <label for="raise-date">Effective date</label>
          <input id="raise-date" name="effective_date" type="date" required>
          <span class="error" data-error-for="effective_date"></span>
        </div>
        <div class="field">
          <label for="raise-amount">${hourly ? 'New hourly rate' : 'New annual salary'} (USD)</label>
          <input id="raise-amount" name="amount" type="number" min="0" step="0.01" required>
          <span class="error" data-error-for="amount"></span>
        </div>
        <div class="field">
          <label for="raise-reason">Reason</label>
          <input id="raise-reason" name="reason" maxlength="200">
        </div>
        <div class="form-actions"><button type="submit">Add salary change</button></div>
      </form>` : ''}
    </div>

    <div class="panel">
      <h2>Payslips</h2>
      <table id="employee-payslips">
        <thead><tr><th>Period</th><th>Pay date</th><th>Status</th><th class="num">Gross</th><th class="num">Net</th><th></th></tr></thead>
        <tbody>${payslips.length ? payslips.map((p) => `
          <tr><td>${fmtDate(p.period_start)} &ndash; ${fmtDate(p.period_end)}</td><td>${fmtDate(p.pay_date)}</td>
              <td>${badge(p.pay_run_status)}</td><td class="num">${fmtMoney(p.gross)}</td><td class="num">${fmtMoney(p.net)}</td>
              <td><a href="#/payslips/${p.id}">View</a></td></tr>`).join('')
          : '<tr><td colspan="6" class="muted">No payslips yet.</td></tr>'}
        </tbody>
      </table>
    </div>`;

  const reload = () => window.dispatchEvent(new HashChangeEvent('hashchange'));

  app.querySelector('#deactivate')?.addEventListener('click', async () => {
    if (!(await confirmDialog(`Deactivate ${e.full_name}? Their login will be disabled.`, { okLabel: 'Deactivate' }))) return;
    try {
      await api.rpc('deactivate_employee', { employee_id: id });
      toast('Employee deactivated');
      reload();
    } catch (err) { showError(app, err); }
  });

  app.querySelector('#reactivate')?.addEventListener('click', async () => {
    try {
      await api.rpc('reactivate_employee', { employee_id: id });
      toast('Employee reactivated');
      reload();
    } catch (err) { showError(app, err); }
  });

  const raiseForm = app.querySelector('#raise-form');
  raiseForm?.addEventListener('submit', async (ev) => {
    ev.preventDefault();
    clearFieldErrors(raiseForm);
    const f = raiseForm.elements;
    const amount = Number(f.amount.value);
    let ok = true;
    if (!f.effective_date.value) { setFieldError(raiseForm, 'effective_date', 'Required'); ok = false; }
    if (!(amount > 0)) { setFieldError(raiseForm, 'amount', 'Must be greater than 0'); ok = false; }
    if (!ok) return;
    try {
      await api.rpc('add_salary_change', {
        employee_id: id, effective_date: f.effective_date.value, amount, reason: f.reason.value,
      });
      toast('Salary change recorded');
      reload();
    } catch (err) { showError(raiseForm.parentElement, err); }
  });
}
