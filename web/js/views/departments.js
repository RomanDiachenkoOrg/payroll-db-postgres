import { api } from '../api.js';
import { esc, toast, confirmDialog, showError, setFieldError, clearFieldErrors } from '../ui.js';

export async function renderDepartments(app) {
  const departments = await api.list('/departments', { order: 'name' });

  app.innerHTML = `
    <h1>Departments</h1>
    <div class="panel">
      <table id="departments-table">
        <thead><tr><th>Code</th><th>Name</th><th>Cost center</th><th class="num">Active employees</th><th></th></tr></thead>
        <tbody>
          ${departments.map((d) => `
            <tr data-id="${d.id}">
              <td>${esc(d.code)}</td><td>${esc(d.name)}</td><td>${esc(d.cost_center)}</td>
              <td class="num">${d.active_employees}</td>
              <td>
                <button type="button" class="small secondary" data-edit="${d.id}">Edit</button>
                <button type="button" class="small danger" data-delete="${d.id}" data-name="${esc(d.name)}">Delete</button>
              </td>
            </tr>`).join('')}
        </tbody>
      </table>
    </div>
    <div class="panel">
      <h2 id="department-form-title">Add department</h2>
      <form id="department-form" class="grid" novalidate>
        <input type="hidden" name="id">
        <div class="field">
          <label for="dept-code">Code *</label>
          <input id="dept-code" name="code" maxlength="10" required>
          <span class="error" data-error-for="code"></span>
        </div>
        <div class="field">
          <label for="dept-name">Name *</label>
          <input id="dept-name" name="name" maxlength="100" required>
          <span class="error" data-error-for="name"></span>
        </div>
        <div class="field">
          <label for="dept-cc">Cost center</label>
          <input id="dept-cc" name="cost_center" maxlength="20">
        </div>
        <div class="form-actions">
          <button type="reset" class="secondary">Clear</button>
          <button type="submit" id="save-department">Save</button>
        </div>
      </form>
    </div>`;

  const form = app.querySelector('#department-form');
  const reload = () => window.dispatchEvent(new HashChangeEvent('hashchange'));

  form.addEventListener('reset', () => {
    app.querySelector('#department-form-title').textContent = 'Add department';
    form.elements.id.value = '';
    clearFieldErrors(form);
  });

  app.querySelectorAll('[data-edit]').forEach((b) => b.addEventListener('click', () => {
    const d = departments.find((x) => x.id === Number(b.dataset.edit));
    form.elements.id.value = d.id;
    form.elements.code.value = d.code;
    form.elements.name.value = d.name;
    form.elements.cost_center.value = d.cost_center || '';
    app.querySelector('#department-form-title').textContent = `Edit ${d.name}`;
    form.elements.code.focus();
  }));

  app.querySelectorAll('[data-delete]').forEach((b) => b.addEventListener('click', async () => {
    if (!(await confirmDialog(`Delete department ${b.dataset.name}?`, { okLabel: 'Delete' }))) return;
    try {
      await api.rpc('delete_department', { id: Number(b.dataset.delete) });
      toast('Department deleted');
      reload();
    } catch (err) {
      showError(app, err);
    }
  }));

  form.addEventListener('submit', async (e) => {
    e.preventDefault();
    clearFieldErrors(form);
    const f = form.elements;
    const values = {
      code: f.code.value.trim().toUpperCase(),
      name: f.name.value.trim(),
      cost_center: f.cost_center.value.trim() || null,
    };
    let ok = true;
    if (!values.code) { setFieldError(form, 'code', 'Code is required'); ok = false; }
    else if (!/^[A-Z]{2,10}$/.test(values.code)) { setFieldError(form, 'code', '2-10 letters'); ok = false; }
    if (!values.name) { setFieldError(form, 'name', 'Name is required'); ok = false; }
    if (!ok) return;

    try {
      if (f.id.value) await api.update('/departments', { id: `eq.${f.id.value}` }, values);
      else await api.insert('/departments', values);
      toast('Department saved');
      reload();
    } catch (err) {
      showError(form.parentElement, err);
    }
  });
}
