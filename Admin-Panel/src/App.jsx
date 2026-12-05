import { BrowserRouter, Navigate, Route, Routes } from 'react-router-dom';
import ProtectedAdminRoute from './components/ProtectedAdminRoute';
import { AuthProvider } from './hooks/useAuth';
import { ThemeProvider } from './hooks/useTheme';
import AdminLayout from './layouts/AdminLayout';
import AccessDenied from './pages/AccessDenied';
import Analytics from './pages/Analytics';
import AuditLogs from './pages/AuditLogs';
import CalmCorner from './pages/CalmCorner';
import Dashboard from './pages/Dashboard';
import Login from './pages/Login';
import ReflectionPrompts from './pages/ReflectionPrompts';
import Settings from './pages/Settings';
import Users from './pages/Users';

export default function App() {
  return (
    <ThemeProvider>
      <BrowserRouter>
        <AuthProvider>
          <Routes>
            <Route path="/login" element={<Login />} />
            <Route path="/access-denied" element={<AccessDenied />} />

            <Route
              path="/"
              element={
                <ProtectedAdminRoute>
                  <AdminLayout />
                </ProtectedAdminRoute>
              }
            >
              <Route index element={<Navigate to="/dashboard" replace />} />
              <Route path="dashboard" element={<Dashboard />} />
              <Route path="users" element={<Users />} />
              <Route path="prompts" element={<ReflectionPrompts />} />
              <Route path="calm-corner" element={<CalmCorner />} />
              <Route path="analytics" element={<Analytics />} />
              <Route path="audit-logs" element={<AuditLogs />} />
              <Route path="settings" element={<Settings />} />
            </Route>

            <Route path="*" element={<Navigate to="/dashboard" replace />} />
          </Routes>
        </AuthProvider>
      </BrowserRouter>
    </ThemeProvider>
  );
}
