import { api } from '../api.js';
import { setQuery } from '../router.js';
import { esc, fmtMoney } from '../ui.js';
import { downloadCsv } from '../csv.js';

const COLUMNS = [
  { key: 'department', label: 'Department' },
  { key: 'employees', label: 'Employees' },
  { key: 'payslips', label: 'Payslips' },
  { key: 'gross', label: 'Gross' },
  { key: 'income_tax', label: 'Income tax' },
  { key: 'social_contribution', label: 'Social contribution' },
  { key: 'pension', label: 'Pension' },
  { key: 'other_deductions', label: 'Other deductions' },
  { key: 'net', label: 'Net' },
];
const MONEY = new Set(['gross', 'income_tax', 'social_contribution', 'pension', 'other_deductions', 'net']);

export async function renderReports(app, _params, query) {
  const year = new Date().getFullYear();
  const from = query.get('from') || `${year}-01-01`;
  const to = query.get('to') || `${year}-12-31`;

  const rows = from <= to ? await api.rpcGet('payroll_cost_by_department', { date_from: from, date_to: to }) : [];
  const totals = Object.fromEntries(COLUMNS.slice(1).map((c) => [c.key, rows.reduce((a, r) => a + Number(r[c.key]), 0)]));

  app.innerHTML = `
    <h1>Payroll cost by department</h1>
    <form class="toolbar" id="report-filters">
      <label for="from">From <input id="from" name="from" type="date" value="${from}" required></label>
      <label for="to">To <input id="to" name="to" type="date" value="${to}" required></label>
      <button type="submit" class="secondary">Run report</button>
      <button type="button" id="export-report" ${rows.length ? '' : 'disabled'}>Export CSV</button>
      <button type="button" class="secondary" id="print-report">Print</button>
    </form>
    ${from > to ? '<div class="alert error" role="alert">"From" must be before "To".</div>' : ''}
    <p class="muted">Includes approved and paid pay runs whose period lies within the range.</p>
    <table id="report-table">
      <thead><tr>${COLUMNS.map((c) => `<th class="${c.key === 'department' ? '' : 'num'}">${c.label}</th>`).join('')}</tr></thead>
      <tbody>
        ${rows.length ? rows.map((r) => `<tr>${COLUMNS.map((c) => `<td class="${c.key === 'department' ? '' : 'num'}">${
          MONEY.has(c.key) ? fmtMoney(r[c.key]) : esc(r[c.key])}</td>`).join('')}</tr>`).join('')
          : `<tr><td colspan="${COLUMNS.length}" class="muted">No payroll data for this period.</td></tr>`}
        ${rows.length ? `<tr class="total"><td>Total</td>${COLUMNS.slice(1).map((c) => `<td class="num">${
          MONEY.has(c.key) ? fmtMoney(totals[c.key]) : totals[c.key]}</td>`).join('')}</tr>` : ''}
      </tbody>
    </table>`;

  app.querySelector('#report-filters').addEventListener('submit', (e) => {
    e.preventDefault();
    setQuery({ from: e.target.elements.from.value, to: e.target.elements.to.value });
  });
  app.querySelector('#export-report').addEventListener('click', () => {
    downloadCsv(`payroll-cost-${from}-${to}.csv`, COLUMNS, rows);
  });
  app.querySelector('#print-report').addEventListener('click', () => window.print());
}
