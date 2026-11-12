// Session handling: the JWT returned by api.login is kept in sessionStorage.
const TOKEN_KEY = 'payroll.token';
const USER_KEY = 'payroll.user';

export function getToken() {
  const token = sessionStorage.getItem(TOKEN_KEY);
  if (!token) return null;
  const claims = decode(token);
  if (claims && claims.exp && claims.exp * 1000 < Date.now()) {
    clearSession();
    return null;
  }
  return token;
}

export function saveSession(token, user) {
  sessionStorage.setItem(TOKEN_KEY, token);
  sessionStorage.setItem(USER_KEY, JSON.stringify(user));
}

export function clearSession() {
  sessionStorage.removeItem(TOKEN_KEY);
  sessionStorage.removeItem(USER_KEY);
}

export function currentUser() {
  if (!getToken()) return null;
  try {
    return JSON.parse(sessionStorage.getItem(USER_KEY));
  } catch {
    return null;
  }
}

export const isAdmin = () => currentUser()?.role === 'admin';
export const isManager = () => currentUser()?.role === 'manager';
export const isEmployee = () => currentUser()?.role === 'employee';
export const hasRole = (...roles) => roles.includes(currentUser()?.role);

function decode(token) {
  try {
    const payload = token.split('.')[1].replace(/-/g, '+').replace(/_/g, '/');
    return JSON.parse(atob(payload));
  } catch {
    return null;
  }
}
