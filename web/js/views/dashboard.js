import { api } from '../api.js';
import { currentUser, isEmployee } from '../session.js';
import { esc, fmtMoney, fmtDate } from '../ui.js';

export async function renderDashboard(app) {
  const user = currentUser();
  const d = await api.rpcGet('dashboard');
  const last = d.last_payroll;
  const history = d.payroll_history || [];
  const max = Math.max(1, ...history.map((h) => Number(h.gross)));

  const cards = isEmployee()
    ? `
      <div class="card"><div class="label">My last net pay</div><div class="value" id="kpi-last-payroll">${last ? fmtMoney(last.net) : '&mdash;'}</div></div>
      <div class="card"><div class="label">Timesheets awaiting approval</div><div class="value" id="kpi-pending">${d.pending_timesheets}</div></div>
      <div class="card"><div class="label">Next pay date</div><div class="value" id="kpi-next-pay">${fmtDate(d.next_pay_date)}</div></div>`
    : `
      <div class="card"><div class="label">Active headcount</div><div class="value" id="kpi-headcount">${d.headcount}</div></div>
      <div class="card"><div class="label">Last payroll (gross)</div><div class="value" id="kpi-last-payroll">${last ? fmtMoney(last.gross) : '&mdash;'}</div>
        <div class="muted">${last ? `${fmtDate(last.period_start)} &ndash; ${fmtDate(last.period_end)}` : ''}</div></div>
      <div class="card"><div class="label">Pending timesheets</div><div class="value" id="kpi-pending">${d.pending_timesheets}</div></div>
      <div class="card"><div class="label">Next pay date</div><div class="value" id="kpi-next-pay">${fmtDate(d.next_pay_date)}</div></div>`;

  app.innerHTML = `
    <h1>Welcome, ${esc(user.name)}</h1>
    <section class="cards" aria-label="Key figures">${cards}</section>

    <div class="panel">
      <h2>Payroll history (gross)</h2>
      ${history.length ? `
        <div class="bar-chart" role="img" aria-label="Gross payroll of the last paid pay runs">
          ${history.map((h) => `
            <div class="bar" title="${esc(fmtMoney(h.gross))}">
              <span class="fill" style="height:${Math.round((Number(h.gross) / max) * 100)}%"></span>
              <small>${esc(fmtDate(h.period_end).replace(/ \d+,/, ''))}</small>
            </div>`).join('')}
        </div>` : '<p class="muted">No paid pay runs yet.</p>'}
    </div>

    ${isEmployee() ? '' : `
    <div class="panel">
      <h2>Headcount by department</h2>
      <table id="headcount-table">
        <thead><tr><th>Department</th><th class="num">Active employees</th></tr></thead>
        <tbody>
          ${d.headcount_by_department.map((r) => `<tr><td>${esc(r.department)}</td><td class="num">${r.headcount}</td></tr>`).join('')}
        </tbody>
      </table>
    </div>`}`;
}
