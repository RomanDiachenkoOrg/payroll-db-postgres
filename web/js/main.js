import { route, resolve, navigate } from './router.js';
import { currentUser, clearSession } from './session.js';
import { esc, showError } from './ui.js';

import { renderLogin } from './views/login.js';
import { renderDashboard } from './views/dashboard.js';
import { renderEmployees } from './views/employees.js';
import { renderEmployeeForm } from './views/employee-form.js';
import { renderEmployeeDetail } from './views/employee-detail.js';
import { renderDepartments } from './views/departments.js';
import { renderTimesheets } from './views/timesheets.js';
import { renderTimesheetEditor } from './views/timesheet-editor.js';
import { renderPayRuns } from './views/payruns.js';
import { renderPayRunDetail } from './views/payrun-detail.js';
import { renderPayslip } from './views/payslip.js';
import { renderMyPayslips } from './views/my-payslips.js';
import { renderReports } from './views/reports.js';
import { renderSettings } from './views/settings.js';
import { renderAudit } from './views/audit.js';

const ALL = ['admin', 'manager', 'employee'];
const STAFF = ['admin', 'manager'];

route('/login', renderLogin, { public: true });
route('/dashboard', renderDashboard, { roles: ALL });
route('/employees', renderEmployees, { roles: STAFF });
route('/employees/new', renderEmployeeForm, { roles: ['admin'] });
route('/employees/:id/edit', renderEmployeeForm, { roles: ['admin'] });
route('/employees/:id', renderEmployeeDetail, { roles: ALL });
route('/departments', renderDepartments, { roles: ['admin'] });
route('/timesheets', renderTimesheets, { roles: ALL });
route('/timesheets/new', renderTimesheetEditor, { roles: ALL });
route('/timesheets/:id', renderTimesheetEditor, { roles: ALL });
route('/payruns', renderPayRuns, { roles: STAFF });
route('/payruns/:id', renderPayRunDetail, { roles: STAFF });
route('/payslips', renderMyPayslips, { roles: ALL });
route('/payslips/:id', renderPayslip, { roles: ALL });
route('/reports', renderReports, { roles: STAFF });
route('/settings', renderSettings, { roles: ['admin'] });
route('/audit', renderAudit, { roles: ['admin'] });

const MENU = [
  { href: '#/dashboard', label: 'Dashboard', roles: ALL },
  { href: '#/employees', label: 'Employees', roles: STAFF },
  { href: '#/my-profile', label: 'My profile', roles: ['employee'] },
  { href: '#/departments', label: 'Departments', roles: ['admin'] },
  { href: '#/timesheets', label: 'Timesheets', roles: ALL },
  { href: '#/payruns', label: 'Pay runs', roles: STAFF },
  { href: '#/payslips', label: 'Payslips', roles: ALL },
  { href: '#/reports', label: 'Reports', roles: STAFF },
  { href: '#/settings', label: 'Settings', roles: ['admin'] },
  { href: '#/audit', label: 'Audit log', roles: ['admin'] },
];

function renderChrome(user, path) {
  const topbar = document.getElementById('topbar');
  if (!user) {
    topbar.hidden = true;
    return;
  }
  topbar.hidden = false;
  document.getElementById('current-user').textContent = `${user.name} (${user.role})`;
  document.getElementById('main-nav').innerHTML = MENU
    .filter((m) => m.roles.includes(user.role))
    .map((m) => {
      const active = path.startsWith(m.href.slice(1)) ? 'active' : '';
      return `<a href="${m.href}" class="${active}">${esc(m.label)}</a>`;
    })
    .join('');
}

async function render() {
  const app = document.getElementById('app');
  const user = currentUser();

  if (window.location.hash === '#/my-profile' && user?.employee_id) {
    navigate(`/employees/${user.employee_id}`);
    return;
  }

  const match = resolve(window.location.hash);
  if (!match) {
    navigate(user ? '/dashboard' : '/login');
    return;
  }
  if (!match.isPublic && !user) {
    navigate('/login');
    return;
  }
  if (match.isPublic && user) {
    navigate('/dashboard');
    return;
  }

  renderChrome(user, match.path);

  if (match.roles && !match.roles.includes(user.role)) {
    app.innerHTML = '<h1>Not allowed</h1><p>You do not have access to this page.</p>';
    return;
  }

  app.innerHTML = '<p class="muted">Loading&hellip;</p>';
  try {
    await match.handler(app, match.params, match.query);
  } catch (err) {
    console.error(err);
    app.innerHTML = '';
    showError(app, err);
  }
  app.focus();
}

document.getElementById('logout-button').addEventListener('click', () => {
  clearSession();
  navigate('/login');
});

window.addEventListener('hashchange', render);
render();
