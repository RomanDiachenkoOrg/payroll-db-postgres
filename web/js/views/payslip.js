import { api } from '../api.js';
import { esc, badge, fmtMoney, fmtDate, fmtNumber } from '../ui.js';
import { downloadCsv } from '../csv.js';

export async function renderPayslip(app, params) {
  const p = await api.one('/payslips', { id: `eq.${params.id}` });
  const hourly = p.employment_type === 'hourly';
  const totalDeductions = ['income_tax', 'social_contribution', 'pension', 'other_deductions']
    .reduce((acc, k) => acc + Number(p[k]), 0);

  const rows = [
    ['Gross pay', p.gross],
    ['Income tax', -p.income_tax],
    ['Social contribution', -p.social_contribution],
    ['Pension', -p.pension],
    ['Other deductions', -p.other_deductions],
  ];

  app.innerHTML = `
    <div class="payslip panel" id="payslip">
      <div class="page-header">
        <h1>Payslip</h1>
        <div class="no-print">
          <button type="button" class="secondary" id="print-payslip">Print</button>
          <button type="button" class="secondary" id="export-payslip">Export CSV</button>
        </div>
      </div>
      <p><strong>Acme Corporation</strong> &mdash; pay period ${fmtDate(p.period_start)} to ${fmtDate(p.period_end)}, paid ${fmtDate(p.pay_date)} ${badge(p.pay_run_status)}</p>
      <dl>
        <dt>Employee</dt><dd>${esc(p.employee_name)} (${esc(p.employee_no)})</dd>
        <dt>Job title</dt><dd>${esc(p.job_title)}</dd>
        <dt>Department</dt><dd>${esc(p.department)}</dd>
        <dt>Pay basis</dt><dd>${hourly ? `${fmtMoney(p.hourly_rate)} per hour` : `${fmtMoney(p.annual_salary)} per year`}</dd>
        ${hourly ? `<dt>Hours</dt><dd>${fmtNumber(p.regular_hours)} regular, ${fmtNumber(p.overtime_hours)} overtime (x1.5)</dd>` : ''}
      </dl>
      <h2>Breakdown</h2>
      <table id="payslip-breakdown">
        <tbody>
          ${rows.map(([label, value]) => `<tr><td>${label}</td><td class="num">${fmtMoney(value)}</td></tr>`).join('')}
          <tr><td>Total deductions</td><td class="num">${fmtMoney(-totalDeductions)}</td></tr>
          <tr class="total"><td>Net pay</td><td class="num" id="net-pay">${fmtMoney(p.net)}</td></tr>
        </tbody>
      </table>
    </div>`;

  app.querySelector('#print-payslip').addEventListener('click', () => window.print());
  app.querySelector('#export-payslip').addEventListener('click', () => {
    const columns = [
      { key: 'employee_no', label: 'Employee no.' },
      { key: 'employee_name', label: 'Employee' },
      { key: 'period_start', label: 'Period start' },
      { key: 'period_end', label: 'Period end' },
      { key: 'pay_date', label: 'Pay date' },
      { key: 'regular_hours', label: 'Regular hours' },
      { key: 'overtime_hours', label: 'Overtime hours' },
      { key: 'gross', label: 'Gross' },
      { key: 'income_tax', label: 'Income tax' },
      { key: 'social_contribution', label: 'Social contribution' },
      { key: 'pension', label: 'Pension' },
      { key: 'other_deductions', label: 'Other deductions' },
      { key: 'net', label: 'Net' },
    ];
    downloadCsv(`payslip-${p.employee_no}-${p.period_start}.csv`, columns, [p]);
  });
}
