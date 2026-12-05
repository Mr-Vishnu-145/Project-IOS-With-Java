import { createContext, useContext, useEffect, useRef, useState } from 'react';
import { useNavigate } from 'react-router-dom';
import { clearJwtSession, getStoredAccessToken, getStoredUser } from '../services/api';
import { fetchCurrentUser, loginAdmin, logoutAdmin } from '../services/authService';

const AuthContext = createContext(null);

export function AuthProvider({ children }) {
  const [user, setUser] = useState(() => (getStoredAccessToken() ? getStoredUser() : null));
  const [initializing, setInitializing] = useState(() => Boolean(getStoredAccessToken()));
  const navigate = useNavigate();
  const navigateRef = useRef(navigate);
  navigateRef.current = navigate;

  useEffect(() => {
    let active = true;
    (async () => {
      try {
        const verifiedUser = await fetchCurrentUser();
        if (active) {
          setUser(verifiedUser);
        }
      } catch (err) {
        clearJwtSession();
        if (active) {
          setUser(null);
          if (err?.code === 'NOT_ADMIN') {
            navigateRef.current('/access-denied', { replace: true });
          }
        }
      } finally {
        if (active) {
          setInitializing(false);
        }
      }
    })();
    return () => {
      active = false;
    };
  }, []);

  useEffect(() => {
    const handleExpired = () => {
      setUser(null);
      navigateRef.current('/login?expired=1', { replace: true });
    };
    const handleDenied = () => {
      navigateRef.current('/access-denied', { replace: true });
    };
    window.addEventListener('admin-session-expired', handleExpired);
    window.addEventListener('admin-access-denied', handleDenied);
    return () => {
      window.removeEventListener('admin-session-expired', handleExpired);
      window.removeEventListener('admin-access-denied', handleDenied);
    };
  }, []);

  const login = async (email, password) => {
    const data = await loginAdmin(email, password);
    setUser(data.user);
    return data.user;
  };

  const logout = async () => {
    await logoutAdmin();
    setUser(null);
    navigateRef.current('/login', { replace: true });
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
