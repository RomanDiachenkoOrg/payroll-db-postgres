import { api } from '../api.js';
import { saveSession } from '../session.js';
import { navigate } from '../router.js';
import { setFieldError, clearFieldErrors } from '../ui.js';

const EMAIL_RE = /^[^@\s]+@[^@\s]+\.[^@\s]+$/;

export async function renderLogin(app) {
  app.innerHTML = `
    <div class="login-wrap panel">
      <h1>Acme Payroll</h1>
      <div id="login-error" class="alert error" role="alert" hidden></div>
      <form id="login-form" novalidate>
        <div class="field">
          <label for="email">Email</label>
          <input id="email" name="email" type="email" autocomplete="username" required>
          <span class="error" data-error-for="email"></span>
        </div>
        <div class="field">
          <label for="password">Password</label>
          <input id="password" name="password" type="password" autocomplete="current-password" required>
          <span class="error" data-error-for="password"></span>
        </div>
        <button type="submit" id="login-submit">Sign in</button>
      </form>
      <details class="demo-accounts">
        <summary>Demo accounts</summary>
        <p>admin@acme.test, manager@acme.test, employee@acme.test &mdash; password <code>Passw0rd!</code></p>
      </details>
    </div>`;

  const form = app.querySelector('#login-form');
  const errorBox = app.querySelector('#login-error');
  form.elements.email.focus();

  form.addEventListener('submit', async (e) => {
    e.preventDefault();
    clearFieldErrors(form);
    errorBox.hidden = true;

    const email = form.elements.email.value.trim();
    const password = form.elements.password.value;
    let valid = true;
    if (!email) { setFieldError(form, 'email', 'Email is required'); valid = false; }
    else if (!EMAIL_RE.test(email)) { setFieldError(form, 'email', 'Enter a valid email address'); valid = false; }
    if (!password) { setFieldError(form, 'password', 'Password is required'); valid = false; }
    if (!valid) return;

    const button = form.querySelector('button');
    button.disabled = true;
    try {
      const result = await api.rpc('login', { email, password });
      saveSession(result.token, result.user);
      navigate('/dashboard');
    } catch (err) {
      errorBox.textContent = err.status === 403 ? 'Invalid email or password.' : err.message;
      errorBox.hidden = false;
      form.elements.password.value = '';
      form.elements.password.focus();
    } finally {
      button.disabled = false;
    }
  });
}
