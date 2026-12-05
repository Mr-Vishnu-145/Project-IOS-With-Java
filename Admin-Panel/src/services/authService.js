import api, {
  clearJwtSession,
  getStoredAccessToken,
  getStoredRefreshToken,
  storeJwtSession,
} from './api';

export async function loginAdmin(email, password) {
  clearJwtSession();
  const { data } = await api.post('/auth/login', { email, password });

  if (data?.user?.role !== 'ADMIN' || !data?.accessToken) {
    if (data?.accessToken) {
      try {
        await api.post(
          '/auth/logout',
          { refreshToken: data.refreshToken },
          {
            headers: { Authorization: `Bearer ${data.accessToken}` },
            skipExpiredEvent: true,
          }
        );
      } catch {
        // Best-effort revocation of non-admin token
      }
    }
    clearJwtSession();
    const deniedError = new Error('Access denied: Administrator privileges are required to sign in here.');
    deniedError.code = 'NOT_ADMIN';
    throw deniedError;
  }

  storeJwtSession(data.accessToken, data.refreshToken, data.user);
  return data;
}

export async function fetchCurrentUser() {
  const accessToken = getStoredAccessToken();
  const refreshToken = getStoredRefreshToken();
  if (!accessToken && !refreshToken) {
    return null;
  }

  try {
    const { data } = await api.get('/auth/me', { skipExpiredEvent: true });
    if (data?.role !== 'ADMIN') {
      await logoutAdmin();
      const deniedError = new Error('Administrator privileges are required.');
      deniedError.code = 'NOT_ADMIN';
      throw deniedError;
    }
    storeJwtSession(accessToken, refreshToken, data);
    return data;
  } catch (err) {
    if (err?.code === 'NOT_ADMIN') {
      throw err;
    }
    if (err?.response?.status === 401 && refreshToken) {
      try {
        const { data: refreshed } = await api.post(
          '/auth/refresh',
          { refreshToken },
          { skipExpiredEvent: true }
        );
        if (refreshed?.user?.role !== 'ADMIN' || !refreshed?.accessToken) {
          clearJwtSession();
          const deniedError = new Error('Administrator privileges are required.');
          deniedError.code = 'NOT_ADMIN';
          throw deniedError;
        }
        storeJwtSession(refreshed.accessToken, refreshed.refreshToken, refreshed.user);
        return refreshed.user;
      } catch (innerErr) {
        clearJwtSession();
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
  const accessToken = getStoredAccessToken();
  const refreshToken = getStoredRefreshToken();
  try {
    if (accessToken) {
      await api.post(
        '/auth/logout',
        refreshToken ? { refreshToken } : {},
        {
          headers: { Authorization: `Bearer ${accessToken}` },
          skipExpiredEvent: true,
        }
      );
    }
  } catch {
    // Ignore network/401 failures when wiping expired session
  } finally {
    clearJwtSession();
  }
}
