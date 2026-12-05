import axios from 'axios';

const TOKEN_STORAGE_KEY = 'calmpulse_admin_token';
const USER_STORAGE_KEY = 'calmpulse_admin_user';

const baseURL = import.meta.env.VITE_API_BASE_URL || '/api';

const api = axios.create({
  baseURL,
  timeout: 15000,
  headers: {
    'Content-Type': 'application/json',
  },
});

export function getStoredToken() {
  return localStorage.getItem(TOKEN_STORAGE_KEY);
}

export function getStoredUser() {
  try {
    const raw = localStorage.getItem(USER_STORAGE_KEY);
    return raw ? JSON.parse(raw) : null;
  } catch {
    return null;
  }
}

export function storeSession(accessToken, user) {
  localStorage.setItem(TOKEN_STORAGE_KEY, accessToken);
  localStorage.setItem(USER_STORAGE_KEY, JSON.stringify(user));
}

export function clearSession() {
  localStorage.removeItem(TOKEN_STORAGE_KEY);
  localStorage.removeItem(USER_STORAGE_KEY);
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
  const token = getStoredToken();
  if (token) {
    config.headers.Authorization = `Bearer ${token}`;
  }
  return config;
});

api.interceptors.response.use(
  (response) => response,
  (error) => {
    const status = error.response?.status;
    const requestUrl = error.config?.url || '';
    const isAuthAttempt = requestUrl.includes('/auth/login');

    if (status === 401 && !isAuthAttempt) {
      clearSession();
      window.dispatchEvent(new CustomEvent('admin-session-expired'));
    } else if (status === 403 && !isAuthAttempt && !requestUrl.includes('/admin/audit-logs')) {
      window.dispatchEvent(new CustomEvent('admin-access-denied'));
    }

    return Promise.reject(error);
  }
);

export default api;
