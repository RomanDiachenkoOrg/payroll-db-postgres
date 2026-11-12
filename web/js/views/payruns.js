import { api } from '../api.js';
import { isAdmin } from '../session.js';
import { navigate } from '../router.js';
import { esc, badge, fmtMoney, fmtDate, toast, setFieldError, clearFieldErrors, isoDate } from '../ui.js';

export async function renderPayRuns(app) {
  const runs = await api.list('/pay_runs', { order: 'period_start.desc' });

  // default the form to the month after the latest run
  const latest = runs[0];
  const nextStart = latest ? new Date(`${latest.period_end}T00:00:00`) : new Date();
  if (latest) nextStart.setDate(nextStart.getDate() + 1);
  else nextStart.setDate(1);
  const nextEnd = new Date(nextStart.getFullYear(), nextStart.getMonth() + 1, 0);

  app.innerHTML = `
    <h1>Pay runs</h1>
    <div class="panel">
      <table id="payruns-table">
        <thead><tr><th>Period</th><th>Pay date</th><th>Status</th><th class="num">Payslips</th>
          <th class="num">Gross</th><th class="num">Net</th><th></th></tr></thead>
        <tbody>
          ${runs.map((r) => `
            <tr data-id="${r.id}">
              <td><a href="#/payruns/${r.id}">${fmtDate(r.period_start)} &ndash; ${fmtDate(r.period_end)}</a></td>
              <td>${fmtDate(r.pay_date)}</td>
              <td>${badge(r.status)}</td>
              <td class="num">${r.payslip_count}</td>
              <td class="num">${fmtMoney(r.total_gross)}</td>
              <td class="num">${fmtMoney(r.total_net)}</td>
              <td><a href="#/payruns/${r.id}">Open</a></td>
            </tr>`).join('')}
        </tbody>
      </table>
    </div>
    ${isAdmin() ? `
    <div class="panel">
      <h2>Create pay run</h2>
      <form id="payrun-form" class="grid" novalidate>
        <div class="field">
          <label for="period_start">Period start</label>
          <input id="period_start" name="period_start" type="date" value="${isoDate(nextStart)}" required>
          <span class="error" data-error-for="period_start"></span>
        </div>
        <div class="field">
          <label for="period_end">Period end</label>
          <input id="period_end" name="period_end" type="date" value="${isoDate(nextEnd)}" required>
          <span class="error" data-error-for="period_end"></span>
        </div>
        <div class="field">
          <label for="pay_date">Pay date</label>
          <input id="pay_date" name="pay_date" type="date" value="${isoDate(nextEnd)}" required>
          <span class="error" data-error-for="pay_date"></span>
        </div>
        <div class="field">
          <label for="notes">Notes</label>
          <input id="notes" name="notes" maxlength="500">
        </div>
        <div id="payrun-error" class="alert error" role="alert" hidden></div>
        <div class="form-actions"><button type="submit" id="create-payrun">Create pay run</button></div>
      </form>
    </div>` : ''}`;

  const form = app.querySelector('#payrun-form');
  form?.addEventListener('submit', async (e) => {
    e.preventDefault();
    clearFieldErrors(form);
    const errorBox = app.querySelector('#payrun-error');
    errorBox.hidden = true;
    const f = form.elements;
    let ok = true;
    ['period_start', 'period_end', 'pay_date'].forEach((n) => {
      if (!f[n].value) { setFieldError(form, n, 'Required'); ok = false; }
    });
    if (ok && f.period_end.value < f.period_start.value) {
      setFieldError(form, 'period_end', 'Must be on or after period start');
      ok = false;
    }
    if (!ok) return;
    try {
      const id = await api.rpc('create_pay_run', {
        period_start: f.period_start.value, period_end: f.period_end.value,
        pay_date: f.pay_date.value, notes: f.notes.value,
      });
      toast('Pay run created');
      navigate(`/payruns/${id}`);
    } catch (err) {
      errorBox.textContent = err.message;
      errorBox.hidden = false;
    }
  });
}
