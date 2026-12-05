import api, { clearLegacyStorage } from './api';

export async function loginAdmin(email, password) {
  clearLegacyStorage();
  const { data } = await api.post('/auth/login', {
    email,
    password,
    useHttpOnlyCookie: true,
  });
  if (data?.user?.role !== 'ADMIN') {
    await logoutAdmin();
    const deniedError = new Error('Access denied: Administrator privileges are required to sign in here.');
    deniedError.code = 'NOT_ADMIN';
    throw deniedError;
  }
  return data;
}

export async function fetchCurrentUser() {
  try {
    const { data } = await api.get('/auth/me', { skipExpiredEvent: true });
    if (data?.role !== 'ADMIN') {
      await logoutAdmin();
      const deniedError = new Error('Administrator privileges are required.');
      deniedError.code = 'NOT_ADMIN';
      throw deniedError;
    }
    return data;
  } catch (err) {
    if (err?.response?.status === 401) {
      // Try one silent HttpOnly refresh before giving up
      try {
        await api.post('/auth/refresh', {}, { skipExpiredEvent: true });
        const { data } = await api.get('/auth/me', { skipExpiredEvent: true });
        if (data?.role !== 'ADMIN') {
          await logoutAdmin();
          const deniedError = new Error('Administrator privileges are required.');
          deniedError.code = 'NOT_ADMIN';
          throw deniedError;
        }
        return data;
      } catch (innerErr) {
        if (innerErr?.code === 'NOT_ADMIN') {
          throw innerErr;
        }
        return null;
      }
    }
    throw err;
  }
}

export async function logoutAdmin() {
  try {
    await api.post('/auth/logout', {}, { skipExpiredEvent: true });
  } catch {
    // Ignore errors when clearing already-expired server cookies
  } finally {
    clearLegacyStorage();
  }
}
