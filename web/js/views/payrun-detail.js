import { api } from '../api.js';
import { isAdmin } from '../session.js';
import { navigate } from '../router.js';
import { esc, badge, fmtMoney, fmtDate, fmtDateTime, fmtNumber, toast, showError, confirmDialog } from '../ui.js';
import { downloadCsv } from '../csv.js';

const LINE_COLUMNS = [
  { key: 'employee_no', label: 'Employee no.' },
  { key: 'employee_name', label: 'Employee' },
  { key: 'department', label: 'Department' },
  { key: 'employment_type', label: 'Type' },
  { key: 'regular_hours', label: 'Regular hours' },
  { key: 'overtime_hours', label: 'Overtime hours' },
  { key: 'gross', label: 'Gross' },
  { key: 'income_tax', label: 'Income tax' },
  { key: 'social_contribution', label: 'Social' },
  { key: 'pension', label: 'Pension' },
  { key: 'other_deductions', label: 'Other' },
  { key: 'net', label: 'Net' },
];

export async function renderPayRunDetail(app, params) {
  const id = Number(params.id);
  const [run, lines] = await Promise.all([
    api.one('/pay_runs', { id: `eq.${id}` }),
    api.list('/payslips', { pay_run_id: `eq.${id}`, order: 'department.asc,employee_name.asc' }),
  ]);

  const sum = (k) => lines.reduce((acc, l) => acc + Number(l[k]), 0);
  const admin = isAdmin();
  const s = run.status;

  app.innerHTML = `
    <div class="page-header">
      <h1>Pay run ${fmtDate(run.period_start)} &ndash; ${fmtDate(run.period_end)} ${badge(s)}</h1>
      <a href="#/payruns" class="no-print">All pay runs</a>
    </div>
    <div class="panel">
      <dl class="payslip">
        <dt>Pay date</dt><dd>${fmtDate(run.pay_date)}</dd>
        <dt>Notes</dt><dd>${esc(run.notes)}</dd>
        <dt>Created</dt><dd>${fmtDateTime(run.created_at)} by ${esc(run.created_by)}</dd>
        ${run.calculated_at ? `<dt>Calculated</dt><dd>${fmtDateTime(run.calculated_at)}</dd>` : ''}
        ${run.approved_at ? `<dt>Approved</dt><dd>${fmtDateTime(run.approved_at)} by ${esc(run.approved_by)}</dd>` : ''}
        ${run.paid_at ? `<dt>Paid</dt><dd>${fmtDateTime(run.paid_at)}</dd>` : ''}
      </dl>
      ${s === 'paid' ? '<p class="alert info">This pay run is paid and locked.</p>' : ''}
      <div class="form-actions no-print">
        ${admin && ['draft', 'calculated'].includes(s) ? `<button type="button" id="calculate">${s === 'draft' ? 'Calculate' : 'Recalculate'}</button>` : ''}
        ${admin && s === 'calculated' ? '<button type="button" id="approve">Approve</button>' : ''}
        ${admin && s === 'approved' ? '<button type="button" id="mark-paid">Mark as paid</button>' : ''}
        ${admin && ['draft', 'calculated'].includes(s) ? '<button type="button" class="danger" id="delete-run">Delete</button>' : ''}
        ${lines.length ? '<button type="button" class="secondary" id="export-lines">Export CSV</button>' : ''}
      </div>
    </div>

    <div class="panel">
      <h2>Payslips (${lines.length})</h2>
      ${lines.length ? `
      <table id="payrun-lines">
        <thead><tr><th>Employee</th><th>Department</th><th class="num">Hours (OT)</th><th class="num">Gross</th>
          <th class="num">Tax</th><th class="num">Social</th><th class="num">Pension</th><th class="num">Other</th><th class="num">Net</th></tr></thead>
        <tbody>
          ${lines.map((l) => `
            <tr>
              <td><a href="#/payslips/${l.id}">${esc(l.employee_name)}</a></td>
              <td>${esc(l.department)}</td>
              <td class="num">${l.employment_type === 'hourly' ? `${fmtNumber(l.regular_hours)} (${fmtNumber(l.overtime_hours)})` : '&mdash;'}</td>
              <td class="num">${fmtMoney(l.gross)}</td>
              <td class="num">${fmtMoney(l.income_tax)}</td>
              <td class="num">${fmtMoney(l.social_contribution)}</td>
              <td class="num">${fmtMoney(l.pension)}</td>
              <td class="num">${fmtMoney(l.other_deductions)}</td>
              <td class="num">${fmtMoney(l.net)}</td>
            </tr>`).join('')}
          <tr class="total">
            <td colspan="3">Total</td>
            <td class="num">${fmtMoney(sum('gross'))}</td>
            <td class="num">${fmtMoney(sum('income_tax'))}</td>
            <td class="num">${fmtMoney(sum('social_contribution'))}</td>
            <td class="num">${fmtMoney(sum('pension'))}</td>
            <td class="num">${fmtMoney(sum('other_deductions'))}</td>
            <td class="num">${fmtMoney(sum('net'))}</td>
          </tr>
        </tbody>
      </table>` : '<p class="muted">Not calculated yet.</p>'}
    </div>`;

  const reload = () => window.dispatchEvent(new HashChangeEvent('hashchange'));
  const action = (selector, fn, message, confirmText) => {
    app.querySelector(selector)?.addEventListener('click', async (e) => {
      if (confirmText && !(await confirmDialog(confirmText))) return;
      e.target.disabled = true;
      try {
        await fn();
        toast(message);
        reload();
      } catch (err) {
        e.target.disabled = false;
        showError(app, err);
      }
    });
  };

  action('#calculate', () => api.rpc('calculate_pay_run', { id }), 'Pay run calculated');
  action('#approve', () => api.rpc('approve_pay_run', { id }), 'Pay run approved',
    'Approve this pay run? Payslips will become visible to employees.');
  action('#mark-paid', () => api.rpc('mark_pay_run_paid', { id }), 'Pay run marked as paid',
    'Mark as paid? The pay run will be locked and cannot be changed afterwards.');

  app.querySelector('#delete-run')?.addEventListener('click', async () => {
    if (!(await confirmDialog('Delete this pay run and its payslips?', { okLabel: 'Delete' }))) return;
    try {
      await api.rpc('delete_pay_run', { id });
      toast('Pay run deleted');
      navigate('/payruns');
    } catch (err) { showError(app, err); }
  });

  app.querySelector('#export-lines')?.addEventListener('click', () => {
    downloadCsv(`payrun-${run.period_start}-${run.period_end}.csv`, LINE_COLUMNS, lines);
  });
}
