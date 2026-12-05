import { useCallback, useEffect, useState } from 'react';
import {
  AlertCircle,
  CheckCircle2,
  Search,
  Shield,
  Trash2,
  UserCheck,
  UserX,
  Users as UsersIcon,
} from 'lucide-react';
import ConfirmDialog from '../components/ConfirmDialog';
import EmptyState from '../components/EmptyState';
import Pagination from '../components/Pagination';
import StatusBadge from '../components/StatusBadge';
import { useAuth } from '../hooks/useAuth';
import { extractErrorMessage } from '../services/api';
import { deleteUserAccount, getUsers, updateUserStatus } from '../services/adminService';
import { formatDateTime } from '../utils/formatters';

export default function Users() {
  const { user: currentAdmin } = useAuth();
  const [query, setQuery] = useState('');
  const [statusFilter, setStatusFilter] = useState('');
  const [roleFilter, setRoleFilter] = useState('');
  const [page, setPage] = useState(0);

  const [pageData, setPageData] = useState(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');
  const [notice, setNotice] = useState('');

  const [dialogState, setDialogState] = useState({ open: false, mode: null, target: null });
  const [reason, setReason] = useState('');
  const [mutating, setMutating] = useState(false);

  const loadUsers = useCallback(async () => {
    setLoading(true);
    setError('');
    try {
      const response = await getUsers({
        query: query.trim() || undefined,
        status: statusFilter || undefined,
        role: roleFilter || undefined,
        page,
        size: 10,
      });
      setPageData(response);
    } catch (err) {
      setError(extractErrorMessage(err, 'Failed to load user accounts.'));
    } finally {
      setLoading(false);
    }
  }, [query, statusFilter, roleFilter, page]);

  useEffect(() => {
    loadUsers();
  }, [loadUsers]);

  const openDialog = (mode, target) => {
    setReason('');
    setNotice('');
    setDialogState({ open: true, mode, target });
  };

  const closeDialog = () => {
    if (mutating) return;
    setDialogState({ open: false, mode: null, target: null });
  };

  const handleConfirm = async () => {
    const { mode, target } = dialogState;
    if (!target) return;
    setMutating(true);
    setError('');
    try {
      if (mode === 'SUSPEND' || mode === 'REACTIVATE') {
        const nextStatus = mode === 'SUSPEND' ? 'SUSPENDED' : 'ACTIVE';
        await updateUserStatus(target.id, { status: nextStatus, reason: reason.trim() || undefined });
        setNotice(
          nextStatus === 'SUSPENDED'
            ? `Suspended ${target.email} and recorded action in audit logs.`
            : `Reactivated ${target.email} and recorded action in audit logs.`
        );
      } else if (mode === 'DELETE') {
        await deleteUserAccount(target.id);
        setNotice(`Deleted ${target.email} and cleaned up retained personal records.`);
      }
      setDialogState({ open: false, mode: null, target: null });
      await loadUsers();
    } catch (err) {
      setError(extractErrorMessage(err, 'Unable to update user account.'));
      setDialogState({ open: false, mode: null, target: null });
    } finally {
      setMutating(false);
    }
  };

  const users = pageData?.content || [];

  return (
    <div className="space-y-6">
      <div className="flex flex-col justify-between gap-4 sm:flex-row sm:items-center">
        <div>
          <h1 className="text-2xl font-bold tracking-tight text-slate-900 dark:text-white">
            User Management
          </h1>
          <p className="mt-1 text-sm text-slate-500 dark:text-slate-400">
            Manage account access and lifecycle status. Private journal entries are never accessible here.
          </p>
        </div>
        <div className="inline-flex items-center gap-2 rounded-xl border border-brand-200 bg-brand-50 px-3.5 py-2 text-xs font-medium text-brand-800 dark:border-brand-800 dark:bg-brand-950/50 dark:text-brand-200">
          <Shield className="h-4 w-4 text-brand-600" />
          Role escalation & self-suspension blocked at API layer
        </div>
      </div>

      {/* Filters */}
      <div className="card-surface grid gap-3 p-4 sm:grid-cols-4">
        <div className="relative sm:col-span-2">
          <Search className="pointer-events-none absolute left-3.5 top-1/2 h-4 w-4 -translate-y-1/2 text-slate-400" />
          <input
            type="search"
            value={query}
            onChange={(e) => {
              setQuery(e.target.value);
              setPage(0);
            }}
            placeholder="Search by display name or email..."
            className="input-control pl-10"
          />
        </div>
        <select
          value={statusFilter}
          onChange={(e) => {
            setStatusFilter(e.target.value);
            setPage(0);
          }}
          className="input-control"
          aria-label="Filter by account status"
        >
          <option value="">All Statuses</option>
          <option value="ACTIVE">Active</option>
          <option value="SUSPENDED">Suspended</option>
        </select>
        <select
          value={roleFilter}
          onChange={(e) => {
            setRoleFilter(e.target.value);
            setPage(0);
          }}
          className="input-control"
          aria-label="Filter by role"
        >
          <option value="">All Roles</option>
          <option value="USER">User</option>
          <option value="ADMIN">Admin</option>
        </select>
      </div>

      {notice && (
        <div className="flex items-center gap-2 rounded-xl border border-emerald-200 bg-emerald-50 px-4 py-3 text-sm text-emerald-700 dark:border-emerald-800 dark:bg-emerald-950/40 dark:text-emerald-300">
          <CheckCircle2 className="h-4 w-4 shrink-0" />
          <span>{notice}</span>
        </div>
      )}

      {error && (
        <div className="flex items-center gap-2 rounded-xl border border-rose-200 bg-rose-50 px-4 py-3 text-sm text-rose-700 dark:border-rose-800 dark:bg-rose-950/40 dark:text-rose-300">
          <AlertCircle className="h-4 w-4 shrink-0" />
          <span>{error}</span>
        </div>
      )}

      {/* Table */}
      <div className="card-surface overflow-hidden">
        {loading && users.length === 0 ? (
          <div className="p-8 text-center text-sm text-slate-500">Loading user accounts...</div>
        ) : users.length === 0 ? (
          <div className="p-6">
            <EmptyState
              icon={UsersIcon}
              title="No matching accounts found"
              description="Try clearing your search query or filters."
            />
          </div>
        ) : (
          <div className="overflow-x-auto">
            <table className="w-full text-left text-sm">
              <thead className="border-b border-slate-200 bg-slate-50 text-xs uppercase text-slate-500 dark:border-slate-800 dark:bg-slate-800/60 dark:text-slate-400">
                <tr>
                  <th className="px-4 py-3 font-semibold">Account</th>
                  <th className="px-4 py-3 font-semibold">Role</th>
                  <th className="px-4 py-3 font-semibold">Status</th>
                  <th className="px-4 py-3 font-semibold">Created</th>
                  <th className="px-4 py-3 font-semibold">Last Sign-In</th>
                  <th className="px-4 py-3 text-right font-semibold">Actions</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-slate-200/80 dark:divide-slate-800">
                {users.map((account) => {
                  const isSelf = account.id === currentAdmin?.id;
                  const isAdmin = account.role === 'ADMIN';
                  const disabledReason = isSelf
                    ? 'Cannot modify your own account'
                    : isAdmin
                      ? 'Protected administrator account'
                      : null;

                  return (
                    <tr key={account.id} className="hover:bg-slate-50/70 dark:hover:bg-slate-800/40">
                      <td className="px-4 py-3.5">
                        <p className="font-semibold text-slate-900 dark:text-white">{account.displayName}</p>
                        <p className="text-xs text-slate-500 dark:text-slate-400">{account.email}</p>
                        {account.statusReason && (
                          <p className="mt-0.5 text-xs text-rose-600 dark:text-rose-400">
                            Reason: {account.statusReason}
                          </p>
                        )}
                      </td>
                      <td className="px-4 py-3.5">
                        <StatusBadge value={account.role} />
                      </td>
                      <td className="px-4 py-3.5">
                        <StatusBadge value={account.status} />
                      </td>
                      <td className="px-4 py-3.5 text-xs text-slate-600 dark:text-slate-300">
                        {formatDateTime(account.createdAt)}
                      </td>
                      <td className="px-4 py-3.5 text-xs text-slate-600 dark:text-slate-300">
                        {formatDateTime(account.lastLoginAt)}
                      </td>
                      <td className="px-4 py-3.5 text-right">
                        {disabledReason ? (
                          <span className="text-xs font-medium text-slate-400">{disabledReason}</span>
                        ) : (
                          <div className="inline-flex items-center gap-2">
                            {account.status === 'ACTIVE' ? (
                              <button
                                type="button"
                                onClick={() => openDialog('SUSPEND', account)}
                                className="btn-secondary px-2.5 py-1 text-xs text-amber-700 hover:bg-amber-50 dark:text-amber-300"
                              >
                                <UserX className="h-3.5 w-3.5" />
                                Suspend
                              </button>
                            ) : (
                              <button
                                type="button"
                                onClick={() => openDialog('REACTIVATE', account)}
                                className="btn-secondary px-2.5 py-1 text-xs text-emerald-700 hover:bg-emerald-50 dark:text-emerald-300"
                              >
                                <UserCheck className="h-3.5 w-3.5" />
                                Reactivate
                              </button>
                            )}
                            <button
                              type="button"
                              onClick={() => openDialog('DELETE', account)}
                              className="rounded-xl p-1.5 text-rose-600 hover:bg-rose-50 dark:text-rose-400 dark:hover:bg-rose-950/40"
                              title="Delete account"
                              aria-label={`Delete ${account.email}`}
                            >
                              <Trash2 className="h-4 w-4" />
                            </button>
                          </div>
                        )}
                      </td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
        )}

        <Pagination
          page={pageData?.page || 0}
          totalPages={pageData?.totalPages || 0}
          totalElements={pageData?.totalElements}
          onPageChange={setPage}
        />
      </div>

      <ConfirmDialog
        open={dialogState.open}
        danger={dialogState.mode === 'SUSPEND' || dialogState.mode === 'DELETE'}
        loading={mutating}
        title={
          dialogState.mode === 'SUSPEND'
            ? 'Suspend User Account'
            : dialogState.mode === 'REACTIVATE'
              ? 'Reactivate User Account'
              : 'Delete User Account'
        }
        message={
          dialogState.mode === 'SUSPEND'
            ? `Suspending ${dialogState.target?.email} immediately revokes access and prevents sign-in.`
            : dialogState.mode === 'REACTIVATE'
              ? `Restore active sign-in access for ${dialogState.target?.email}?`
              : `Permanently delete ${dialogState.target?.email} and all associated user entries & reflections? This cannot be undone.`
        }
        confirmLabel={
          dialogState.mode === 'SUSPEND'
            ? 'Suspend Account'
            : dialogState.mode === 'REACTIVATE'
              ? 'Reactivate Account'
              : 'Delete Account'
        }
        onConfirm={handleConfirm}
        onCancel={closeDialog}
      >
        {dialogState.mode === 'SUSPEND' && (
          <div>
            <label className="mb-1 block text-xs font-medium text-slate-600 dark:text-slate-300">
              Reason (logged to Audit Logs)
            </label>
            <input
              type="text"
              maxLength={255}
              value={reason}
              onChange={(e) => setReason(e.target.value)}
              placeholder="e.g., Policy review or user request"
              className="input-control"
            />
          </div>
        )}
      </ConfirmDialog>
    </div>
  );
}
