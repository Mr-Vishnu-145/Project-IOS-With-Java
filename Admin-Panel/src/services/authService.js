import api, { clearSession, getStoredToken, storeSession } from './api';

export async function loginAdmin(email, password) {
  const { data } = await api.post('/auth/login', { email, password });
  if (data?.user?.role !== 'ADMIN') {
    clearSession();
    const deniedError = new Error('Access denied: Administrator privileges are required to sign in here.');
    deniedError.code = 'NOT_ADMIN';
    throw deniedError;
  }
  storeSession(data.accessToken, data.user);
  return data;
}

export async function fetchCurrentUser() {
  const token = getStoredToken();
  if (!token) return null;
  const { data } = await api.get('/auth/me');
  if (data?.role !== 'ADMIN') {
    clearSession();
    const deniedError = new Error('Administrator privileges are required.');
    deniedError.code = 'NOT_ADMIN';
    throw deniedError;
  }
  storeSession(token, data);
  return data;
}

export async function logoutAdmin() {
  try {
    if (getStoredToken()) {
      await api.post('/auth/logout');
    }
  } finally {
    clearSession();
  }
}
