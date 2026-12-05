import { describe, expect, it, vi, beforeEach } from 'vitest';
import { render, screen, fireEvent, waitFor } from '@testing-library/react';
import { MemoryRouter, Route, Routes } from 'react-router-dom';
import api from '../services/api';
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

describe('Admin Panel Authentication & Authorization', () => {
  beforeEach(() => {
    vi.clearAllMocks();
    window.localStorage.clear();
  });

  it('uses HttpOnly cookie login without persisting tokens in localStorage', async () => {
    api.post.mockResolvedValueOnce({
      data: {
        tokenType: 'Cookie',
        user: { id: 'adm-1', email: 'admin@test.com', displayName: 'Admin', role: 'ADMIN' },
      },
    });

    const result = await loginAdmin('admin@test.com', 'StrongAdmin123!');
    expect(api.post).toHaveBeenCalledWith('/auth/login', {
      email: 'admin@test.com',
      password: 'StrongAdmin123!',
      useHttpOnlyCookie: true,
    });
    expect(result.user.role).toBe('ADMIN');
    expect(window.localStorage.getItem('calmpulse_admin_token')).toBeNull();
  });

  it('rejects non-admin accounts and revokes the cookie session', async () => {
    api.post
      .mockResolvedValueOnce({
        data: {
          tokenType: 'Cookie',
          user: { id: 'usr-1', email: 'user@test.com', displayName: 'User', role: 'USER' },
        },
      })
      .mockResolvedValueOnce({});

    await expect(loginAdmin('user@test.com', 'StrongUser123!')).rejects.toMatchObject({
      code: 'NOT_ADMIN',
    });
    expect(api.post).toHaveBeenCalledWith('/auth/logout', {}, { skipExpiredEvent: true });
  });

  it('redirects unauthenticated users to /login when accessing protected admin routes', async () => {
    api.get.mockRejectedValueOnce({ response: { status: 401 } });
    api.post.mockRejectedValueOnce({ response: { status: 401 } });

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

  it('redirects normal non-admin sessions to /access-denied', async () => {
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
  });

  it('allows authenticated ADMIN login form submission and triggers logout/expired redirects', async () => {
    api.get.mockRejectedValueOnce({ response: { status: 401 } });
    api.post
      .mockRejectedValueOnce({ response: { status: 401 } })
      .mockResolvedValueOnce({
        data: {
          tokenType: 'Cookie',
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

    // Session expired event redirects back to /login
    window.dispatchEvent(new CustomEvent('admin-session-expired'));
    await waitFor(() => {
      expect(screen.getByText(/Your session expired or was revoked/i)).toBeInTheDocument();
    });

    await logoutAdmin();
    expect(api.post).toHaveBeenCalledWith('/auth/logout', {}, { skipExpiredEvent: true });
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
