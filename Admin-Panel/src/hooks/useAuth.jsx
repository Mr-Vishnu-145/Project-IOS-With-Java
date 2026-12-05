import { createContext, useCallback, useContext, useEffect, useState } from 'react';
import { useNavigate } from 'react-router-dom';
import { clearSession, getStoredToken, getStoredUser } from '../services/api';
import { fetchCurrentUser, loginAdmin, logoutAdmin } from '../services/authService';

const AuthContext = createContext(null);

export function AuthProvider({ children }) {
  const [user, setUser] = useState(() => getStoredUser());
  const [initializing, setInitializing] = useState(() => Boolean(getStoredToken()));
  const navigate = useNavigate();

  const verifySession = useCallback(async () => {
    const token = getStoredToken();
    if (!token) {
      setUser(null);
      setInitializing(false);
      return;
    }
    try {
      const verifiedUser = await fetchCurrentUser();
      setUser(verifiedUser);
    } catch (err) {
      clearSession();
      setUser(null);
      if (err?.code === 'NOT_ADMIN') {
        navigate('/access-denied', { replace: true });
      }
    } finally {
      setInitializing(false);
    }
  }, [navigate]);

  useEffect(() => {
    verifySession();
  }, [verifySession]);

  useEffect(() => {
    const handleExpired = () => {
      setUser(null);
      navigate('/login?expired=1', { replace: true });
    };
    const handleDenied = () => {
      navigate('/access-denied', { replace: true });
    };
    window.addEventListener('admin-session-expired', handleExpired);
    window.addEventListener('admin-access-denied', handleDenied);
    return () => {
      window.removeEventListener('admin-session-expired', handleExpired);
      window.removeEventListener('admin-access-denied', handleDenied);
    };
  }, [navigate]);

  const login = async (email, password) => {
    const data = await loginAdmin(email, password);
    setUser(data.user);
    return data.user;
  };

  const logout = async () => {
    await logoutAdmin();
    setUser(null);
    navigate('/login', { replace: true });
  };

  return (
    <AuthContext.Provider value={{ user, initializing, login, logout }}>
      {children}
    </AuthContext.Provider>
  );
}

export function useAuth() {
  const ctx = useContext(AuthContext);
  if (!ctx) {
    throw new Error('useAuth must be used inside AuthProvider');
  }
  return ctx;
}
