import { api } from '../api.js';
import { currentUser, isEmployee } from '../session.js';
import { esc, badge, fmtMoney, fmtDate } from '../ui.js';

// Employees see their own payslips; admins/managers get every payslip they can see.
export async function renderMyPayslips(app) {
  const user = currentUser();
  const query = {
    select: 'id,employee_name,department,period_start,period_end,pay_date,pay_run_status,gross,net',
    order: 'period_start.desc,employee_name.asc',
    limit: 200,
  };
  if (isEmployee()) query.employee_id = `eq.${user.employee_id}`;
  const rows = await api.list('/payslips', query);

  app.innerHTML = `
    <h1>${isEmployee() ? 'My payslips' : 'Payslips'}</h1>
    <table id="payslips-table">
      <thead><tr>${isEmployee() ? '' : '<th>Employee</th><th>Department</th>'}<th>Period</th><th>Pay date</th><th>Status</th>
        <th class="num">Gross</th><th class="num">Net</th><th></th></tr></thead>
      <tbody>
        ${rows.length ? rows.map((p) => `
          <tr>
            ${isEmployee() ? '' : `<td>${esc(p.employee_name)}</td><td>${esc(p.department)}</td>`}
            <td>${fmtDate(p.period_start)} &ndash; ${fmtDate(p.period_end)}</td>
            <td>${fmtDate(p.pay_date)}</td>
            <td>${badge(p.pay_run_status)}</td>
            <td class="num">${fmtMoney(p.gross)}</td>
            <td class="num">${fmtMoney(p.net)}</td>
            <td><a href="#/payslips/${p.id}">View</a></td>
          </tr>`).join('') : '<tr><td colspan="8" class="muted">No payslips.</td></tr>'}
      </tbody>
    </table>`;
}
