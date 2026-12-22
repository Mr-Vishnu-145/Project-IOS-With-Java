import axios from 'axios';

const ACCESS_TOKEN_KEY = 'calmpulse_admin_access_token';
const REFRESH_TOKEN_KEY = 'calmpulse_admin_refresh_token';
const USER_KEY = 'calmpulse_admin_user';
const LEGACY_LOCAL_KEYS = ['calmpulse_admin_token', 'calmpulse_admin_user'];

const configuredBaseURL = (import.meta.env.VITE_API_BASE_URL || '').trim();
const baseURL = configuredBaseURL || '/api';

const api = axios.create({
  baseURL,
  timeout: 45000,
  headers: {
    'Content-Type': 'application/json',
  },
});

let refreshPromise = null;

export function clearLegacyStorage() {
  if (typeof window !== 'undefined' && window.localStorage) {
    LEGACY_LOCAL_KEYS.forEach((key) => window.localStorage.removeItem(key));
  }
}

export function getStoredAccessToken() {
  if (typeof window === 'undefined' || !window.sessionStorage) return null;
  return window.sessionStorage.getItem(ACCESS_TOKEN_KEY);
}

export function getStoredRefreshToken() {
  if (typeof window === 'undefined' || !window.sessionStorage) return null;
  return window.sessionStorage.getItem(REFRESH_TOKEN_KEY);
}

export function getStoredUser() {
  try {
    if (typeof window === 'undefined' || !window.sessionStorage) return null;
    const raw = window.sessionStorage.getItem(USER_KEY);
    return raw ? JSON.parse(raw) : null;
  } catch {
    return null;
  }
}

export function storeJwtSession(accessToken, refreshToken, user) {
  clearLegacyStorage();
  if (typeof window === 'undefined' || !window.sessionStorage) return;
  if (accessToken) {
    window.sessionStorage.setItem(ACCESS_TOKEN_KEY, accessToken);
  }
  if (refreshToken) {
    window.sessionStorage.setItem(REFRESH_TOKEN_KEY, refreshToken);
  } else {
    window.sessionStorage.removeItem(REFRESH_TOKEN_KEY);
  }
  if (user) {
    window.sessionStorage.setItem(USER_KEY, JSON.stringify(user));
  }
}

export function clearJwtSession() {
  clearLegacyStorage();
  if (typeof window === 'undefined' || !window.sessionStorage) return;
  window.sessionStorage.removeItem(ACCESS_TOKEN_KEY);
  window.sessionStorage.removeItem(REFRESH_TOKEN_KEY);
  window.sessionStorage.removeItem(USER_KEY);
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
    return 'Request timed out. The Render backend may be waking up from sleep — please wait a moment and try again.';
  }
  if (!error.response) {
    return 'Cannot reach the backend server. Check that the Render API is online and CORS is configured for this origin.';
  }
  return error.message || fallback;
}

api.interceptors.request.use((config) => {
  if (import.meta.env.PROD && (!configuredBaseURL || configuredBaseURL.startsWith('/'))) {
    return Promise.reject(
      new Error('Admin Panel API URL is not configured. Set VITE_API_BASE_URL on Vercel and redeploy.')
    );
  }
  const token = getStoredAccessToken();
  if (token) {
    config.headers = config.headers || {};
    if (!config.headers.Authorization) {
      config.headers.Authorization = `Bearer ${token}`;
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
      const refreshToken = getStoredRefreshToken();
      if (refreshToken) {
        originalConfig._retried = true;
        try {
          if (!refreshPromise) {
            refreshPromise = api
              .post('/auth/refresh', { refreshToken }, { skipExpiredEvent: true })
              .then((res) => {
                const payload = res.data;
                if (!payload?.accessToken || payload?.user?.role !== 'ADMIN') {
                  throw new Error('Refresh returned unauthorized role or missing token.');
                }
                storeJwtSession(payload.accessToken, payload.refreshToken, payload.user);
                return payload.accessToken;
              })
              .finally(() => {
                refreshPromise = null;
              });
          }
          const nextToken = await refreshPromise;
          originalConfig.headers = {
            ...(originalConfig.headers || {}),
            Authorization: `Bearer ${nextToken}`,
          };
          return api(originalConfig);
        } catch (refreshErr) {
          clearJwtSession();
          window.dispatchEvent(new CustomEvent('admin-session-expired'));
          return Promise.reject(refreshErr);
        }
      }
    }

    if (status === 401 && !requestUrl.includes('/auth/login') && !originalConfig.skipExpiredEvent) {
      clearJwtSession();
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
