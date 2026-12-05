import axios from 'axios';

const LEGACY_TOKEN_KEY = 'calmpulse_admin_token';
const LEGACY_USER_KEY = 'calmpulse_admin_user';

const baseURL = import.meta.env.VITE_API_BASE_URL || '/api';

const api = axios.create({
  baseURL,
  timeout: 15000,
  withCredentials: true,
  headers: {
    'Content-Type': 'application/json',
  },
});

let refreshPromise = null;

export function clearLegacyStorage() {
  if (typeof window !== 'undefined' && window.localStorage) {
    window.localStorage.removeItem(LEGACY_TOKEN_KEY);
    window.localStorage.removeItem(LEGACY_USER_KEY);
  }
}

export function readCookie(name) {
  if (typeof document === 'undefined') return null;
  const cookies = document.cookie ? document.cookie.split('; ') : [];
  for (const cookie of cookies) {
    const idx = cookie.indexOf('=');
    if (idx === -1) continue;
    const key = decodeURIComponent(cookie.slice(0, idx));
    if (key === name) {
      return decodeURIComponent(cookie.slice(idx + 1));
    }
  }
  return null;
}

export function extractErrorMessage(error, fallback = 'An unexpected error occurred.') {
  if (!error) return fallback;
  if (error.response?.data?.message) {
    return error.response.data.message;
  }
  if (error.response?.data?.error) {
    return error.response.data.error;
  }
  if (error.code === 'ECONNABORTED') {
    return 'Request timed out. Please verify the backend server is reachable.';
  }
  if (!error.response) {
    return 'Cannot reach the Spring Boot backend. Check that it is running on port 8080.';
  }
  return error.message || fallback;
}

api.interceptors.request.use((config) => {
  const method = (config.method || 'get').toUpperCase();
  if (!['GET', 'HEAD', 'OPTIONS'].includes(method)) {
    const xsrf = readCookie('XSRF-TOKEN');
    if (xsrf) {
      config.headers['X-XSRF-TOKEN'] = xsrf;
    }
  }
  return config;
});

api.interceptors.response.use(
  (response) => response,
  async (error) => {
    const status = error.response?.status;
    const originalConfig = error.config || {};
    const requestUrl = originalConfig.url || '';
    const isAuthEndpoint =
      requestUrl.includes('/auth/login') ||
      requestUrl.includes('/auth/refresh') ||
      requestUrl.includes('/auth/me');

    if (status === 401 && !isAuthEndpoint && !originalConfig._retried) {
      originalConfig._retried = true;
      try {
        if (!refreshPromise) {
          refreshPromise = api.post('/auth/refresh', {}).finally(() => {
            refreshPromise = null;
          });
        }
        await refreshPromise;
        return api(originalConfig);
      } catch (refreshErr) {
        clearLegacyStorage();
        window.dispatchEvent(new CustomEvent('admin-session-expired'));
        return Promise.reject(refreshErr);
      }
    }

    if (status === 401 && !requestUrl.includes('/auth/login') && !originalConfig.skipExpiredEvent) {
      clearLegacyStorage();
      window.dispatchEvent(new CustomEvent('admin-session-expired'));
    } else if (
      status === 403 &&
      !requestUrl.includes('/auth/login') &&
      !requestUrl.includes('/admin/audit-logs')
    ) {
      window.dispatchEvent(new CustomEvent('admin-access-denied'));
    }

    return Promise.reject(error);
  }
);

clearLegacyStorage();

export default api;
