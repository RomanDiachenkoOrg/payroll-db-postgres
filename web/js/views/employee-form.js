import { api } from '../api.js';
import { navigate } from '../router.js';
import { esc, toast, setFieldError, clearFieldErrors, isoDate } from '../ui.js';

const EMAIL_RE = /^[^@\s]+@[^@\s]+\.[^@\s]+$/;

export async function renderEmployeeForm(app, params) {
  const editing = Boolean(params.id);
  const [departments, employee] = await Promise.all([
    api.list('/departments', { select: 'id,name', order: 'name' }),
    editing ? api.one('/employees', { id: `eq.${params.id}` }) : Promise.resolve(null),
  ]);
  const e = employee || {
    employment_type: 'salaried', status: 'active', pension_opt_in: false, hire_date: isoDate(new Date()),
  };

  app.innerHTML = `
    <h1>${editing ? `Edit ${esc(e.first_name)} ${esc(e.last_name)}` : 'New employee'}</h1>
    <div class="panel">
      <div id="form-error" class="alert error" role="alert" hidden></div>
      <form id="employee-form" class="grid" novalidate>
        <div class="field">
          <label for="first_name">First name *</label>
          <input id="first_name" name="first_name" maxlength="60" value="${esc(e.first_name)}" required>
          <span class="error" data-error-for="first_name"></span>
        </div>
        <div class="field">
          <label for="last_name">Last name *</label>
          <input id="last_name" name="last_name" maxlength="60" value="${esc(e.last_name)}" required>
          <span class="error" data-error-for="last_name"></span>
        </div>
        <div class="field">
          <label for="email">Work email *</label>
          <input id="email" name="email" type="email" value="${esc(e.email)}" required>
          <span class="error" data-error-for="email"></span>
        </div>
        <div class="field">
          <label for="phone">Phone</label>
          <input id="phone" name="phone" type="tel" value="${esc(e.phone)}">
          <span class="error" data-error-for="phone"></span>
        </div>
        <div class="field">
          <label for="department_id">Department *</label>
          <select id="department_id" name="department_id" required>
            <option value="">Select&hellip;</option>
            ${departments.map((d) => `<option value="${d.id}" ${d.id === e.department_id ? 'selected' : ''}>${esc(d.name)}</option>`).join('')}
          </select>
          <span class="error" data-error-for="department_id"></span>
        </div>
        <div class="field">
          <label for="job_title">Job title</label>
          <input id="job_title" name="job_title" maxlength="100" value="${esc(e.job_title)}">
          <span class="error" data-error-for="job_title"></span>
        </div>
        <div class="field">
          <label for="employment_type">Employment type *</label>
          <select id="employment_type" name="employment_type">
            <option value="salaried" ${e.employment_type === 'salaried' ? 'selected' : ''}>Salaried (monthly)</option>
            <option value="hourly" ${e.employment_type === 'hourly' ? 'selected' : ''}>Hourly</option>
          </select>
        </div>
        <div class="field" id="pay-field">
          <label for="pay_amount" id="pay-label"></label>
          <input id="pay_amount" name="pay_amount" type="number" min="0" step="0.01"
                 value="${esc(e.employment_type === 'hourly' ? e.hourly_rate : e.annual_salary)}" required>
          <span class="error" data-error-for="pay_amount"></span>
        </div>
        <div class="field">
          <label for="hire_date">Hire date *</label>
          <input id="hire_date" name="hire_date" type="date" value="${esc(e.hire_date)}" required>
          <span class="error" data-error-for="hire_date"></span>
        </div>
        <div class="field checkbox">
          <input id="pension_opt_in" name="pension_opt_in" type="checkbox" ${e.pension_opt_in ? 'checked' : ''}>
          <label for="pension_opt_in">Pension scheme (3% of gross)</label>
        </div>
        <div class="form-actions">
          <a href="${editing ? `#/employees/${e.id}` : '#/employees'}"><button type="button" class="secondary">Cancel</button></a>
          <button type="submit" id="save-employee">${editing ? 'Save changes' : 'Create employee'}</button>
        </div>
      </form>
    </div>`;

  const form = app.querySelector('#employee-form');
  const errorBox = app.querySelector('#form-error');
  const typeSelect = form.elements.employment_type;
  const updatePayLabel = () => {
    app.querySelector('#pay-label').textContent =
      typeSelect.value === 'hourly' ? 'Hourly rate (USD) *' : 'Annual salary (USD) *';
  };
  typeSelect.addEventListener('change', updatePayLabel);
  updatePayLabel();

  form.addEventListener('submit', async (ev) => {
    ev.preventDefault();
    clearFieldErrors(form);
    errorBox.hidden = true;
    const f = form.elements;

    const values = {
      first_name: f.first_name.value.trim(),
      last_name: f.last_name.value.trim(),
      email: f.email.value.trim(),
      phone: f.phone.value.trim() || null,
      department_id: f.department_id.value ? Number(f.department_id.value) : null,
      job_title: f.job_title.value.trim() || null,
      employment_type: f.employment_type.value,
      hire_date: f.hire_date.value,
      pension_opt_in: f.pension_opt_in.checked,
    };
    const amount = Number(f.pay_amount.value);

    const errors = {};
    if (!values.first_name) errors.first_name = 'First name is required';
    if (!values.last_name) errors.last_name = 'Last name is required';
    if (!values.email) errors.email = 'Email is required';
    else if (!EMAIL_RE.test(values.email)) errors.email = 'Enter a valid email address';
    if (!values.department_id) errors.department_id = 'Select a department';
    if (!f.pay_amount.value || !(amount > 0)) errors.pay_amount = 'Must be greater than 0';
    if (!values.hire_date) errors.hire_date = 'Hire date is required';

    Object.entries(errors).forEach(([k, msg]) => setFieldError(form, k, msg));
    if (Object.keys(errors).length) {
      form.elements[Object.keys(errors)[0]].focus();
      return;
    }

    if (values.employment_type === 'hourly') {
      values.hourly_rate = amount;
      values.annual_salary = null;
    } else {
      values.annual_salary = amount;
      values.hourly_rate = null;
    }

    try {
      let saved;
      if (editing) {
        [saved] = await api.update('/employees', { id: `eq.${e.id}` }, values);
      } else {
        [saved] = await api.insert('/employees', values);
      }
      toast(editing ? 'Employee updated' : 'Employee created');
      navigate(`/employees/${saved.id}`);
    } catch (err) {
      if (/email/i.test(err.message)) setFieldError(form, 'email', err.message);
      else if (/hire date/i.test(err.message)) setFieldError(form, 'hire_date', err.message);
      errorBox.textContent = err.message;
      errorBox.hidden = false;
    }
  });
}
