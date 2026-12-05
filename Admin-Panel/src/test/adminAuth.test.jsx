import { describe, expect, it, vi, beforeEach } from 'vitest';
import { render, screen, fireEvent, waitFor } from '@testing-library/react';
import { MemoryRouter, Route, Routes } from 'react-router-dom';
import api, { clearJwtSession, getStoredAccessToken, storeJwtSession } from '../services/api';
import { loginAdmin, logoutAdmin } from '../services/authService';
import { createPrompt, updateUserStatus } from '../services/adminService';
import { AuthProvider } from '../hooks/useAuth';
import ProtectedAdminRoute from '../components/ProtectedAdminRoute';
import Login from '../pages/Login';
import AccessDenied from '../pages/AccessDenied';

vi.mock('../services/api', async (importOriginal) => {
  const actual = await importOriginal();
  return {
    ...actual,
    default: {
      get: vi.fn(),
      post: vi.fn(),
      put: vi.fn(),
      patch: vi.fn(),
      delete: vi.fn(),
      interceptors: actual.default.interceptors,
    },
  };
});

describe('Admin Panel JWT Authentication & Authorization', () => {
  beforeEach(() => {
    vi.clearAllMocks();
    window.localStorage.clear();
    window.sessionStorage.clear();
    clearJwtSession();
  });

  it('stores JWT and refresh tokens in sessionStorage (never localStorage) on ADMIN login', async () => {
    api.post.mockResolvedValueOnce({
      data: {
        accessToken: 'jwt-admin-token',
        refreshToken: 'refresh-admin-token',
        tokenType: 'Bearer',
        user: { id: 'adm-1', email: 'admin@test.com', displayName: 'Admin', role: 'ADMIN' },
      },
    });

    const result = await loginAdmin('admin@test.com', 'StrongAdmin123!');
    expect(api.post).toHaveBeenCalledWith('/auth/login', {
      email: 'admin@test.com',
      password: 'StrongAdmin123!',
    });
    expect(result.user.role).toBe('ADMIN');
    expect(getStoredAccessToken()).toBe('jwt-admin-token');
    expect(window.localStorage.getItem('calmpulse_admin_token')).toBeNull();
    expect(window.localStorage.getItem('calmpulse_admin_access_token')).toBeNull();
  });

  it('rejects non-admin accounts and revokes their JWT token via /auth/logout', async () => {
    api.post
      .mockResolvedValueOnce({
        data: {
          accessToken: 'jwt-user-token',
          refreshToken: 'refresh-user-token',
          tokenType: 'Bearer',
          user: { id: 'usr-1', email: 'user@test.com', displayName: 'User', role: 'USER' },
        },
      })
      .mockResolvedValueOnce({});

    await expect(loginAdmin('user@test.com', 'StrongUser123!')).rejects.toMatchObject({
      code: 'NOT_ADMIN',
    });
    expect(api.post).toHaveBeenCalledWith(
      '/auth/logout',
      { refreshToken: 'refresh-user-token' },
      { headers: { Authorization: 'Bearer jwt-user-token' }, skipExpiredEvent: true }
    );
    expect(getStoredAccessToken()).toBeNull();
  });

  it('redirects unauthenticated users to /login when accessing protected admin routes', async () => {
    render(
      <MemoryRouter initialEntries={['/dashboard']}>
        <AuthProvider>
          <Routes>
            <Route path="/login" element={<Login />} />
            <Route path="/access-denied" element={<AccessDenied />} />
            <Route
              path="/dashboard"
              element={
                <ProtectedAdminRoute>
                  <div>Admin Dashboard Secret View</div>
                </ProtectedAdminRoute>
              }
            />
          </Routes>
        </AuthProvider>
      </MemoryRouter>
    );

    await waitFor(() => {
      expect(screen.getByText(/CalmPulse Admin Portal/i)).toBeInTheDocument();
    });
    expect(screen.queryByText(/Admin Dashboard Secret View/i)).not.toBeInTheDocument();
  });

  it('redirects normal non-admin sessions to /access-denied and clears tokens', async () => {
    storeJwtSession('jwt-user', 'ref-user', { id: 'usr-2', email: 'ordinary@test.com', role: 'USER' });
    api.get.mockResolvedValueOnce({
      data: { id: 'usr-2', email: 'ordinary@test.com', role: 'USER' },
    });
    api.post.mockResolvedValueOnce({});

    render(
      <MemoryRouter initialEntries={['/dashboard']}>
        <AuthProvider>
          <Routes>
            <Route path="/login" element={<Login />} />
            <Route path="/access-denied" element={<AccessDenied />} />
            <Route
              path="/dashboard"
              element={
                <ProtectedAdminRoute>
                  <div>Admin Dashboard Secret View</div>
                </ProtectedAdminRoute>
              }
            />
          </Routes>
        </AuthProvider>
      </MemoryRouter>
    );

    await waitFor(() => {
      expect(screen.getByRole('heading', { name: /Access Denied/i })).toBeInTheDocument();
    });
    expect(getStoredAccessToken()).toBeNull();
  });

  it('allows authenticated ADMIN login form submission and handles session expiry + logout', async () => {
    api.post
      .mockResolvedValueOnce({
        data: {
          accessToken: 'jwt-admin-1',
          refreshToken: 'ref-admin-1',
          tokenType: 'Bearer',
          user: { id: 'adm-1', email: 'admin@test.com', role: 'ADMIN' },
        },
      })
      .mockResolvedValueOnce({});

    render(
      <MemoryRouter initialEntries={['/login']}>
        <AuthProvider>
          <Routes>
            <Route path="/login" element={<Login />} />
            <Route
              path="/dashboard"
              element={
                <ProtectedAdminRoute>
                  <div>Loaded Admin Dashboard</div>
                </ProtectedAdminRoute>
              }
            />
          </Routes>
        </AuthProvider>
      </MemoryRouter>
    );

    await waitFor(() => {
      expect(screen.getByLabelText(/Administrator Email/i)).toBeInTheDocument();
    });

    fireEvent.change(screen.getByLabelText(/Administrator Email/i), {
      target: { value: 'admin@test.com' },
    });
    fireEvent.change(screen.getByLabelText(/Password/i), {
      target: { value: 'StrongAdmin123!' },
    });
    fireEvent.click(screen.getByRole('button', { name: /Sign In to Admin Panel/i }));

    await waitFor(() => {
      expect(screen.getByText(/Loaded Admin Dashboard/i)).toBeInTheDocument();
    });
    expect(getStoredAccessToken()).toBe('jwt-admin-1');

    // Session expired event clears session and redirects back to /login
    window.dispatchEvent(new CustomEvent('admin-session-expired'));
    await waitFor(() => {
      expect(screen.getByText(/Your session expired or was revoked/i)).toBeInTheDocument();
    });

    storeJwtSession('jwt-admin-1', 'ref-admin-1', { id: 'adm-1', email: 'admin@test.com', role: 'ADMIN' });
    await logoutAdmin();
    expect(api.post).toHaveBeenCalledWith(
      '/auth/logout',
      { refreshToken: 'ref-admin-1' },
      { headers: { Authorization: 'Bearer jwt-admin-1' }, skipExpiredEvent: true }
    );
    expect(getStoredAccessToken()).toBeNull();
  });

  it('calls authorized admin CRUD endpoints correctly', async () => {
    api.post.mockResolvedValueOnce({ data: { id: 'p-1', status: 'Published' } });
    api.patch.mockResolvedValueOnce({ data: { id: 'u-1', status: 'SUSPENDED' } });

    await createPrompt({ category: 'Gratitude', question: 'What brought calm today?', status: 'Published' });
    expect(api.post).toHaveBeenCalledWith('/admin/prompts', expect.objectContaining({ category: 'Gratitude' }));

    await updateUserStatus('u-1', { status: 'SUSPENDED', reason: 'Review' });
    expect(api.patch).toHaveBeenCalledWith('/admin/users/u-1/status', {
      status: 'SUSPENDED',
      reason: 'Review',
    });
  });
});
