// Thin wrapper around the PostgREST API (proxied by nginx under /api).
import { getToken, clearSession } from './session.js';

const BASE = '/api';

export class ApiError extends Error {
  constructor(status, body) {
    super(friendlyMessage(status, body));
    this.status = status;
    this.code = body && body.code;
    this.details = body && body.details;
    this.hint = body && body.hint;
  }
}

const CONSTRAINT_MESSAGES = {
  employee_email_key: 'An employee with this email already exists.',
  employee_email_chk: 'Email address is not valid.',
  employee_pay_basis_chk: 'Salary or hourly rate must be greater than zero.',
  department_code_key: 'A department with this code already exists.',
  department_name_key: 'A department with this name already exists.',
  department_code_chk: 'Department code must be 2-10 capital letters.',
  tax_bracket_upper_chk: 'Upper bound must be greater than the lower bound.',
  tax_bracket_rate_chk: 'Rate must be between 0 and 1.',
};

function friendlyMessage(status, body) {
  if (!body) return `Request failed (${status})`;
  const msg = body.message || '';
  for (const [constraint, text] of Object.entries(CONSTRAINT_MESSAGES)) {
    if (msg.includes(constraint)) return text;
  }
  if (body.code === '42501') return 'You do not have permission to do that.';
  if (status === 401) return 'Your session has expired. Please log in again.';
  return msg || `Request failed (${status})`;
}

async function request(path, { method = 'GET', body, query, count = false, single = false, range } = {}) {
  const headers = { Accept: single ? 'application/vnd.pgrst.object+json' : 'application/json' };
  const token = getToken();
  if (token) headers.Authorization = `Bearer ${token}`;
  if (body !== undefined) headers['Content-Type'] = 'application/json';

  const prefer = [];
  if (count) prefer.push('count=exact');
  if (method === 'POST' || method === 'PATCH') prefer.push('return=representation');
  if (prefer.length) headers.Prefer = prefer.join(',');
  if (range) {
    headers['Range-Unit'] = 'items';
    headers.Range = `${range[0]}-${range[1]}`;
  }

  let url = BASE + path;
  if (query) {
    const qs = query instanceof URLSearchParams ? query : new URLSearchParams(query);
    if ([...qs.keys()].length) url += (url.includes('?') ? '&' : '?') + qs.toString();
  }

  const res = await fetch(url, { method, headers, body: body !== undefined ? JSON.stringify(body) : undefined });
  const text = await res.text();
  const data = text ? JSON.parse(text) : null;

  if (!res.ok) {
    if (res.status === 401 && token) {
      clearSession();
      window.location.hash = '#/login';
    }
    throw new ApiError(res.status, data);
  }

  let total = null;
  const contentRange = res.headers.get('Content-Range');
  if (contentRange && contentRange.includes('/')) {
    const t = contentRange.split('/')[1];
    total = t === '*' ? null : Number(t);
  }
  return count ? { data, total } : data;
}

export const api = {
  get: (path, opts) => request(path, opts),
  list: (path, query, opts = {}) => request(path, { ...opts, query }),
  one: (path, query) => request(path, { query, single: true }),
  insert: (path, body) => request(path, { method: 'POST', body }),
  update: (path, query, body) => request(path, { method: 'PATCH', query, body }),
  remove: (path, query) => request(path, { method: 'DELETE', query }),
  rpc: (fn, args = {}) => request(`/rpc/${fn}`, { method: 'POST', body: args }),
  rpcGet: (fn, args = {}) => request(`/rpc/${fn}`, { query: args }),
};
