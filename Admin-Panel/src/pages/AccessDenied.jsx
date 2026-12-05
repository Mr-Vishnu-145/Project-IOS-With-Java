import { Link } from 'react-router-dom';
import { ShieldAlert } from 'lucide-react';
import { useAuth } from '../hooks/useAuth';

export default function AccessDenied() {
  const { user, logout } = useAuth();

  return (
    <div className="flex min-h-screen items-center justify-center bg-slate-50 p-4 dark:bg-slate-950">
      <div className="card-surface w-full max-w-md p-8 text-center">
        <div className="mx-auto mb-4 flex h-14 w-14 items-center justify-center rounded-2xl bg-rose-100 text-rose-600 dark:bg-rose-950/60 dark:text-rose-400">
          <ShieldAlert className="h-7 w-7" />
        </div>
        <h1 className="text-xl font-bold text-slate-900 dark:text-white">Access Denied</h1>
        <p className="mt-2 text-sm text-slate-600 dark:text-slate-300">
          You do not have administrator permissions required to view this resource.
        </p>

        <div className="mt-6 flex flex-wrap justify-center gap-3">
          {user ? (
            <button type="button" onClick={logout} className="btn-danger">
              Sign Out & Switch Account
            </button>
          ) : (
            <Link to="/login" className="btn-primary">
              Return to Admin Login
            </Link>
          )}
        </div>
      </div>
    </div>
  );
}
